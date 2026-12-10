#ifndef VKPATCH_MAPPING_H
#define VKPATCH_MAPPING_H
#include <stddef.h>
#include <stdint.h>
/* FIPS 180-4 streaming SHA-256, independent of OS executables. */
typedef struct {
    uint32_t state[8];
    uint64_t length;
    uint8_t block[64];
    size_t used;
    int hardware;
} vkpatch_sha256_context;
void vkpatch_sha256_init(vkpatch_sha256_context *ctx);
void vkpatch_sha256_update(vkpatch_sha256_context *ctx, const uint8_t *bytes, size_t count);
void vkpatch_sha256_final(vkpatch_sha256_context *ctx, uint8_t output[32]);
/* Runtime CPU capabilities, not global compiler architecture requirements. */
#define VKPATCH_CPU_SHA2 1u
#define VKPATCH_CPU_CRC32 2u
#define VKPATCH_CPU_NEON 4u
#define VKPATCH_CPU_SSE2 8u
uint32_t vkpatch_cpu_features(void);
int vkpatch_sha256_hardware_available(void);
int vkpatch_crc32_hardware_available(void);
uint32_t vkpatch_crc32_arm_update(uint32_t crc, const uint8_t *bytes, size_t count);
uint32_t vkpatch_cpu_prefix_mask(const uint8_t *bytes, size_t length, const uint32_t *patterns, size_t count);
/* Android GPU prefix screening. Zero means unavailable/error; output is then invalid. */
int vkpatch_gles_prefix_mask(const uint8_t *bytes, size_t length, const uint32_t *patterns, size_t pattern_count, uint32_t *mask);
#ifdef _WIN32
/* File is exclusively opened, newly created and deleted on close.
 * The view is read-only and remains valid after closing the file handle. */
void *vkpatch_mapping_create(const uint16_t *path);
int vkpatch_mapping_write(void *file, const void *bytes, size_t count);
void *vkpatch_mapping_view(void *file, uint64_t size);
void vkpatch_mapping_close(void *file);
void vkpatch_mapping_unmap(void *view);
#else
/* Native POSIX wrappers keep SDK-specific libc imports out of Swift. */
int vkpatch_posix_mapping_create(char *path_template);
int vkpatch_posix_mapping_write(int fd, const void *bytes, size_t count);
void *vkpatch_posix_mapping_view(int fd, size_t size);
void vkpatch_posix_mapping_unmap(void *view, size_t size);
void vkpatch_posix_close(int fd);
int vkpatch_posix_private_directory(const char *path);
int vkpatch_posix_workspace_lock(const char *path);
#endif
#endif
