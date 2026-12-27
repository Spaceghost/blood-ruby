// The Ruby wrapper buffers one complete message. Use the installed OpenSSL
// 3 provider for CBC, including padding and finalization. No context or
// secret crosses a Ruby callback. This library is optional on Linux.
#include <dlfcn.h>
#include <limits.h>
#include <pthread.h>
#include <stdint.h>
#include <stddef.h>

typedef struct evp_cipher_ctx_st EVP_CIPHER_CTX;
typedef struct evp_cipher_st EVP_CIPHER;
typedef struct ossl_lib_ctx_st OSSL_LIB_CTX;
typedef struct ossl_param_st OSSL_PARAM;

typedef struct {
    EVP_CIPHER *(*fetch)(OSSL_LIB_CTX *, const char *, const char *);
    void (*release)(EVP_CIPHER *);
    EVP_CIPHER_CTX *(*create)(void);
    void (*destroy)(EVP_CIPHER_CTX *);
    int (*init)(EVP_CIPHER_CTX *, const EVP_CIPHER *, const unsigned char *,
                const unsigned char *, int, const OSSL_PARAM *);
    int (*update)(EVP_CIPHER_CTX *, unsigned char *, int *, const unsigned char *, int);
    int (*final)(EVP_CIPHER_CTX *, unsigned char *, int *);
    void (*cleanse)(void *, size_t);
    void (*clear_error)(void);
} Evp;

static pthread_once_t once = PTHREAD_ONCE_INIT;
static Evp evp;
static void load_evp(void) {
    void *lib = dlopen("libcrypto.so.3", RTLD_NOW | RTLD_LOCAL);
    if (!lib) return;
    Evp api = {
        .fetch = dlsym(lib, "EVP_CIPHER_fetch"),
        .release = dlsym(lib, "EVP_CIPHER_free"),
        .create = dlsym(lib, "EVP_CIPHER_CTX_new"),
        .destroy = dlsym(lib, "EVP_CIPHER_CTX_free"),
        .init = dlsym(lib, "EVP_CipherInit_ex2"),
        .update = dlsym(lib, "EVP_CipherUpdate"),
        .final = dlsym(lib, "EVP_CipherFinal_ex"),
        .cleanse = dlsym(lib, "OPENSSL_cleanse"),
        .clear_error = dlsym(lib, "ERR_clear_error"),
    };
    if (!api.fetch || !api.release || !api.create || !api.destroy || !api.init ||
        !api.update || !api.final || !api.cleanse || !api.clear_error) {
        dlclose(lib);
        return;
    }
    evp = api;
}

static EVP_CIPHER *cbc_cipher(size_t length) {
    if (pthread_once(&once, load_evp) != 0 || !evp.fetch) return NULL;
    const char *name = length == 16 ? "AES-128-CBC" : length == 32 ? "AES-256-CBC" : NULL;
    if (!name) return NULL;
    EVP_CIPHER *cipher = evp.fetch(NULL, name, NULL);
    if (!cipher) evp.clear_error();
    return cipher;
}

int32_t br_cbc_available(int32_t length) {
    EVP_CIPHER *cipher = cbc_cipher(length);
    if (!cipher) return 0;
    evp.release(cipher);
    return 1;
}

int32_t br_cbc(int32_t encrypt, const unsigned char *key, size_t key_len,
               const unsigned char *iv, size_t iv_len, const unsigned char *data,
               size_t len, unsigned char *out, size_t cap) {
    if (!key || !iv || !out || iv_len != 16 || len > INT_MAX - 32 || cap < len + 32 ||
        (len && !data) || (encrypt != 0 && encrypt != 1)) return -1;
    EVP_CIPHER *cipher = cbc_cipher(key_len);
    if (!cipher) return -1;
    EVP_CIPHER_CTX *ctx = evp.create();
    int written = 0, tail = 0, result = -1;
    if (ctx && evp.init(ctx, cipher, key, iv, encrypt, NULL) == 1 &&
        (!len || evp.update(ctx, out, &written, data, (int)len) == 1) &&
        written >= 0 && (size_t)written <= cap - 16 &&
        evp.final(ctx, out + written, &tail) == 1 && tail >= 0 && tail <= 16) {
        result = written + tail;
    } else {
        evp.cleanse(out, cap);
        evp.clear_error();
    }
    evp.destroy(ctx);
    evp.release(cipher);
    return result;
}
