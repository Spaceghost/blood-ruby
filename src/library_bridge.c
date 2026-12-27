// Fixed entry points for optional, explicitly enabled gem adapters.
// The plugin lends its output for one callback. Copy it before the plugin
// releases its buffer and never expose a native pointer to Ruby.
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
typedef void (*AdapterFn)(const void *, size_t, void *, ReplyFn);

static pthread_mutex_t guard = PTHREAD_MUTEX_INITIALIZER;
typedef struct {
    const char *symbol;
    char *loaded;
    AdapterFn call;
} Adapter;
static Adapter adapters[] = {
    {.symbol = "br_commonmarker_v1"},
    {.symbol = "br_prism_v1"},
    {.symbol = "br_bcrypt_v1"},
};

static AdapterFn load_adapter(int32_t id, const char *path, size_t n) {
    if (id < 0 || (size_t)id >= sizeof(adapters) / sizeof(*adapters)) return NULL;
    Adapter *a = &adapters[id];
    if (!n || n > 4096 || path[0] != '/' || memchr(path, 0, n)) return NULL;
    pthread_mutex_lock(&guard);
    if (!a->loaded) {
        char *name = strndup(path, n);
        void *library = name ? dlopen(name, RTLD_NOW | RTLD_LOCAL) : NULL;
        if (library) {
            a->call = (AdapterFn)dlsym(library, a->symbol);
            if (!a->call) dlclose(library);
        }
        if (a->call) a->loaded = name;
        else free(name);
    }
    AdapterFn fn = a->loaded && strlen(a->loaded) == n && !memcmp(a->loaded, path, n) ? a->call : NULL;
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

void br_library(int32_t id, const char *path, size_t n, const void *input, size_t length, Reply *r) {
    *r = (Reply){.status = -1};
    AdapterFn fn = load_adapter(id, path, n);
    if (fn) fn(input, length, r, receive);
}

void br_library_copy(const Reply *r, void *dest, size_t size) {
    if (size && r->size == size && r->data) memcpy(dest, (void *)r->data, size);
    free((void *)r->data);
}
