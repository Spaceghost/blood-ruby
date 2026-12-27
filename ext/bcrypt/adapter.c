// Link only with bcrypt 3.1.22's own Openwall library. The Ruby gem keeps
// its entropy source, cost policy and verification code.
#include <stdint.h>
#include <stdlib.h>
#include <string.h>
#include "ow-crypt.h"

typedef void (*Receive)(void *, int32_t, const void *, size_t);

static void clear_bytes(void *ptr, size_t n) {
    volatile unsigned char *p = ptr;
    while (n--) *p++ = 0;
}

__attribute__((visibility("default")))
void br_bcrypt_v1(const void *input, size_t size, void *context, Receive send) {
    const uint8_t *p = input;
    if (size == 0) {
        static const char version[] = "bcrypt/3.1.22";
        send(context, 0, version, sizeof(version) - 1);
        return;
    }
    if (size == 18 && p[0] == 1 && p[1] >= 4 && p[1] <= 31) {
        char salt[64] = {0};
        char *result = crypt_gensalt_rn("$2a$", p[1], (const char *)p + 2, 16,
                                       salt, sizeof salt);
        if (!result || strlen(result) != 29) send(context, 2, NULL, 0);
        else send(context, 0, result, 29);
        return;
    }
    if (size < 31 || size > 134 || p[0] != 2 || p[1] > 72 ||
        size < 2u + p[1] || memchr(p + 2, 0, size - 2)) {
        send(context, 1, NULL, 0);
        return;
    }
    size_t length = size - 2 - p[1];
    const uint8_t *setting = p + 2 + p[1];
    if ((length != 29 && length != 60) || memcmp(setting, "$2", 2)) {
        send(context, 1, NULL, 0);
        return;
    }
    char key[73] = {0}, salt[61] = {0};
    memcpy(key, p + 2, p[1]);
    memcpy(salt, setting, length);
    void *state = NULL;
    int capacity = 0;
    char *result = crypt_ra(key, salt, &state, &capacity);
    clear_bytes(key, sizeof key);
    if (!result || strlen(result) != 60) send(context, 2, NULL, 0);
    else send(context, 0, result, 60);
    if (state && capacity > 0) clear_bytes(state, (size_t)capacity);
    free(state);
}
