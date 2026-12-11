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
#define VKPATCH_CPU_AVX2 16u
uint32_t vkpatch_cpu_features(void);
int vkpatch_sha256_hardware_available(void);
int vkpatch_crc32_hardware_available(void);
uint32_t vkpatch_crc32_arm_update(uint32_t crc, const uint8_t *bytes, size_t count);
uint32_t vkpatch_cpu_prefix_mask(const uint8_t *bytes, size_t length, const uint32_t *patterns, size_t count);

#define VKPATCH_PREFIX_TABLE_SIZE 128
#define VKPATCH_PREFIX_SHARDS 256
typedef struct {
    uint32_t word;
    uint32_t mask;
} vkpatch_prefix_entry;
/* A zero mask denotes an empty slot. Duplicate patterns share one slot. */
void vkpatch_prefix_table(const uint32_t *patterns, size_t count, vkpatch_prefix_entry *table);

/* Single-owner Android compute session. Each search releases the calling
 * thread's EGL binding. On failure it returns zero and leaves mask untouched. */
typedef struct vkpatch_gles_context vkpatch_gles_context;
vkpatch_gles_context *vkpatch_gles_create(void);
int vkpatch_gles_prefix_mask(vkpatch_gles_context *context, const uint8_t *bytes, size_t length,
                            const vkpatch_prefix_entry *table, uint32_t *mask);
void vkpatch_gles_destroy(vkpatch_gles_context *context);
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
