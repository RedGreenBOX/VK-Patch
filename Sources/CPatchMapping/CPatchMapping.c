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
#include <errno.h>
#include <fcntl.h>
#include <stdlib.h>
#include <sys/file.h>
#include <sys/mman.h>
#include <sys/stat.h>
#include <unistd.h>

int vkpatch_posix_mapping_create(char *path_template) {
    if (!path_template) return -1;
    int fd = mkstemp(path_template);
    if (fd < 0) return -1;
    if (fcntl(fd, F_SETFD, FD_CLOEXEC) < 0 || unlink(path_template) != 0) {
        close(fd);
        unlink(path_template);
        return -1;
    }
    return fd;
}

int vkpatch_posix_mapping_write(int fd, const void *bytes, size_t count) {
    if (fd < 0 || (!bytes && count)) return 0;
    const unsigned char *cursor = bytes;
    while (count) {
        size_t chunk = count > 65536 ? 65536 : count;
        ssize_t written = write(fd, cursor, chunk);
        if (written < 0 && errno == EINTR) continue;
        if (written <= 0) return 0;
        cursor += written;
        count -= (size_t)written;
    }
    return 1;
}

void *vkpatch_posix_mapping_view(int fd, size_t size) {
    struct stat info;
    if (fd < 0 || !size || fstat(fd, &info) != 0 || info.st_size < 0 ||
        (uint64_t)info.st_size != (uint64_t)size) return NULL;
    void *view = mmap(NULL, size, PROT_READ, MAP_PRIVATE, fd, 0);
    return view == MAP_FAILED ? NULL : view;
}

void vkpatch_posix_mapping_unmap(void *view, size_t size) {
    if (view && size) munmap(view, size);
}

void vkpatch_posix_close(int fd) { if (fd >= 0) close(fd); }

int vkpatch_posix_private_directory(const char *path) {
    struct stat info;
    return path && lstat(path, &info) == 0 && S_ISDIR(info.st_mode) &&
           info.st_uid == geteuid() && (info.st_mode & 0077) == 0;
}

int vkpatch_posix_workspace_lock(const char *path) {
    if (!path) return -1;
    int fd = open(path, O_RDWR | O_CREAT | O_NOFOLLOW | O_CLOEXEC, 0600);
    if (fd < 0) return -1;
    struct stat info;
    if (fstat(fd, &info) != 0 || !S_ISREG(info.st_mode) ||
        info.st_uid != geteuid() || info.st_nlink != 1 ||
        flock(fd, LOCK_EX | LOCK_NB) != 0) {
        close(fd);
        return -1;
    }
    return fd;
}
#endif
