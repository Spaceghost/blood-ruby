// The Prism 2.3.0 serialization functions take an unbounded options pointer.
// Validate the complete wire record before passing it to the parser, even
// when someone invokes the low-level Ruby primitive directly.
#include <prism.h>
#include <stdint.h>
#include <string.h>

#if PRISM_VERSION_MAJOR != 2 || PRISM_VERSION_MINOR != 3 || PRISM_VERSION_PATCH != 0
#error "Blood Ruby requires the Prism 2.3.0 wire format"
#endif

typedef void (*Receive)(void *, int32_t, const void *, size_t);
typedef void (*Serialize)(pm_buffer_t *, const uint8_t *, size_t, const char *);

static uint32_t word(const uint8_t *p) {
    uint32_t n;
    memcpy(&n, p, sizeof n);
    return n;
}

static size_t option_size(const uint8_t *p, size_t n) {
    if (n < 24) return 0;
    size_t path = word(p);
    if (path > n - 24) return 0;
    size_t enc = word(p + path + 8);
    if (enc > n - 24 - path) return 0;
    const uint8_t *flags = p + path + enc + 12;
    if (flags[0] > 1 && flags[0] != 255) return 0;
    if (flags[1] > 63 || flags[2] > 4) return 0;
    for (size_t i = 3; i < 8; i++) if (flags[i] > 1) return 0;
    size_t off = path + enc + 24;
    uint32_t count = word(flags + 8);
    if (count > 1024) return 0;
    for (uint32_t i = 0; i < count; i++) {
        if (n - off < 5 || p[off + 4] > 15) return 0;
        uint32_t locals = word(p + off);
        off += 5;
        for (uint32_t j = 0; j < locals; j++) {
            if (n - off < 4) return 0;
            size_t length = word(p + off);
            off += 4;
            if (length > n - off) return 0;
            off += length;
        }
    }
    return off;
}

__attribute__((visibility("default")))
void br_prism_v1(const void *input, size_t size, void *context, Receive send) {
    if (size == 0) {
        const char *version = pm_version();
        send(context, 0, version, strlen(version));
        return;
    }
    const uint8_t *p = input;
    static const Serialize ops[] = {
        pm_serialize_parse, pm_serialize_lex, pm_serialize_parse_lex, pm_serialize_parse_comments
    };
    size_t n = option_size(p + 1, size - 1);
    if (!n || *p > 11 || size > (128u << 20)) {
        send(context, 1, NULL, 0);
        return;
    }
    const char *options = (const char *)p + 1;
    const uint8_t *source = p + 1 + n;
    size_t length = size - 1 - n;
    if (*p >= 8) {
        // The encoding and syntax version come from the same checked fields
        // as a parse. Prism's string query functions use textual versions.
        const uint8_t *encoding = p + 1 + 12 + word(p + 1);
        size_t len = word(encoding - 4);
        const char *versions[] = {"latest", "3.3", "3.4", "4.0", "4.1"};
        const char *version = versions[encoding[len + 2]];
        typedef pm_string_query_t (*Query)(const uint8_t *, size_t, const char *, size_t, const char *, size_t);
        static const Query queries[] = { pm_string_query_local, pm_string_query_constant,
            pm_string_query_method_name, pm_string_query_keyword };
        pm_string_query_t result = queries[*p - 8](source, length, (const char *)encoding,
                                                  len, version, strlen(version));
        uint8_t found = result == PM_STRING_QUERY_TRUE;
        send(context, result < 0 ? 1 : 0, &found, 1);
        return;
    }
    if (*p == 4) {
        uint8_t success = pm_serialize_parse_success_p(source, length, options);
        send(context, 0, &success, 1);
        return;
    }
    pm_buffer_t *b = pm_buffer_new();
    if (!b) {
        send(context, 2, NULL, 0);
        return;
    }
    int32_t status = 0;
    if (*p >= 5) {
        int8_t error = pm_serialize_parse_errors_format(b, source, length, options,
                                                      (pm_errors_format_type_t)(*p - 4));
        if (error >= 0) status = 10 + error;
    } else {
        ops[*p](b, source, length, options);
    }
    send(context, status, pm_buffer_value(b), pm_buffer_length(b));
    pm_buffer_free(b);
}
