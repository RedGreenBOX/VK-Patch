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
/* Optional v1 extension: one token per operation. Cancel from another thread.
 * Keep token alive until execution and all cancel calls return. Free once.
 * Cancellation is cooperative; it does not kill a running subprocess. */
void *vkpatch_core_cancel_token_create(void);
void vkpatch_core_cancel_token_cancel(void *token);
void vkpatch_core_cancel_token_free(void *token);
char *vkpatch_core_execute_cancellable(const char *request_json, vkpatch_progress_callback callback, void *context, void *token);
#ifdef __ANDROID__
/* Read-only profiles/identify with caller-owned app-private cache path. */
char *vkpatch_core_android_read(const char *request_json, const char *cache_directory);
/* Tool callback receives borrowed UTF-8 JSON, writes the requested log, and returns status.
 * It must finish synchronously. Context must remain alive through all callbacks. */
typedef int32_t (*vkpatch_tool_callback)(const char *command_json, void *context);
char *vkpatch_core_android_execute(const char *request_json, const char *configuration_json,
    vkpatch_tool_callback tool, vkpatch_progress_callback progress, void *context);
#endif
#ifdef __cplusplus
}
#endif
#endif
