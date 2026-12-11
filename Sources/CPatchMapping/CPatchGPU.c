#include "CPatchMapping.h"

#if defined(__ANDROID__)
#include <EGL/egl.h>
#include <GLES3/gl31.h>
#include <dlfcn.h>
#include <stdlib.h>
#include <string.h>

/* Load GPU support optionally. The unshared context is current only during
 * setup and a synchronous search, so it can be reused by sequential workers. */
#define EGL_FUNCTIONS(X) X(eglGetDisplay) X(eglInitialize) X(eglBindAPI) X(eglQueryAPI) X(eglChooseConfig) X(eglCreatePbufferSurface) X(eglCreateContext) X(eglMakeCurrent) X(eglDestroyContext) X(eglDestroySurface) X(eglTerminate) X(eglGetCurrentContext)
#define GL_FUNCTIONS(X) X(glGetIntegerv) X(glGetString) X(glGetError) X(glCreateShader) X(glShaderSource) X(glCompileShader) X(glGetShaderiv) X(glCreateProgram) X(glAttachShader) X(glLinkProgram) X(glGetProgramiv) X(glDeleteShader) X(glUseProgram) X(glGenBuffers) X(glBindBuffer) X(glBufferData) X(glBufferSubData) X(glBindBufferBase) X(glGetUniformLocation) X(glUniform1ui) X(glDispatchCompute) X(glMemoryBarrier) X(glMapBufferRange) X(glUnmapBuffer)
#define DECLARE(name) __typeof__(&name) name;
typedef struct { EGL_FUNCTIONS(DECLARE) GL_FUNCTIONS(DECLARE) } Api;
#undef DECLARE

struct vkpatch_gles_context {
    Api api;
    void *egl_library;
    void *gles_library;
    EGLDisplay display;
    EGLContext context;
    EGLSurface surface;
    int initialized;
    GLint starts_location;
    GLuint buffers[3];
};

#define STRING_VALUE(x) #x
#define STRING(x) STRING_VALUE(x)
enum { CHUNK_BYTES = 4 * 1024 * 1024 };
static const char shader[] =
    "#version 310 es\n"
    "precision highp int;\n"
    "layout(local_size_x=64) in;\n"
    "layout(std430,binding=0) readonly buffer Input { uint words[]; };\n"
    "layout(std430,binding=1) readonly buffer Patterns { uvec2 patterns[]; };\n"
    "layout(std430,binding=2) buffer Result { uint result[]; };\n"
    "uniform uint starts;\n"
    "uint hit(uint word) {\n"
    "    uint hash=(word^(word>>16u))*0x7feb352du;\n"
    "    uint slot=(hash^(hash>>15u))&(" STRING(VKPATCH_PREFIX_TABLE_SIZE) "u-1u);\n"
    "    uvec2 entry=patterns[slot];\n"
    "    while(entry.y!=0u && entry.x!=word) {\n"
    "        slot=(slot+1u)&(" STRING(VKPATCH_PREFIX_TABLE_SIZE) "u-1u); entry=patterns[slot];\n"
    "    }\n"
    "    return entry.y;\n"
    "}\n"
    "void main() {\n"
    "    uint i=gl_GlobalInvocationID.x, base=i*4u;\n"
    "    if(base>=starts)return;\n"
    "    uint a=words[i], hits=hit(a);\n"
    "    if(base+1u<starts) {\n"
    "        uint b=words[i+1u];\n"
    "        for(uint j=1u;j<4u && base+j<starts;++j)hits|=hit((a>>(j*8u))|(b<<(32u-j*8u)));\n"
    "    }\n"
    "    if(hits!=0u)atomicOr(result[gl_WorkGroupID.x&(" STRING(VKPATCH_PREFIX_SHARDS) "u-1u)],hits);\n"
    "}\n";
#undef STRING
#undef STRING_VALUE

void vkpatch_gles_destroy(vkpatch_gles_context *ctx) {
    if (!ctx) return;
    if (ctx->context != EGL_NO_CONTEXT) ctx->api.eglDestroyContext(ctx->display, ctx->context);
    if (ctx->surface != EGL_NO_SURFACE) ctx->api.eglDestroySurface(ctx->display, ctx->surface);
    if (ctx->initialized) ctx->api.eglTerminate(ctx->display);
    if (ctx->gles_library) dlclose(ctx->gles_library);
    if (ctx->egl_library) dlclose(ctx->egl_library);
    free(ctx);
}

static int configure_compute(vkpatch_gles_context *ctx) {
    Api *api = &ctx->api;
    GLint major = 0, minor = 0;
    api->glGetIntegerv(GL_MAJOR_VERSION, &major);
    api->glGetIntegerv(GL_MINOR_VERSION, &minor);
    if (major < 3 || (major == 3 && minor < 1)) return 0;
    const char *renderer = (const char *)api->glGetString(GL_RENDERER);
    if (!renderer || strstr(renderer, "SwiftShader") || strstr(renderer, "llvmpipe") ||
        strstr(renderer, "softpipe")) return 0;

    GLuint compute = api->glCreateShader(GL_COMPUTE_SHADER);
    if (!compute) return 0;
    const GLchar *source = shader;
    api->glShaderSource(compute, 1, &source, NULL);
    api->glCompileShader(compute);
    GLint status = 0;
    api->glGetShaderiv(compute, GL_COMPILE_STATUS, &status);
    if (!status) return 0;
    GLuint program = api->glCreateProgram();
    if (!program) return 0;
    api->glAttachShader(program, compute);
    api->glLinkProgram(program);
    api->glDeleteShader(compute);
    api->glGetProgramiv(program, GL_LINK_STATUS, &status);
    if (!status) return 0;
    ctx->starts_location = api->glGetUniformLocation(program, "starts");
    if (ctx->starts_location < 0) return 0;
    api->glUseProgram(program);

    api->glGenBuffers(3, ctx->buffers);
    if (!ctx->buffers[0] || !ctx->buffers[1] || !ctx->buffers[2]) return 0;
    const GLsizeiptr sizes[] = {CHUNK_BYTES + 4,
                               VKPATCH_PREFIX_TABLE_SIZE * sizeof(vkpatch_prefix_entry),
                               VKPATCH_PREFIX_SHARDS * sizeof(uint32_t)};
    for (GLuint i = 0; i < 3; ++i) {
        api->glBindBuffer(GL_SHADER_STORAGE_BUFFER, ctx->buffers[i]);
        api->glBufferData(GL_SHADER_STORAGE_BUFFER, sizes[i], NULL, GL_DYNAMIC_DRAW);
        api->glBindBufferBase(GL_SHADER_STORAGE_BUFFER, i, ctx->buffers[i]);
    }
    return api->glGetError() == GL_NO_ERROR;
}

static int configure_context(vkpatch_gles_context *ctx) {
    Api *api = &ctx->api;
    ctx->display = api->eglGetDisplay(EGL_DEFAULT_DISPLAY);
    if (ctx->display == EGL_NO_DISPLAY || !api->eglInitialize(ctx->display, NULL, NULL)) return 0;
    ctx->initialized = 1;
    const EGLint config_attrs[] = {EGL_SURFACE_TYPE, EGL_PBUFFER_BIT,
                                  EGL_RENDERABLE_TYPE, EGL_OPENGL_ES3_BIT, EGL_NONE};
    EGLConfig cfg;
    EGLint configs = 0;
    if (!api->eglChooseConfig(ctx->display, config_attrs, &cfg, 1, &configs) || configs < 1) return 0;
    const EGLint surface_attrs[] = {EGL_WIDTH, 1, EGL_HEIGHT, 1, EGL_NONE};
    const EGLint context_attrs[] = {EGL_CONTEXT_CLIENT_VERSION, 3, EGL_NONE};
    ctx->surface = api->eglCreatePbufferSurface(ctx->display, cfg, surface_attrs);
    ctx->context = api->eglCreateContext(ctx->display, cfg, EGL_NO_CONTEXT, context_attrs);
    if (ctx->surface == EGL_NO_SURFACE || ctx->context == EGL_NO_CONTEXT ||
        !api->eglMakeCurrent(ctx->display, ctx->surface, ctx->surface, ctx->context)) return 0;
    int ok = configure_compute(ctx);
    return api->eglMakeCurrent(ctx->display, EGL_NO_SURFACE, EGL_NO_SURFACE, EGL_NO_CONTEXT) && ok;
}

vkpatch_gles_context *vkpatch_gles_create(void) {
    vkpatch_gles_context *ctx = calloc(1, sizeof(*ctx));
    if (!ctx) return NULL;
    ctx->egl_library = dlopen("libEGL.so", RTLD_NOW | RTLD_LOCAL);
    ctx->gles_library = dlopen("libGLESv2.so", RTLD_NOW | RTLD_LOCAL);
    if (!ctx->egl_library || !ctx->gles_library) goto failed;
#define LOAD_E(name) do { ctx->api.name = (__typeof__(ctx->api.name))dlsym(ctx->egl_library, #name); if (!ctx->api.name) goto failed; } while (0);
#define LOAD_G(name) do { ctx->api.name = (__typeof__(ctx->api.name))dlsym(ctx->gles_library, #name); if (!ctx->api.name) goto failed; } while (0);
    EGL_FUNCTIONS(LOAD_E)
    GL_FUNCTIONS(LOAD_G)
#undef LOAD_E
#undef LOAD_G
    if (ctx->api.eglGetCurrentContext() != EGL_NO_CONTEXT) goto failed;
    EGLenum previous = ctx->api.eglQueryAPI();
    if (!ctx->api.eglBindAPI(EGL_OPENGL_ES_API)) goto failed;
    int ok = configure_context(ctx);
    if (ctx->api.eglBindAPI(previous) && ok) return ctx;

failed:
    vkpatch_gles_destroy(ctx);
    return NULL;
}

static void upload(Api *api, const uint8_t *bytes, size_t available, size_t copied) {
    size_t rounded = (copied + 3) & ~(size_t)3;
    size_t aligned = rounded <= available ? rounded : copied & ~(size_t)3;
    if (aligned) api->glBufferSubData(GL_SHADER_STORAGE_BUFFER, 0, (GLsizeiptr)aligned, bytes);
    if (aligned < rounded) {
        uint32_t tail = 0;
        memcpy(&tail, bytes + aligned, copied - aligned);
        api->glBufferSubData(GL_SHADER_STORAGE_BUFFER, (GLintptr)aligned, sizeof(tail), &tail);
    }
}

int vkpatch_gles_prefix_mask(vkpatch_gles_context *ctx, const uint8_t *bytes, size_t length,
                            const vkpatch_prefix_entry *table, uint32_t *mask) {
    if (!ctx || !bytes || length < 4 || !table || !mask) return 0;
    Api *api = &ctx->api;
    if (api->eglGetCurrentContext() != EGL_NO_CONTEXT) return 0;
    EGLenum previous = api->eglQueryAPI();
    if (!api->eglBindAPI(EGL_OPENGL_ES_API)) return 0;
    if (!api->eglMakeCurrent(ctx->display, ctx->surface, ctx->surface, ctx->context)) {
        api->eglBindAPI(previous);
        return 0;
    }

    api->glBindBuffer(GL_SHADER_STORAGE_BUFFER, ctx->buffers[1]);
    api->glBufferSubData(GL_SHADER_STORAGE_BUFFER, 0, VKPATCH_PREFIX_TABLE_SIZE * sizeof(*table), table);
    uint32_t zeros[VKPATCH_PREFIX_SHARDS] = {0};
    api->glBindBuffer(GL_SHADER_STORAGE_BUFFER, ctx->buffers[2]);
    api->glBufferSubData(GL_SHADER_STORAGE_BUFFER, 0, sizeof(zeros), zeros);
    api->glBindBuffer(GL_SHADER_STORAGE_BUFFER, ctx->buffers[0]);
    for (size_t offset = 0; offset < length - 3;) {
        size_t starts = length - 3 - offset;
        if (starts > CHUNK_BYTES) starts = CHUNK_BYTES;
        // A chunk owns its starts and borrows three bytes from the next one.
        upload(api, bytes + offset, length - offset, starts + 3);
        api->glUniform1ui(ctx->starts_location, (GLuint)starts);
        api->glDispatchCompute((GLuint)((starts + 255) / 256), 1, 1);
        api->glMemoryBarrier(GL_SHADER_STORAGE_BARRIER_BIT);
        offset += starts;
    }
    api->glMemoryBarrier(GL_BUFFER_UPDATE_BARRIER_BIT);
    api->glBindBuffer(GL_SHADER_STORAGE_BUFFER, ctx->buffers[2]);
    const uint32_t *mapped = api->glMapBufferRange(GL_SHADER_STORAGE_BUFFER, 0, sizeof(zeros), GL_MAP_READ_BIT);
    uint32_t result = 0;
    int ok = 0;
    if (mapped) {
        for (size_t i = 0; i < VKPATCH_PREFIX_SHARDS; ++i) result |= mapped[i];
        ok = api->glUnmapBuffer(GL_SHADER_STORAGE_BUFFER);
    }
    if (api->glGetError() != GL_NO_ERROR) ok = 0;
    if (!api->eglMakeCurrent(ctx->display, EGL_NO_SURFACE, EGL_NO_SURFACE, EGL_NO_CONTEXT)) ok = 0;
    if (!api->eglBindAPI(previous)) ok = 0;
    if (ok) *mask = result;
    return ok;
}
#else
vkpatch_gles_context *vkpatch_gles_create(void) { return NULL; }
int vkpatch_gles_prefix_mask(vkpatch_gles_context *ctx, const uint8_t *bytes, size_t length,
                            const vkpatch_prefix_entry *table, uint32_t *mask) {
    (void)ctx;
    (void)bytes;
    (void)length;
    (void)table;
    (void)mask;
    return 0;
}
void vkpatch_gles_destroy(vkpatch_gles_context *ctx) { (void)ctx; }
#endif
