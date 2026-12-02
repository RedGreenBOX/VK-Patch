#include "CPatchMapping.h"
#ifdef _WIN32
#define WIN32_LEAN_AND_MEAN
#include <windows.h>

void *vkpatch_mapping_create(const uint16_t *path) {
    if (!path) return NULL;
    HANDLE file = CreateFileW((LPCWSTR)path, GENERIC_READ | GENERIC_WRITE | DELETE,
        0, NULL, CREATE_NEW, FILE_ATTRIBUTE_TEMPORARY | FILE_FLAG_DELETE_ON_CLOSE, NULL);
    return file == INVALID_HANDLE_VALUE ? NULL : file;
}

int vkpatch_mapping_write(void *file, const void *bytes, size_t count) {
    if (!file || (!bytes && count)) return 0;
    const unsigned char *cursor = (const unsigned char *)bytes;
    while (count) {
        DWORD chunk = count > 65536 ? 65536 : (DWORD)count;
        DWORD written = 0;
        if (!WriteFile((HANDLE)file, cursor, chunk, &written, NULL) || written != chunk) return 0;
        cursor += written;
        count -= written;
    }
    return 1;
}

void *vkpatch_mapping_view(void *file, uint64_t size) {
    if (!file || !size || size > (uint64_t)SIZE_MAX) return NULL;
    LARGE_INTEGER actual;
    if (!GetFileSizeEx((HANDLE)file, &actual) || actual.QuadPart < 0 ||
        (uint64_t)actual.QuadPart != size) return NULL;
    HANDLE mapping = CreateFileMappingW((HANDLE)file, NULL, PAGE_READONLY, 0, 0, NULL);
    if (!mapping) return NULL;
    void *view = MapViewOfFile(mapping, FILE_MAP_READ, 0, 0, (SIZE_T)size);
    CloseHandle(mapping);
    return view;
}

void vkpatch_mapping_close(void *file) {
    if (file) CloseHandle((HANDLE)file);
}

void vkpatch_mapping_unmap(void *view) {
    if (view) UnmapViewOfFile(view);
}
#else
/* POSIX keeps the existing Swift mmap implementation. */
typedef int vkpatch_mapping_posix_translation_unit;
#endif
