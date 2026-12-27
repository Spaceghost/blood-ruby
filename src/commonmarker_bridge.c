// Optional Commonmarker adapter, selected by the interpreter's user.
// The plugin lends its output for one callback. Copy it before Rust
// releases the string and never expose a native pointer to Ruby.
#define _POSIX_C_SOURCE 200809L
#include <dlfcn.h>
#include <pthread.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>

typedef struct {
    uintptr_t data;
    size_t size;
    int32_t status;
} Reply;
typedef void (*ReplyFn)(void *, int32_t, const void *, size_t);
typedef void (*RenderFn)(const void *, size_t, void *, ReplyFn);

static pthread_mutex_t guard = PTHREAD_MUTEX_INITIALIZER;
static RenderFn render;
static char *loaded;

static RenderFn load_renderer(const char *path, size_t n) {
    if (!n || n > 4096 || path[0] != '/' || memchr(path, 0, n)) return NULL;
    pthread_mutex_lock(&guard);
    if (!loaded) {
        char *name = strndup(path, n);
        void *library = name ? dlopen(name, RTLD_NOW | RTLD_LOCAL) : NULL;
        if (library) {
            render = (RenderFn)dlsym(library, "br_commonmarker_v1");
            if (!render) dlclose(library);
        }
        if (render) loaded = name;
        else free(name);
    }
    RenderFn fn = loaded && strlen(loaded) == n && !memcmp(loaded, path, n) ? render : NULL;
    pthread_mutex_unlock(&guard);
    return fn;
}

static void receive(void *context, int32_t status, const void *data, size_t size) {
    Reply *r = context;
    if (size > (128u << 20) || r->status != -1 || (size && !data)) return;
    void *copy = NULL;
    if (size) {
        copy = malloc(size);
        if (!copy) { r->status = -2; return; }
        memcpy(copy, data, size);
    }
    *r = (Reply){(uintptr_t)copy, size, status};
}

void br_commonmarker(const char *path, size_t n, const void *input, size_t length, Reply *r) {
    *r = (Reply){.status = -1};
    RenderFn fn = load_renderer(path, n);
    if (fn) fn(input, length, r, receive);
}

void br_commonmarker_copy(const Reply *r, void *dest, size_t size) {
    if (size && r->size == size && r->data) memcpy(dest, (void *)r->data, size);
    free((void *)r->data);
}
