#ifndef VKPATCH_MAPPING_H
#define VKPATCH_MAPPING_H
#include <stddef.h>
#include <stdint.h>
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
