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
#endif
#endif
