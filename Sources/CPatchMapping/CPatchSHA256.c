#include "CPatchMapping.h"
#include <string.h>

/* SHA-256 per FIPS 180-4. All arithmetic is unsigned modulo 2^32.
 * No platform crypto library, subprocess, allocation or whole-file buffer. */
static const uint32_t k[64] = {
    0x428a2f98,0x71374491,0xb5c0fbcf,0xe9b5dba5,0x3956c25b,0x59f111f1,0x923f82a4,0xab1c5ed5,
    0xd807aa98,0x12835b01,0x243185be,0x550c7dc3,0x72be5d74,0x80deb1fe,0x9bdc06a7,0xc19bf174,
    0xe49b69c1,0xefbe4786,0x0fc19dc6,0x240ca1cc,0x2de92c6f,0x4a7484aa,0x5cb0a9dc,0x76f988da,
    0x983e5152,0xa831c66d,0xb00327c8,0xbf597fc7,0xc6e00bf3,0xd5a79147,0x06ca6351,0x14292967,
    0x27b70a85,0x2e1b2138,0x4d2c6dfc,0x53380d13,0x650a7354,0x766a0abb,0x81c2c92e,0x92722c85,
    0xa2bfe8a1,0xa81a664b,0xc24b8b70,0xc76c51a3,0xd192e819,0xd6990624,0xf40e3585,0x106aa070,
    0x19a4c116,0x1e376c08,0x2748774c,0x34b0bcb5,0x391c0cb3,0x4ed8aa4a,0x5b9cca4f,0x682e6ff3,
    0x748f82ee,0x78a5636f,0x84c87814,0x8cc70208,0x90befffa,0xa4506ceb,0xbef9a3f7,0xc67178f2
};
static uint32_t rotr(uint32_t x, unsigned n) { return (x >> n) | (x << (32 - n)); }
static void transform_scalar(vkpatch_sha256_context *ctx, const uint8_t *p) {
    uint32_t w[64];
    for (unsigned i = 0; i < 16; ++i) {
        w[i] = ((uint32_t)p[4*i] << 24) | ((uint32_t)p[4*i+1] << 16) |
               ((uint32_t)p[4*i+2] << 8) | (uint32_t)p[4*i+3];
    }
    for (unsigned i = 16; i < 64; ++i) {
        uint32_t x = w[i-15], y = w[i-2];
        w[i] = w[i-16] + (rotr(x,7)^rotr(x,18)^(x>>3)) + w[i-7] + (rotr(y,17)^rotr(y,19)^(y>>10));
    }
    uint32_t a=ctx->state[0], b=ctx->state[1], c=ctx->state[2], d=ctx->state[3];
    uint32_t e=ctx->state[4], f=ctx->state[5], g=ctx->state[6], h=ctx->state[7];
    for (unsigned i = 0; i < 64; ++i) {
        uint32_t t1=h+(rotr(e,6)^rotr(e,11)^rotr(e,25))+((e&f)^(~e&g))+k[i]+w[i];
        uint32_t t2=(rotr(a,2)^rotr(a,13)^rotr(a,22))+((a&b)^(a&c)^(b&c));
        h=g; g=f; f=e; e=d+t1; d=c; c=b; b=a; a=t1+t2;
    }
    ctx->state[0]+=a; ctx->state[1]+=b; ctx->state[2]+=c; ctx->state[3]+=d;
    ctx->state[4]+=e; ctx->state[5]+=f; ctx->state[6]+=g; ctx->state[7]+=h;
}
#if defined(__aarch64__) && defined(__clang__) && (defined(__ANDROID__) || defined(__APPLE__))
#include <arm_neon.h>
#include <pthread.h>
__attribute__((target("sha2")))
static void transform_hw(vkpatch_sha256_context *ctx,const uint8_t *p) {
    uint32x4_t w[4];
    for(unsigned i=0;i<4;i++)w[i]=vreinterpretq_u32_u8(vrev32q_u8(vld1q_u8(p+16*i)));
    uint32x4_t abcd=vld1q_u32(ctx->state),efgh=vld1q_u32(ctx->state+4);
    uint32x4_t initial_abcd=abcd,initial_efgh=efgh;
    for(unsigned i=0;i<16;i++){
        unsigned j=i&3;
        uint32x4_t wk=vaddq_u32(w[j],vld1q_u32(k+4*i));
        uint32x4_t old=abcd;
        abcd=vsha256hq_u32(abcd,efgh,wk);
        efgh=vsha256h2q_u32(efgh,old,wk);
        if(i<12)w[j]=vsha256su1q_u32(vsha256su0q_u32(w[j],w[(j+1)&3]),w[(j+2)&3],w[(j+3)&3]);
    }
    vst1q_u32(ctx->state,vaddq_u32(abcd,initial_abcd));
    vst1q_u32(ctx->state+4,vaddq_u32(efgh,initial_efgh));
}
static pthread_once_t sha_once=PTHREAD_ONCE_INIT;
static int sha_enabled;
static void check_sha(void) {
    if(!(vkpatch_cpu_features()&VKPATCH_CPU_SHA2))return;
    vkpatch_sha256_context a={0},b={0};
    uint8_t data[64];
    for(unsigned i=0;i<8;i++)a.state[i]=b.state[i]=UINT32_C(0x10203040)+i*UINT32_C(0x10203);
    for(unsigned block=0;block<3;block++){
        for(unsigned i=0;i<64;i++)data[i]=(uint8_t)(i*13+block*71);
        transform_scalar(&a,data);transform_hw(&b,data);
        if(memcmp(a.state,b.state,sizeof(a.state)))return;
    }
    sha_enabled=1;
}
int vkpatch_sha256_hardware_available(void){pthread_once(&sha_once,check_sha);return sha_enabled;}
#else
int vkpatch_sha256_hardware_available(void){return 0;}
#endif
static void transform(vkpatch_sha256_context *ctx,const uint8_t *p) {
#if defined(__aarch64__) && defined(__clang__) && (defined(__ANDROID__) || defined(__APPLE__))
    if(ctx->hardware){transform_hw(ctx,p);return;}
#endif
    transform_scalar(ctx,p);
}
void vkpatch_sha256_init(vkpatch_sha256_context *ctx) {
    static const uint32_t initial[8]={0x6a09e667,0xbb67ae85,0x3c6ef372,0xa54ff53a,
                                      0x510e527f,0x9b05688c,0x1f83d9ab,0x5be0cd19};
    memset(ctx,0,sizeof(*ctx));
    memcpy(ctx->state,initial,sizeof(initial));
    ctx->hardware=vkpatch_sha256_hardware_available();
}
void vkpatch_sha256_update(vkpatch_sha256_context *ctx, const uint8_t *p, size_t count) {
    if (!count) return;
    ctx->length += (uint64_t)count;
    if (ctx->used) {
        size_t n=64-ctx->used;
        if (n>count) n=count;
        memcpy(ctx->block+ctx->used,p,n);
        ctx->used+=n; p+=n; count-=n;
        if (ctx->used==64) { transform(ctx,ctx->block); ctx->used=0; }
    }
    while (count>=64) { transform(ctx,p); p+=64; count-=64; }
    if (count) { memcpy(ctx->block,p,count); ctx->used=count; }
}
void vkpatch_sha256_final(vkpatch_sha256_context *ctx, uint8_t output[32]) {
    uint64_t bits=ctx->length*UINT64_C(8);
    ctx->block[ctx->used++]=0x80;
    if (ctx->used>56) {
        memset(ctx->block+ctx->used,0,64-ctx->used);
        transform(ctx,ctx->block); ctx->used=0;
    }
    memset(ctx->block+ctx->used,0,56-ctx->used);
    for (unsigned i=0;i<8;++i) ctx->block[63-i]=(uint8_t)(bits>>(8*i));
    transform(ctx,ctx->block);
    for (unsigned i=0;i<8;++i) {
        for (unsigned j=0;j<4;++j) output[4*i+j]=(uint8_t)(ctx->state[i]>>(24-8*j));
    }
    memset(ctx,0,sizeof(*ctx));
}
