/* The algorithms live in src/{inflector,text_filters}.blood. This bridge
 * owns the Ruby type/encoding checks and the disjoint byte buffers. */
#include <ruby.h>
#include <ruby/encoding.h>
#include <limits.h>
#include "bru.h"

enum operation { UNDERSCORE, CAMELIZE, SQUISH, STRIP_HEREDOC };

static int plain_string(VALUE word)
{
    return RB_TYPE_P(word, T_STRING) && RBASIC_CLASS(word) == rb_cString;
}

static int supported(int enc)
{
    return enc == rb_utf8_encindex() || enc == rb_usascii_encindex() ||
           enc == rb_ascii8bit_encindex();
}

static VALUE transform(VALUE word, enum operation op, int upper)
{
    if (!plain_string(word))
        return Qnil;
    int encoding = rb_enc_get_index(word);
    if (!supported(encoding))
        return Qnil;

    long length = RSTRING_LEN(word);
    if (length > LONG_MAX / 2)
        return Qnil;
    long capacity = (op == UNDERSCORE || op == CAMELIZE) ? 2 * length : length;
    uint8_t scratch[256];
    VALUE result = capacity > (long)sizeof(scratch) ? rb_str_new(NULL, capacity) : Qnil;

    /* No calls to Ruby while these pointers are borrowed. The GVL stays held. */
    const uint8_t *input = (const uint8_t *)RSTRING_PTR(word);
    uint8_t *output = NIL_P(result) ? scratch : (uint8_t *)RSTRING_PTR(result);
    int64_t count;
    switch (op) {
      case UNDERSCORE: count = bru_underscore(input, length, output, capacity); break;
      case CAMELIZE: count = bru_camelize(input, length, output, capacity, upper); break;
      case SQUISH: count = bru_squish(input, length, output, capacity); break;
      case STRIP_HEREDOC: count = bru_strip_heredoc(input, length, output, capacity); break;
      default: return Qnil;
    }
    int trapped = bru_last_trap_code();
    RB_GC_GUARD(word);
    if (trapped || count < 0 || count > capacity)
        return Qnil;
    if (NIL_P(result))
        result = rb_str_new((const char *)scratch, (long)count);
    else
        rb_str_set_len(result, (long)count);
    rb_enc_associate_index(result, encoding);
    if (op == STRIP_HEREDOC && OBJ_FROZEN(word))
        rb_obj_freeze(result);
    return result;
}

static VALUE underscore(VALUE self, VALUE word)
{
    return transform(word, UNDERSCORE, 0);
}

static VALUE camelize(VALUE self, VALUE word, VALUE upper)
{
    return transform(word, CAMELIZE, RTEST(upper));
}

static VALUE blank(VALUE self, VALUE word)
{
    /* Checking the coderange lets Blood stop at the first non-space without
     * masking an invalid byte later in the string. */
    if (!plain_string(word) || !supported(rb_enc_get_index(word)) ||
        !rb_enc_str_asciionly_p(word))
        return Qnil;
    int64_t answer = bru_blank((const uint8_t *)RSTRING_PTR(word), RSTRING_LEN(word));
    RB_GC_GUARD(word);
    if (bru_last_trap_code() || answer < 0)
        return Qnil;
    return answer ? Qtrue : Qfalse;
}

static VALUE squish(VALUE self, VALUE word)
{
    /* Rails calls dup.squish! and preserves any instance variables. */
    if (plain_string(word) && rb_ivar_count(word) != 0)
        return Qnil;
    return transform(word, SQUISH, 0);
}

static VALUE strip_heredoc(VALUE self, VALUE word)
{
    return transform(word, STRIP_HEREDOC, 0);
}

static VALUE xml_name(VALUE self, VALUE word)
{
    if (!plain_string(word) || !supported(rb_enc_get_index(word)))
        return Qnil;
    int64_t answer = bru_xml_name((const uint8_t *)RSTRING_PTR(word), RSTRING_LEN(word));
    return !bru_last_trap_code() && answer == 1 ? word : Qnil;
}

/* These instance methods are only installed on explicit opt-in. A miss
 * delegates to the next definition with the exact original arguments. */
static VALUE string_blank(VALUE self)
{
    VALUE answer = blank(Qnil, self);
    return NIL_P(answer) ? rb_call_super(0, NULL) : answer;
}

static VALUE string_squish(VALUE self)
{
    VALUE answer = squish(Qnil, self);
    return NIL_P(answer) ? rb_call_super(0, NULL) : answer;
}

static VALUE string_strip_heredoc(VALUE self)
{
    VALUE answer = strip_heredoc(Qnil, self);
    return NIL_P(answer) ? rb_call_super(0, NULL) : answer;
}

static VALUE xml_name_escape(VALUE self, VALUE name)
{
    VALUE answer = xml_name(Qnil, SYMBOL_P(name) ? rb_sym_to_s(name) : name);
    return NIL_P(answer) ? rb_call_super(1, &name) : answer;
}

RUBY_FUNC_EXPORTED void Init_inflector_native(void)
{
    VALUE base = rb_define_module("BloodRuby");
    VALUE mod = rb_define_module_under(base, "Inflector");
    rb_define_singleton_method(mod, "underscore", underscore, 1);
    rb_define_singleton_method(mod, "camelize", camelize, 2);
    rb_define_singleton_method(mod, "blank?", blank, 1);
    rb_define_singleton_method(mod, "squish", squish, 1);
    rb_define_singleton_method(mod, "strip_heredoc", strip_heredoc, 1);
    rb_define_singleton_method(mod, "xml_name", xml_name, 1);

    VALUE strings = rb_define_module_under(mod, "StringMethods");
    rb_define_method(strings, "blank?", string_blank, 0);
    rb_define_method(strings, "squish", string_squish, 0);
    rb_define_method(strings, "strip_heredoc", string_strip_heredoc, 0);
    VALUE names = rb_define_module_under(mod, "XMLMethods");
    rb_define_method(names, "xml_name_escape", xml_name_escape, 1);
}
