#include "CPatchMapping.h"
#if defined(__ANDROID__)
#include <EGL/egl.h>
#include <GLES3/gl31.h>
#include <dlfcn.h>
#include <stdlib.h>
#include <string.h>

/* Load platform libraries optionally. No mandatory GPU dependency and no
 * changes to the UI renderer. Only the current worker owns this context. */
#define EGL_FUNCTIONS(X) X(eglGetDisplay) X(eglInitialize) X(eglBindAPI) X(eglChooseConfig) X(eglCreatePbufferSurface) X(eglCreateContext) X(eglMakeCurrent) X(eglDestroyContext) X(eglDestroySurface) X(eglTerminate) X(eglGetCurrentContext)
#define GL_FUNCTIONS(X) X(glGetIntegerv) X(glGetString) X(glGetError) X(glCreateShader) X(glShaderSource) X(glCompileShader) X(glGetShaderiv) X(glCreateProgram) X(glAttachShader) X(glLinkProgram) X(glGetProgramiv) X(glDeleteShader) X(glDeleteProgram) X(glUseProgram) X(glGenBuffers) X(glDeleteBuffers) X(glBindBuffer) X(glBufferData) X(glBindBufferBase) X(glGetUniformLocation) X(glUniform1ui) X(glDispatchCompute) X(glMemoryBarrier) X(glMapBufferRange) X(glUnmapBuffer)
#define DECLARE(name) __typeof__(&name) name;
typedef struct { EGL_FUNCTIONS(DECLARE) GL_FUNCTIONS(DECLARE) } Api;
#undef DECLARE
static const char shader[] =
    "#version 310 es\n"
    "precision highp int;\n"
    "layout(local_size_x=64) in;\n"
    "layout(std430,binding=0) readonly buffer Input { uint words[]; };\n"
    "layout(std430,binding=1) readonly buffer Patterns { uint patterns[]; };\n"
    "layout(std430,binding=2) buffer Result { uint result; };\n"
    "uniform uint starts; uniform uint count;\n"
    "void main(){ uint i=gl_GlobalInvocationID.x; uint base=i*4u;"
    "if(base>=starts)return; uint a=words[i]; uint b=words[i+1u]; uint hits=0u;"
    "for(uint j=0u;j<4u && base+j<starts;++j){"
    "uint v=j==0u?a:((a>>(j*8u))|(b<<(32u-j*8u)));"
    "for(uint p=0u;p<count;++p){if(v==patterns[p])hits|=1u<<p;}}"
    "if(hits!=0u)atomicOr(result,hits); }\n";
int vkpatch_gles_prefix_mask(const uint8_t *bytes,size_t length,const uint32_t *patterns,size_t count,uint32_t *mask) {
    if(!bytes||!patterns||!mask||length<4||count<1||count>32) return 0;
    int ok=0, initialized=0, current=0; Api api={0};
    void *egl=dlopen("libEGL.so",RTLD_NOW|RTLD_LOCAL), *gles=dlopen("libGLESv2.so",RTLD_NOW|RTLD_LOCAL);
    EGLDisplay display=EGL_NO_DISPLAY; EGLContext context=EGL_NO_CONTEXT; EGLSurface surface=EGL_NO_SURFACE;
    GLuint program=0, compute=0, buffers[3]={0}; uint8_t *staging=NULL;
    if(!egl||!gles) goto cleanup;
#define LOAD_E(name) do { api.name=(__typeof__(api.name))dlsym(egl,#name); if(!api.name)goto cleanup; } while(0);
#define LOAD_G(name) do { api.name=(__typeof__(api.name))dlsym(gles,#name); if(!api.name)goto cleanup; } while(0);
    EGL_FUNCTIONS(LOAD_E)
    GL_FUNCTIONS(LOAD_G)
#undef LOAD_E
#undef LOAD_G
    // Do not steal a context owned by an existing renderer on this thread.
    if(api.eglGetCurrentContext()!=EGL_NO_CONTEXT)goto cleanup;
    display=api.eglGetDisplay(EGL_DEFAULT_DISPLAY);
    if(display==EGL_NO_DISPLAY||!api.eglInitialize(display,NULL,NULL))goto cleanup;
    initialized=1;
    if(!api.eglBindAPI(EGL_OPENGL_ES_API))goto cleanup;
    const EGLint config_attrs[]={EGL_SURFACE_TYPE,EGL_PBUFFER_BIT,EGL_RENDERABLE_TYPE,0x0040,EGL_NONE};
    EGLConfig cfg; EGLint configs=0;
    if(!api.eglChooseConfig(display,config_attrs,&cfg,1,&configs)||configs<1)goto cleanup;
    const EGLint surf_attrs[]={EGL_WIDTH,1,EGL_HEIGHT,1,EGL_NONE};
    const EGLint ctx_attrs[]={EGL_CONTEXT_CLIENT_VERSION,3,EGL_NONE};
    surface=api.eglCreatePbufferSurface(display,cfg,surf_attrs);
    context=api.eglCreateContext(display,cfg,EGL_NO_CONTEXT,ctx_attrs);
    if(surface==EGL_NO_SURFACE||context==EGL_NO_CONTEXT||!api.eglMakeCurrent(display,surface,surface,context))goto cleanup;
    current=1;
    GLint major=0,minor=0;
    api.glGetIntegerv(GL_MAJOR_VERSION,&major); api.glGetIntegerv(GL_MINOR_VERSION,&minor);
    if(major<3||(major==3&&minor<1))goto cleanup;
    const char *renderer=(const char *)api.glGetString(GL_RENDERER);
    if(!renderer||strstr(renderer,"SwiftShader")||strstr(renderer,"llvmpipe")||strstr(renderer,"softpipe"))goto cleanup;
    compute=api.glCreateShader(GL_COMPUTE_SHADER); if(!compute)goto cleanup;
    const GLchar *src=shader;
    api.glShaderSource(compute,1,&src,NULL); api.glCompileShader(compute);
    GLint status=0; api.glGetShaderiv(compute,GL_COMPILE_STATUS,&status); if(!status)goto cleanup;
    program=api.glCreateProgram(); if(!program)goto cleanup;
    api.glAttachShader(program,compute); api.glLinkProgram(program);
    api.glGetProgramiv(program,GL_LINK_STATUS,&status); if(!status)goto cleanup;
    api.glUseProgram(program);
    GLint starts_loc=api.glGetUniformLocation(program,"starts"),count_loc=api.glGetUniformLocation(program,"count");
    if(starts_loc<0||count_loc<0)goto cleanup;
    api.glUniform1ui(count_loc,(GLuint)count);
    api.glGenBuffers(3,buffers); if(!buffers[0]||!buffers[1]||!buffers[2])goto cleanup;
    api.glBindBuffer(GL_SHADER_STORAGE_BUFFER,buffers[1]);
    api.glBufferData(GL_SHADER_STORAGE_BUFFER,(GLsizeiptr)(count*4),patterns,GL_STATIC_DRAW);
    api.glBindBufferBase(GL_SHADER_STORAGE_BUFFER,1,buffers[1]);
    const size_t chunk=4u*1024u*1024u;
    staging=malloc(chunk+8); if(!staging)goto cleanup;
    uint32_t result=0;
    const uint32_t all=count==32?UINT32_MAX:((UINT32_C(1)<<count)-1);
    // Each chunk owns its start offsets, with three bytes of lookahead.
    // Two padded words make unaligned loads safe at the end.
    for(size_t offset=0;offset<length-3;) {
        size_t starts=length-3-offset; if(starts>chunk)starts=chunk;
        size_t copied=starts+3, padded=((copied+3)&~(size_t)3)+4;
        memcpy(staging,bytes+offset,copied); memset(staging+copied,0,padded-copied);
        api.glBindBuffer(GL_SHADER_STORAGE_BUFFER,buffers[0]);
        api.glBufferData(GL_SHADER_STORAGE_BUFFER,(GLsizeiptr)padded,staging,GL_STREAM_DRAW);
        api.glBindBufferBase(GL_SHADER_STORAGE_BUFFER,0,buffers[0]);
        api.glBindBuffer(GL_SHADER_STORAGE_BUFFER,buffers[2]);
        api.glBufferData(GL_SHADER_STORAGE_BUFFER,4,&result,GL_DYNAMIC_COPY);
        api.glBindBufferBase(GL_SHADER_STORAGE_BUFFER,2,buffers[2]);
        api.glUniform1ui(starts_loc,(GLuint)starts);
        api.glDispatchCompute((GLuint)((starts+255)/256),1,1);
        api.glMemoryBarrier(GL_SHADER_STORAGE_BARRIER_BIT|GL_BUFFER_UPDATE_BARRIER_BIT);
        api.glBindBuffer(GL_SHADER_STORAGE_BUFFER,buffers[2]);
        const uint32_t *mapped=api.glMapBufferRange(GL_SHADER_STORAGE_BUFFER,0,4,GL_MAP_READ_BIT);
        if(!mapped)goto cleanup;
        result=*mapped;
        if(!api.glUnmapBuffer(GL_SHADER_STORAGE_BUFFER)||api.glGetError()!=GL_NO_ERROR)goto cleanup;
        offset+=starts;
        if(result==all)break;
    }
    *mask=result; ok=1;
cleanup:
    free(staging);
    if(current) {
        api.glDeleteBuffers(3,buffers);
        if(program)api.glDeleteProgram(program);
        if(compute)api.glDeleteShader(compute);
        api.eglMakeCurrent(display,EGL_NO_SURFACE,EGL_NO_SURFACE,EGL_NO_CONTEXT);
    }
    if(context!=EGL_NO_CONTEXT)api.eglDestroyContext(display,context);
    if(surface!=EGL_NO_SURFACE)api.eglDestroySurface(display,surface);
    // Balance this worker's eglInitialize. Android EGL reference-counts
    // initialization; no renderer context was taken over.
    if(initialized)api.eglTerminate(display);
    if(gles)dlclose(gles);
    if(egl)dlclose(egl);
    return ok;
}
#else
int vkpatch_gles_prefix_mask(const uint8_t *bytes,size_t length,const uint32_t *patterns,size_t count,uint32_t *mask) {
    (void)bytes;(void)length;(void)patterns;(void)count;(void)mask;return 0;
}
#endif
