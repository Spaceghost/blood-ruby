/* The algorithms live in src/{inflector,text_filters}.blood. This bridge
 * owns the Ruby type/encoding checks and the disjoint byte buffers. */
#include <ruby.h>
#include <ruby/encoding.h>
#include <limits.h>
#include "bru.h"

enum operation {
    UNDERSCORE, CAMELIZE, SQUISH, STRIP_HEREDOC,
    PARAMETERIZE, HUMANIZE, TITLEIZE, TRUNCATE_WORDS, TRUNCATE_BYTES, JSON_ESCAPE
};

static int plain_string(VALUE word)
{
    return RB_TYPE_P(word, T_STRING) && RBASIC_CLASS(word) == rb_cString;
}

static int supported(int enc)
{
    return enc == rb_utf8_encindex() || enc == rb_usascii_encindex() ||
           enc == rb_ascii8bit_encindex();
}

/* Validate the entire buffer before any early exit by a text kernel. */
static int valid_text(VALUE word, int encoding)
{
    int cr = rb_enc_str_coderange(word);
    return cr == ENC_CODERANGE_7BIT ||
           (encoding == rb_utf8_encindex() && cr == ENC_CODERANGE_VALID);
}

static VALUE transform(VALUE word, enum operation op, int64_t option, int extra)
{
    if (!plain_string(word))
        return Qnil;
    int encoding = rb_enc_get_index(word);
    if (!supported(encoding) || (op == PARAMETERIZE && encoding == rb_ascii8bit_encindex()))
        return Qnil;
    if (op == TRUNCATE_BYTES && (encoding != rb_utf8_encindex() || option < 0))
        return Qnil;
    if ((op == TRUNCATE_BYTES || op == TRUNCATE_WORDS || op == JSON_ESCAPE || op == SQUISH) &&
        !valid_text(word, encoding))
        return Qnil;
    /* Rails duplicates these inputs with their instance variables. */
    if ((op == UNDERSCORE || op == HUMANIZE || op == PARAMETERIZE || op == TRUNCATE_WORDS ||
         op == TRUNCATE_BYTES || op == JSON_ESCAPE) && rb_ivar_count(word))
        return Qnil;

    long length = RSTRING_LEN(word);
    if (length > LONG_MAX / 6)
        return Qnil;
    long capacity = length;
    if (op == UNDERSCORE || op == CAMELIZE || op == TITLEIZE)
        capacity *= 2;
    else if (op == TRUNCATE_WORDS)
        capacity += 3;
    else if (op == TRUNCATE_BYTES && option < length)
        capacity = (long)option;
    else if (op == JSON_ESCAPE)
        capacity += 32;
    uint8_t scratch[256];
    if (op == JSON_ESCAPE && capacity < (long)sizeof(scratch))
        capacity = sizeof(scratch);
    VALUE result = capacity > (long)sizeof(scratch) ? rb_str_new(NULL, capacity) : Qnil;

    if (RSTRING_LEN(word) != length)
        return Qnil;
    /* No calls to Ruby while these pointers are borrowed. The GVL stays held. */
    const uint8_t *input = (const uint8_t *)RSTRING_PTR(word);
    uint8_t *output = NIL_P(result) ? scratch : (uint8_t *)RSTRING_PTR(result);
    int64_t count;
    switch (op) {
      case UNDERSCORE: count = bru_underscore(input, length, output, capacity); break;
      case CAMELIZE: count = bru_camelize(input, length, output, capacity, option); break;
      case PARAMETERIZE: count = bru_parameterize(input, length, output, capacity, option, extra); break;
      case HUMANIZE: count = bru_humanize(input, length, output, capacity, option, extra); break;
      case TITLEIZE: count = bru_titleize(input, length, output, capacity, option); break;
      case TRUNCATE_WORDS: count = bru_truncate_words(input, length, output, capacity, option); break;
      case TRUNCATE_BYTES: count = bru_truncate_bytes(input, length, output, capacity, option); break;
      case JSON_ESCAPE: count = bru_json_escape(input, length, output, capacity); break;
      case SQUISH: count = bru_squish(input, length, output, capacity); break;
      case STRIP_HEREDOC: count = bru_strip_heredoc(input, length, output, capacity); break;
      default: return Qnil;
    }
    int trapped = bru_last_trap_code();
    /* Dense JSON can expand by up to 6x. Retry at the exact required
     * size rather than reserving that much space for every string. */
    if (op == JSON_ESCAPE && !trapped && count > capacity && count <= 6 * length) {
        capacity = (long)count;
        result = rb_str_new(NULL, capacity);
        if (RSTRING_LEN(word) != length)
            return Qnil;
        count = bru_json_escape((const uint8_t *)RSTRING_PTR(word), length,
                                (uint8_t *)RSTRING_PTR(result), capacity);
        trapped = bru_last_trap_code();
    }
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
    return transform(word, UNDERSCORE, 0, 0);
}

static VALUE camelize(VALUE self, VALUE word, VALUE upper)
{
    return transform(word, CAMELIZE, RTEST(upper), 0);
}

static VALUE parameterize(VALUE self, VALUE word, VALUE separator, VALUE preserve_case)
{
    if (!plain_string(separator) || !supported(rb_enc_get_index(separator)))
        return Qnil;
    long length = RSTRING_LEN(separator);
    int sep = length ? (unsigned char)RSTRING_PTR(separator)[0] : 0;
    if (length > 1 || (length && sep != '-' && sep != '_'))
        return Qnil;
    return transform(word, PARAMETERIZE, sep, RTEST(preserve_case));
}

static VALUE humanize(VALUE self, VALUE word, VALUE capitalize, VALUE keep_id)
{
    return transform(word, HUMANIZE, RTEST(capitalize), RTEST(keep_id));
}

static VALUE titleize(VALUE self, VALUE word, VALUE keep_id)
{
    return transform(word, TITLEIZE, RTEST(keep_id), 0);
}

static VALUE truncate_words(VALUE self, VALUE word, VALUE words)
{
    if (!FIXNUM_P(words))
        return Qnil;
    return transform(word, TRUNCATE_WORDS, FIX2LONG(words), 0);
}

static VALUE truncate_bytes(VALUE self, VALUE word, VALUE bytes)
{
    if (!FIXNUM_P(bytes))
        return Qnil;
    return transform(word, TRUNCATE_BYTES, FIX2LONG(bytes), 0);
}

static VALUE json_escape(VALUE self, VALUE word)
{
    return transform(word, JSON_ESCAPE, 0, 0);
}

static VALUE blank(VALUE self, VALUE word)
{
    /* Checking the coderange lets Blood stop at the first non-space without
     * masking an invalid byte later in the string. */
    if (!plain_string(word) || !supported(rb_enc_get_index(word)) ||
        !valid_text(word, rb_enc_get_index(word)))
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
    return transform(word, SQUISH, 0, 0);
}

static VALUE strip_heredoc(VALUE self, VALUE word)
{
    return transform(word, STRIP_HEREDOC, 0, 0);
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

static VALUE string_squish_bang(VALUE self)
{
    if (OBJ_FROZEN(self))
        return rb_call_super(0, NULL);
    VALUE answer = transform(self, SQUISH, 0, 0);
    if (NIL_P(answer))
        return rb_call_super(0, NULL);
    return rb_str_replace(self, answer);
}

static VALUE string_truncate_words(int argc, VALUE *argv, VALUE self)
{
    if (argc == 1 && !rb_keyword_given_p()) {
        VALUE answer = truncate_words(Qnil, self, argv[0]);
        if (!NIL_P(answer))
            return answer;
    }
    return rb_call_super_kw(argc, argv, RB_PASS_CALLED_KEYWORDS);
}

static VALUE string_truncate_bytes(int argc, VALUE *argv, VALUE self)
{
    if (argc == 1 && !rb_keyword_given_p()) {
        VALUE answer = truncate_bytes(Qnil, self, argv[0]);
        if (!NIL_P(answer))
            return answer;
    }
    return rb_call_super_kw(argc, argv, RB_PASS_CALLED_KEYWORDS);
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
    rb_define_singleton_method(mod, "parameterize", parameterize, 3);
    rb_define_singleton_method(mod, "humanize", humanize, 3);
    rb_define_singleton_method(mod, "titleize", titleize, 2);
    rb_define_singleton_method(mod, "truncate_words", truncate_words, 2);
    rb_define_singleton_method(mod, "truncate_bytes", truncate_bytes, 2);
    rb_define_singleton_method(mod, "json_escape", json_escape, 1);
    rb_define_singleton_method(mod, "blank?", blank, 1);
    rb_define_singleton_method(mod, "squish", squish, 1);
    rb_define_singleton_method(mod, "strip_heredoc", strip_heredoc, 1);
    rb_define_singleton_method(mod, "xml_name", xml_name, 1);

    VALUE strings = rb_define_module_under(mod, "StringMethods");
    rb_define_method(strings, "blank?", string_blank, 0);
    rb_define_method(strings, "squish", string_squish, 0);
    rb_define_method(strings, "squish!", string_squish_bang, 0);
    rb_define_method(strings, "truncate_words", string_truncate_words, -1);
    rb_define_method(strings, "truncate_bytes", string_truncate_bytes, -1);
    rb_define_method(strings, "strip_heredoc", string_strip_heredoc, 0);
    VALUE names = rb_define_module_under(mod, "XMLMethods");
    rb_define_method(names, "xml_name_escape", xml_name_escape, 1);
}
