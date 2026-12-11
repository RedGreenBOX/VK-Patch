#include "CPatchMapping.h"
#include <string.h>

#if defined(__aarch64__)
#include <arm_neon.h>
#if defined(__ANDROID__)
#include <sys/auxv.h>
#include <asm/hwcap.h>
#elif defined(__APPLE__)
#include <sys/types.h>
#include <sys/sysctl.h>
static int feature(const char *name) {
    int value=0; size_t length=sizeof(value);
    return sysctlbyname(name,&value,&length,NULL,0)==0 && value!=0;
}
#endif
#endif
#if defined(__x86_64__) || defined(_M_X64)
#include <emmintrin.h>
#endif
#if defined(__x86_64__) && !defined(_WIN32) && (defined(__GNUC__) || defined(__clang__))
#include <immintrin.h>
#define VKPATCH_HAVE_AVX2 1
#endif

uint32_t vkpatch_cpu_features(void) {
    uint32_t result=0;
#if defined(__aarch64__)
    result |= VKPATCH_CPU_NEON;
#if defined(__ANDROID__)
    unsigned long flags=getauxval(AT_HWCAP);
    if(flags&HWCAP_SHA2)result|=VKPATCH_CPU_SHA2;
    if(flags&HWCAP_CRC32)result|=VKPATCH_CPU_CRC32;
#elif defined(__APPLE__)
    if(feature("hw.optional.arm.FEAT_SHA256"))result|=VKPATCH_CPU_SHA2;
    if(feature("hw.optional.arm.FEAT_CRC32")||feature("hw.optional.armv8_crc32"))result|=VKPATCH_CPU_CRC32;
#endif
#elif defined(__x86_64__) || defined(_M_X64)
    result |= VKPATCH_CPU_SSE2;
#if defined(VKPATCH_HAVE_AVX2)
    if (__builtin_cpu_supports("avx2")) result |= VKPATCH_CPU_AVX2;
#endif
#endif
    return result;
}

static int contains4(const uint8_t *p,size_t n,uint32_t key) {
    if(n<4)return 0;
    uint8_t b[4]={(uint8_t)key,(uint8_t)(key>>8),(uint8_t)(key>>16),(uint8_t)(key>>24)};
    size_t i=0;
    // 16 candidate start positions, with two bounded overlapping vector loads.
    // The full four bytes are verified before accepting any match.
#if defined(__aarch64__)
    uint8x16_t a=vdupq_n_u8(b[0]),z=vdupq_n_u8(b[3]);
    uint8x16_t m1=vdupq_n_u8(b[1]),m2=vdupq_n_u8(b[2]);
    for(;n-i>=19;i+=16) {
        uint8x16_t candidates=vandq_u8(vceqq_u8(vld1q_u8(p+i),a),vceqq_u8(vld1q_u8(p+i+3),z));
        if(vmaxvq_u8(candidates)) {
            uint8x16_t middle=vandq_u8(vceqq_u8(vld1q_u8(p+i+1),m1),vceqq_u8(vld1q_u8(p+i+2),m2));
            if(vmaxvq_u8(vandq_u8(candidates,middle)))return 1;
        }
    }
#elif defined(__x86_64__) || defined(_M_X64)
    __m128i a=_mm_set1_epi8((char)b[0]),z=_mm_set1_epi8((char)b[3]);
    __m128i m1=_mm_set1_epi8((char)b[1]),m2=_mm_set1_epi8((char)b[2]);
    for(;n-i>=19;i+=16) {
        __m128i c=_mm_and_si128(_mm_cmpeq_epi8(_mm_loadu_si128((const __m128i *)(p+i)),a),
                               _mm_cmpeq_epi8(_mm_loadu_si128((const __m128i *)(p+i+3)),z));
        if(_mm_movemask_epi8(c)) {
            __m128i middle=_mm_and_si128(_mm_cmpeq_epi8(_mm_loadu_si128((const __m128i *)(p+i+1)),m1),
                                        _mm_cmpeq_epi8(_mm_loadu_si128((const __m128i *)(p+i+2)),m2));
            if(_mm_movemask_epi8(_mm_and_si128(c,middle)))return 1;
        }
    }
#endif
    for(;n-i>=4;++i)if(memcmp(p+i,b,4)==0)return 1;
    return 0;
}

static uint32_t prefix_mask_by_pattern(const uint8_t *p, size_t n, const uint32_t *keys,
                                       size_t count, uint32_t found) {
    for (size_t i = 0; i < count; ++i) {
        uint32_t bit = UINT32_C(1) << i;
        if (!(found & bit) && contains4(p, n, keys[i])) found |= bit;
    }
    return found;
}

/* Kept in sync with the Metal and GLES kernels. At most 32 of 128 slots
 * are occupied, so linear probing always reaches an empty slot. */
static inline uint32_t prefix_slot(uint32_t word) {
    word ^= word >> 16;
    word *= UINT32_C(0x7feb352d);
    return (word ^ (word >> 15)) & (VKPATCH_PREFIX_TABLE_SIZE - 1);
}

void vkpatch_prefix_table(const uint32_t *patterns, size_t count, vkpatch_prefix_entry *table) {
    memset(table, 0, VKPATCH_PREFIX_TABLE_SIZE * sizeof(*table));
    if (!patterns || count > 32) return;
    for (size_t i = 0; i < count; ++i) {
        uint32_t word = patterns[i];
        uint32_t slot = prefix_slot(word);
        while (table[slot].mask && table[slot].word != word) {
            slot = (slot + 1) & (VKPATCH_PREFIX_TABLE_SIZE - 1);
        }
        table[slot].word = word;
        table[slot].mask |= UINT32_C(1) << i;
    }
}

#if defined(__aarch64__) || defined(VKPATCH_HAVE_AVX2)
/* Filter on the first byte and the XOR of both endpoints. Tying the second
 * lookup to both bytes reduces false candidates in repeated text. */
typedef struct {
    uint8_t first[16];
    uint8_t endpoints[16];
} PrefixFilters;

/* Repetitive data may fill the lossy filters. Bound the exact lookups per
 * window, then use full-width comparisons for the remaining patterns. */
enum { LOOKUP_WINDOW = 4096, LOOKUP_BUDGET = 512 };

static const uint8_t nibble_bits[16] = {
    1, 2, 4, 8, 16, 32, 64, 128, 1, 2, 4, 8, 16, 32, 64, 128
};

static PrefixFilters prefix_filters(const uint32_t *keys, size_t count) {
    PrefixFilters filters = {0};
    for (size_t i = 0; i < count; ++i) {
        uint8_t first = (uint8_t)keys[i];
        uint8_t endpoints = first ^ (uint8_t)(keys[i] >> 24);
        filters.first[first & 15] |= nibble_bits[first >> 4];
        filters.endpoints[endpoints & 15] |= nibble_bits[endpoints >> 4];
    }
    return filters;
}

static inline uint32_t prefix_match(const uint8_t *p, const vkpatch_prefix_entry *table) {
    uint32_t word = (uint32_t)p[0] | ((uint32_t)p[1] << 8) | ((uint32_t)p[2] << 16) | ((uint32_t)p[3] << 24);
    uint32_t slot = prefix_slot(word);
    while (table[slot].mask) {
        if (table[slot].word == word) return table[slot].mask;
        slot = (slot + 1) & (VKPATCH_PREFIX_TABLE_SIZE - 1);
    }
    return 0;
}
#endif

#if defined(__aarch64__)
static inline uint8x16_t neon_filter(uint8x16_t bytes, uint8x16_t lookup, uint8x16_t bits) {
    uint8x16_t low = vandq_u8(bytes, vdupq_n_u8(15));
    return vtstq_u8(vqtbl1q_u8(lookup, low), vqtbl1q_u8(bits, vshrq_n_u8(bytes, 4)));
}

static uint32_t prefix_mask_neon(const uint8_t *p, size_t n, const uint32_t *keys, size_t count) {
    vkpatch_prefix_entry table[VKPATCH_PREFIX_TABLE_SIZE];
    vkpatch_prefix_table(keys, count, table);
    PrefixFilters filters = prefix_filters(keys, count);
    uint8x16_t first = vld1q_u8(filters.first), endpoints = vld1q_u8(filters.endpoints);
    uint8x16_t bits = vld1q_u8(nibble_bits);
    uint32_t found = 0, all = UINT32_MAX >> (32 - count);
    size_t i = 0, lookups = 0;
    for (; n - i >= 19; i += 16) {
        if ((i & (LOOKUP_WINDOW - 1)) == 0) lookups = 0;
        uint8x16_t a = vld1q_u8(p + i), z = vld1q_u8(p + i + 3);
        uint8x16_t candidates = vandq_u8(neon_filter(a, first, bits), neon_filter(veorq_u8(a, z), endpoints, bits));
        uint8x8_t packed = vshrn_n_u16(vreinterpretq_u16_u8(candidates), 4);
        uint64_t lanes = vget_lane_u64(vreinterpret_u64_u8(packed), 0) & UINT64_C(0x1111111111111111);
        while (lanes) {
            if (++lookups > LOOKUP_BUDGET) return prefix_mask_by_pattern(p + i, n - i, keys, count, found);
            found |= prefix_match(p + i + (__builtin_ctzll(lanes) / 4), table);
            if (found == all) return found;
            lanes &= lanes - 1;
        }
    }
    for (; n - i >= 4; ++i) found |= prefix_match(p + i, table);
    return found;
}
#endif

#if defined(VKPATCH_HAVE_AVX2)
__attribute__((target("avx2")))
static uint32_t prefix_mask_by_pattern_avx2(const uint8_t *p, size_t n, const uint32_t *keys,
                                            size_t count, uint32_t found) {
    for (size_t key = 0; key < count; ++key) {
        uint32_t bit = UINT32_C(1) << key;
        if (found & bit) continue;
        uint32_t word = keys[key];
        __m256i first = _mm256_set1_epi8((char)word);
        __m256i second = _mm256_set1_epi8((char)(word >> 8));
        __m256i third = _mm256_set1_epi8((char)(word >> 16));
        __m256i last = _mm256_set1_epi8((char)(word >> 24));
        size_t i = 0;
        for (; n - i >= 35; i += 32) {
            __m256i a = _mm256_cmpeq_epi8(_mm256_loadu_si256((const __m256i *)(p + i)), first);
            __m256i z = _mm256_cmpeq_epi8(_mm256_loadu_si256((const __m256i *)(p + i + 3)), last);
            __m256i candidates = _mm256_and_si256(a, z);
            if (!_mm256_movemask_epi8(candidates)) continue;
            __m256i b = _mm256_cmpeq_epi8(_mm256_loadu_si256((const __m256i *)(p + i + 1)), second);
            __m256i c = _mm256_cmpeq_epi8(_mm256_loadu_si256((const __m256i *)(p + i + 2)), third);
            if (_mm256_movemask_epi8(_mm256_and_si256(candidates, _mm256_and_si256(b, c)))) {
                found |= bit;
                break;
            }
        }
        if (!(found & bit) && contains4(p + i, n - i, word)) found |= bit;
    }
    return found;
}

__attribute__((target("avx2")))
static inline __m256i avx2_filter(__m256i bytes, __m256i lookup, __m256i bits) {
    const __m256i nibble = _mm256_set1_epi8(15);
    __m256i low = _mm256_and_si256(bytes, nibble);
    __m256i high = _mm256_and_si256(_mm256_srli_epi16(bytes, 4), nibble);
    return _mm256_and_si256(_mm256_shuffle_epi8(lookup, low), _mm256_shuffle_epi8(bits, high));
}

__attribute__((target("avx2")))
static uint32_t prefix_mask_avx2(const uint8_t *p, size_t n, const uint32_t *keys, size_t count) {
    vkpatch_prefix_entry table[VKPATCH_PREFIX_TABLE_SIZE];
    vkpatch_prefix_table(keys, count, table);
    PrefixFilters filters = prefix_filters(keys, count);
    __m256i first = _mm256_broadcastsi128_si256(_mm_loadu_si128((const __m128i *)filters.first));
    __m256i endpoints = _mm256_broadcastsi128_si256(_mm_loadu_si128((const __m128i *)filters.endpoints));
    __m256i bits = _mm256_broadcastsi128_si256(_mm_loadu_si128((const __m128i *)nibble_bits));
    const __m256i zero = _mm256_setzero_si256();
    uint32_t found = 0, all = UINT32_MAX >> (32 - count);
    size_t i = 0, lookups = 0;
    for (; n - i >= 35; i += 32) {
        if ((i & (LOOKUP_WINDOW - 1)) == 0) lookups = 0;
        __m256i start = _mm256_loadu_si256((const __m256i *)(p + i));
        __m256i end = _mm256_loadu_si256((const __m256i *)(p + i + 3));
        __m256i a = avx2_filter(start, first, bits);
        __m256i b = avx2_filter(_mm256_xor_si256(start, end), endpoints, bits);
        __m256i rejected = _mm256_or_si256(_mm256_cmpeq_epi8(a, zero), _mm256_cmpeq_epi8(b, zero));
        uint32_t lanes = ~(uint32_t)_mm256_movemask_epi8(rejected);
        while (lanes) {
            if (++lookups > LOOKUP_BUDGET) return prefix_mask_by_pattern_avx2(p + i, n - i, keys, count, found);
            found |= prefix_match(p + i + __builtin_ctz(lanes), table);
            if (found == all) return found;
            lanes &= lanes - 1;
        }
    }
    for (; n - i >= 4; ++i) found |= prefix_match(p + i, table);
    return found;
}
#endif

uint32_t vkpatch_cpu_prefix_mask(const uint8_t *p, size_t n, const uint32_t *keys, size_t count) {
    if (!p || !keys || count == 0 || count > 32) return 0;
#if defined(__aarch64__)
    if (count >= 8 && n >= 256) return prefix_mask_neon(p, n, keys, count);
#elif defined(VKPATCH_HAVE_AVX2)
    if (n >= 256 && (vkpatch_cpu_features() & VKPATCH_CPU_AVX2)) {
        if (count >= 8) return prefix_mask_avx2(p, n, keys, count);
        return prefix_mask_by_pattern_avx2(p, n, keys, count, 0);
    }
#endif
    return prefix_mask_by_pattern(p, n, keys, count, 0);
}

/* IEEE CRC32, not the incompatible CRC32C polynomial. Use the same initial
 * and final complement as zlib and preserve incremental update semantics. */
#if defined(__aarch64__) && defined(__clang__) && (defined(__ANDROID__) || defined(__APPLE__))
#include <arm_acle.h>
#include <pthread.h>
__attribute__((target("crc")))
static uint32_t crc_hw(uint32_t crc,const uint8_t *p,size_t n) {
    crc=~crc;
    while(n>=8){uint64_t w;memcpy(&w,p,8);crc=__crc32d(crc,w);p+=8;n-=8;}
    while(n){crc=__crc32b(crc,*p++);--n;}
    return ~crc;
}
static pthread_once_t crc_once=PTHREAD_ONCE_INIT;
static int crc_enabled;
static void check_crc(void) {
    if(!(vkpatch_cpu_features()&VKPATCH_CPU_CRC32))return;
    static const uint8_t text[]="123456789";
    crc_enabled=crc_hw(0,text,9)==UINT32_C(0xcbf43926) &&
        crc_hw(crc_hw(0,text,3),text+3,6)==UINT32_C(0xcbf43926);
}
int vkpatch_crc32_hardware_available(void) {
    pthread_once(&crc_once,check_crc);
    return crc_enabled;
}
uint32_t vkpatch_crc32_arm_update(uint32_t crc,const uint8_t *p,size_t n) {
    if(vkpatch_crc32_hardware_available())return crc_hw(crc,p,n);
    // Defensive fallback also makes this function safe if called directly.
    crc=~crc;
    while(n--){crc^=*p++;for(int i=0;i<8;i++)crc=(crc>>1)^(UINT32_C(0xedb88320)&(0u-(crc&1u)));}
    return ~crc;
}
#else
int vkpatch_crc32_hardware_available(void){return 0;}
uint32_t vkpatch_crc32_arm_update(uint32_t crc,const uint8_t *p,size_t n) {
    crc=~crc;
    while(n--){crc^=*p++;for(int i=0;i<8;i++)crc=(crc>>1)^(UINT32_C(0xedb88320)&(0u-(crc&1u)));}
    return ~crc;
}
#endif
