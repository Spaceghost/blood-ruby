/* All text transformations live in src/inflector.blood. This adapter owns
 * only Ruby type checks, encoding tags and the two disjoint byte buffers. */
#include <ruby.h>
#include <ruby/encoding.h>
#include <limits.h>
#include "bru.h"

static VALUE transform(VALUE word, int camel, int upper)
{
    if (!RB_TYPE_P(word, T_STRING) || RBASIC_CLASS(word) != rb_cString)
        return Qnil;

    int encoding = rb_enc_get_index(word);
    if (encoding != rb_utf8_encindex() && encoding != rb_usascii_encindex() &&
        encoding != rb_ascii8bit_encindex())
        return Qnil;

    long length = RSTRING_LEN(word);
    if (length > LONG_MAX / 2)
        return Qnil;
    long capacity = 2 * length;
    uint8_t scratch[256];
    VALUE result = capacity > (long)sizeof(scratch) ? rb_str_new(NULL, capacity) : Qnil;

    /* No calls to Ruby while these pointers are borrowed. The GVL stays held. */
    const uint8_t *input = (const uint8_t *)RSTRING_PTR(word);
    uint8_t *output = NIL_P(result) ? scratch : (uint8_t *)RSTRING_PTR(result);
    int64_t count = camel ? bru_camelize(input, length, output, capacity, upper)
                          : bru_underscore(input, length, output, capacity);
    int trapped = bru_last_trap_code();
    RB_GC_GUARD(word);
    if (trapped || count < 0 || count > capacity)
        return Qnil;
    if (NIL_P(result))
        result = rb_str_new((const char *)scratch, (long)count);
    else
        rb_str_set_len(result, (long)count);
    rb_enc_associate_index(result, encoding);
    return result;
}

static VALUE underscore(VALUE self, VALUE word)
{
    (void)self;
    return transform(word, 0, 0);
}

static VALUE camelize(VALUE self, VALUE word, VALUE upper)
{
    (void)self;
    return transform(word, 1, RTEST(upper));
}

RUBY_FUNC_EXPORTED void Init_inflector_native(void)
{
    VALUE base = rb_define_module("BloodRuby");
    VALUE mod = rb_define_module_under(base, "Inflector");
    rb_define_singleton_method(mod, "underscore", underscore, 1);
    rb_define_singleton_method(mod, "camelize", camelize, 2);
}
