#include <jni.h>
#include <stdlib.h>
#include <string.h>
#include "vkpatch_core.h"

static char *copy_bytes(JNIEnv *env, jbyteArray array) {
    if (!array) return NULL;
    jsize n = (*env)->GetArrayLength(env, array);
    if (n <= 0 || n > 1024 * 1024) return NULL;
    char *value = malloc((size_t)n + 1);
    if (!value) return NULL;
    (*env)->GetByteArrayRegion(env, array, 0, n, (jbyte *)value);
    if ((*env)->ExceptionCheck(env) || memchr(value, 0, (size_t)n)) {
        free(value);
        return NULL;
    }
    value[n] = 0;
    return value;
}

JNIEXPORT jint JNICALL Java_org_redgreenbox_vkpatch_NativeCore_apiVersion(JNIEnv *env, jobject self) {
    (void)env; (void)self;
    return vkpatch_core_api_version();
}

JNIEXPORT jbyteArray JNICALL Java_org_redgreenbox_vkpatch_NativeCore_read(JNIEnv *env, jobject self,
                                                                       jbyteArray request, jbyteArray directory) {
    (void)self;
    char *json = copy_bytes(env, request);
    char *cache = copy_bytes(env, directory);
    char *response = json && cache ? vkpatch_core_android_read(json, cache) : NULL;
    free(json); free(cache);
    if (!response) return NULL;
    size_t n = strlen(response);
    jbyteArray result = NULL;
    if (n <= 32 * 1024 * 1024) {
        result = (*env)->NewByteArray(env, (jsize)n);
        if (result) (*env)->SetByteArrayRegion(env, result, 0, (jsize)n, (const jbyte *)response);
    }
    vkpatch_core_free(response);
    return result;
}


/* The host object is valid until synchronous core execution has returned.
 * Swift may call from a worker thread; attach only when necessary. */
typedef struct {
    JavaVM *vm;
    jobject host;
    jmethodID execute;
    jmethodID progress;
} host_context;

static JNIEnv *host_env(host_context *host, int *attached) {
    JNIEnv *env = NULL;
    *attached = 0;
    jint state = (*host->vm)->GetEnv(host->vm, (void **)&env, JNI_VERSION_1_6);
    if (state == JNI_EDETACHED) {
        if ((*host->vm)->AttachCurrentThread(host->vm, &env, NULL) != JNI_OK) return NULL;
        *attached = 1;
    } else if (state != JNI_OK) return NULL;
    return env;
}

static jbyteArray message_bytes(JNIEnv *env, const char *json) {
    if (!json) return NULL;
    size_t n = strlen(json);
    if (n > 32 * 1024 * 1024) return NULL;
    jbyteArray bytes = (*env)->NewByteArray(env, (jsize)n);
    if (bytes) (*env)->SetByteArrayRegion(env, bytes, 0, (jsize)n, (const jbyte *)json);
    return bytes;
}

/* Return bounded structured failures instead of silently dropping a response.
 * Do not suppress a pending VM exception (e.g. OutOfMemoryError). */
static jbyteArray failure_bytes(JNIEnv *env, const char *json) {
    if ((*env)->ExceptionCheck(env)) return NULL;
    return message_bytes(env, json);
}

static int32_t execute_tool(const char *json, void *context) {
    host_context *host = context;
    int attached;
    JNIEnv *env = host_env(host, &attached);
    if (!env) return -1;
    jbyteArray bytes = message_bytes(env, json);
    jint result = -1;
    if (bytes && !(*env)->ExceptionCheck(env))
        result = (*env)->CallIntMethod(env, host->host, host->execute, bytes);
    if ((*env)->ExceptionCheck(env)) { (*env)->ExceptionClear(env); result = -1; }
    if (bytes) (*env)->DeleteLocalRef(env, bytes);
    if (attached) (*host->vm)->DetachCurrentThread(host->vm);
    return result;
}

static void progress_event(const char *json, void *context) {
    host_context *host = context;
    int attached;
    JNIEnv *env = host_env(host, &attached);
    if (!env) return;
    jbyteArray bytes = message_bytes(env, json);
    if (bytes && !(*env)->ExceptionCheck(env))
        (*env)->CallVoidMethod(env, host->host, host->progress, bytes);
    if ((*env)->ExceptionCheck(env)) (*env)->ExceptionClear(env);
    if (bytes) (*env)->DeleteLocalRef(env, bytes);
    if (attached) (*host->vm)->DetachCurrentThread(host->vm);
}

JNIEXPORT jbyteArray JNICALL Java_org_redgreenbox_vkpatch_NativeCore_executeHosted(
    JNIEnv *env, jobject self, jbyteArray request, jbyteArray configuration, jobject handler) {
    (void)self;
    if (!handler) return failure_bytes(env, "{\"version\":1,\"ok\":false,\"code\":\"JNI_HANDLER\",\"error\":\"Android host handler missing\"}");
    char *json = copy_bytes(env, request);
    char *config = copy_bytes(env, configuration);
    if (!json || !config || (*env)->ExceptionCheck(env)) {
        free(json); free(config);
        return failure_bytes(env, "{\"version\":1,\"ok\":false,\"code\":\"JNI_REQUEST\",\"error\":\"Invalid JNI request or configuration\"}");
    }
    host_context host = {0};
    jclass cls = (*env)->GetObjectClass(env, handler);
    if (cls && !(*env)->ExceptionCheck(env)) {
        host.execute = (*env)->GetMethodID(env, cls, "executeTool", "([B)I");
        if (host.execute && !(*env)->ExceptionCheck(env))
            host.progress = (*env)->GetMethodID(env, cls, "progressEvent", "([B)V");
        (*env)->DeleteLocalRef(env, cls);
    }
    char *response = NULL;
    if (host.execute && host.progress && !(*env)->ExceptionCheck(env) &&
        (*env)->GetJavaVM(env, &host.vm) == JNI_OK) {
        host.host = (*env)->NewGlobalRef(env, handler);
        if (host.host && !(*env)->ExceptionCheck(env))
            response = vkpatch_core_android_execute(json, config, execute_tool, progress_event, &host);
        if (host.host) (*env)->DeleteGlobalRef(env, host.host);
    }
    free(json); free(config);
    if (!response) return failure_bytes(env, "{\"version\":1,\"ok\":false,\"code\":\"JNI_EMPTY\",\"error\":\"Android core returned no result after host dispatch\"}");
    if (strlen(response) > 32 * 1024 * 1024) {
        vkpatch_core_free(response);
        return failure_bytes(env, "{\"version\":1,\"ok\":false,\"code\":\"JNI_RESPONSE_LIMIT\",\"error\":\"Core report exceeds 32 MiB transfer limit\"}");
    }
    jbyteArray result = message_bytes(env, response);
    vkpatch_core_free(response);
    return result;
}
