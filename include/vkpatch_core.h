#ifndef VKPATCH_CORE_H
#define VKPATCH_CORE_H
#include <stdint.h>
#ifdef __cplusplus
extern "C" {
#endif
/* Version 1: UTF-8 JSON. Run on a worker thread. Callbacks are serialized,
 * their strings are borrowed until the callback returns. Context is caller-owned.
 * Result strings must be freed by vkpatch_core_free, never by free().
 * Null means invalid input pointer/UTF-8 or an unavailable response.
 * Do not concurrently write the same output or signing key. */
typedef void (*vkpatch_progress_callback)(const char *event_json, void *context);
int32_t vkpatch_core_api_version(void);
char *vkpatch_core_execute(const char *request_json, vkpatch_progress_callback callback, void *context);
void vkpatch_core_free(char *result);
#ifdef __cplusplus
}
#endif
#endif
