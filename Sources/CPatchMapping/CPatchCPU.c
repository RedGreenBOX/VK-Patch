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
    for(;n-i>=19;i+=16) {
        uint8x16_t candidates=vandq_u8(vceqq_u8(vld1q_u8(p+i),a),vceqq_u8(vld1q_u8(p+i+3),z));
        if(vmaxvq_u8(candidates)) {
            for(size_t j=0;j<16;++j)if(memcmp(p+i+j,b,4)==0)return 1;
        }
    }
#elif defined(__x86_64__) || defined(_M_X64)
    __m128i a=_mm_set1_epi8((char)b[0]),z=_mm_set1_epi8((char)b[3]);
    for(;n-i>=19;i+=16) {
        __m128i c=_mm_and_si128(_mm_cmpeq_epi8(_mm_loadu_si128((const __m128i *)(p+i)),a),
                               _mm_cmpeq_epi8(_mm_loadu_si128((const __m128i *)(p+i+3)),z));
        if(_mm_movemask_epi8(c)) {
            for(size_t j=0;j<16;++j)if(memcmp(p+i+j,b,4)==0)return 1;
        }
    }
#endif
    for(;n-i>=4;++i)if(memcmp(p+i,b,4)==0)return 1;
    return 0;
}
uint32_t vkpatch_cpu_prefix_mask(const uint8_t *p,size_t n,const uint32_t *keys,size_t count) {
    if(!p||!keys||count>32)return 0;
    uint32_t result=0;
    for(size_t i=0;i<count;++i)if(contains4(p,n,keys[i]))result|=UINT32_C(1)<<i;
    return result;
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
