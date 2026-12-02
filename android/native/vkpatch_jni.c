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
