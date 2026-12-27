/* The algorithms live in src/{inflector,text_filters,transliteration,interpolation}.blood. This bridge
 * owns the Ruby type/encoding checks and the disjoint byte buffers. */
#include <ruby.h>
#include <ruby/encoding.h>
#include <limits.h>
#include <string.h>
#include "bru.h"

enum operation {
    TIDY_BYTES, INDENT, REMOVE, TRUNCATE_TEXT, DASHERIZE, HTML_ESCAPE_ONCE,
    INFLECT_NUMBER, UNDERSCORE, CAMELIZE, SQUISH, STRIP_HEREDOC,
    PARAMETERIZE, HUMANIZE, TITLEIZE, TRUNCATE_WORDS, TRUNCATE_BYTES, JSON_ESCAPE, XML_ESCAPE, NFC_LATIN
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

static VALUE transform_bytes(VALUE word, enum operation op, int64_t option, int extra, VALUE pattern)
{
    if (!plain_string(word))
        return Qnil;
    int encoding = rb_enc_get_index(word);
    if (!supported(encoding) || (op == PARAMETERIZE && encoding == rb_ascii8bit_encindex()))
        return Qnil;
    if ((op == NFC_LATIN || op == TIDY_BYTES || op == INDENT || op == TRUNCATE_BYTES || op == TRUNCATE_TEXT || op == REMOVE || op == HTML_ESCAPE_ONCE) &&
        encoding != rb_utf8_encindex())
        return Qnil;
    if (op == REMOVE && (!plain_string(pattern) || rb_enc_get_index(pattern) != rb_utf8_encindex() ||
        !valid_text(pattern, encoding) || RSTRING_LEN(pattern) == 0 || RSTRING_LEN(pattern) > 32))
        return Qnil;
    if ((op == TRUNCATE_BYTES || op == TRUNCATE_TEXT) && option < 0)
        return Qnil;
    int expanding = op == TIDY_BYTES || op == INDENT || op == JSON_ESCAPE || op == HTML_ESCAPE_ONCE;
    if ((op == TRUNCATE_BYTES || op == TRUNCATE_WORDS || op == TRUNCATE_TEXT || op == REMOVE ||
         op == DASHERIZE || op == XML_ESCAPE || (expanding && op != TIDY_BYTES) || op == SQUISH || op == STRIP_HEREDOC) &&
        !valid_text(word, encoding))
        return Qnil;
    /* Rails duplicates these inputs with their instance variables. */
    if ((op == INDENT || op == REMOVE || op == TRUNCATE_TEXT || op == INFLECT_NUMBER || op == UNDERSCORE || op == HUMANIZE || op == PARAMETERIZE || op == TRUNCATE_WORDS ||
         op == TRUNCATE_BYTES || op == JSON_ESCAPE) && rb_ivar_count(word))
        return Qnil;

    long length = RSTRING_LEN(word);
    if (length > LONG_MAX / 6)
        return Qnil;
    long capacity = length;
    if (op == UNDERSCORE || op == CAMELIZE || op == TITLEIZE)
        capacity *= 2;
    else if (op == TRUNCATE_WORDS || op == INFLECT_NUMBER)
        capacity += 3;
    else if (op == TRUNCATE_BYTES && option < length)
        capacity = (long)option;
    else if (op == TRUNCATE_TEXT && option < length / 4)
        capacity = (long)option * 4;
    else if (expanding)
        capacity += 32;
    uint8_t scratch[256];
    if (op == INDENT || (expanding && capacity < (long)sizeof(scratch)))
        capacity = sizeof(scratch);
    VALUE result = capacity > (long)sizeof(scratch) ? rb_str_new(NULL, capacity) : Qnil;

    if (RSTRING_LEN(word) != length)
        return Qnil;
    /* No calls to Ruby while these pointers are borrowed. The GVL stays held. */
    const uint8_t *input = (const uint8_t *)RSTRING_PTR(word);
    uint8_t *output = NIL_P(result) ? scratch : (uint8_t *)RSTRING_PTR(result);
    int64_t count;
    switch (op) {
      case TIDY_BYTES: count = bru_tidy_bytes(input, length, output, capacity, option); break;
      case INDENT: count = bru_indent(input, length, output, capacity, option, extra); break;
      case DASHERIZE: count = bru_dasherize(input, length, output, capacity); break;
      case HTML_ESCAPE_ONCE: count = bru_html_escape_once(input, length, output, capacity); break;
      case REMOVE: count = bru_remove(input, length, output, capacity,
                                      (const uint8_t *)RSTRING_PTR(pattern), RSTRING_LEN(pattern)); break;
      case TRUNCATE_TEXT: count = bru_truncate(input, length, output, capacity, option); break;
      case INFLECT_NUMBER: count = bru_inflect_number(input, length, output, capacity, option, extra); break;
      case UNDERSCORE: count = bru_underscore(input, length, output, capacity); break;
      case CAMELIZE: count = bru_camelize(input, length, output, capacity, option); break;
      case NFC_LATIN: count = bru_nfc(input, length, output, capacity); break;
      case PARAMETERIZE: count = bru_parameterize(input, length, output, capacity, option, extra); break;
      case HUMANIZE: count = bru_humanize(input, length, output, capacity, option, extra); break;
      case TITLEIZE: count = bru_titleize(input, length, output, capacity, option); break;
      case TRUNCATE_WORDS: count = bru_truncate_words(input, length, output, capacity, option); break;
      case TRUNCATE_BYTES: count = bru_truncate_bytes(input, length, output, capacity, option); break;
      case XML_ESCAPE: count = bru_xml_escape(input, length, output, capacity); break;
      case JSON_ESCAPE: count = bru_json_escape(input, length, output, capacity); break;
      case SQUISH: count = bru_squish(input, length, output, capacity); break;
      case STRIP_HEREDOC: count = bru_strip_heredoc(input, length, output, capacity); break;
      default: return Qnil;
    }
    int trapped = bru_last_trap_code();
    /* Retry with the exact size for dense escapes and indented lines.
     * The indentation kernel caps its expanded byte count at INT32_MAX. */
    if (expanding && !trapped && count > capacity &&
        (op == INDENT ? count <= INT32_MAX : count <= 6 * length)) {
        capacity = (long)count;
        result = rb_str_new(NULL, capacity);
        if (RSTRING_LEN(word) != length)
            return Qnil;
        input = (const uint8_t *)RSTRING_PTR(word);
        output = (uint8_t *)RSTRING_PTR(result);
        if (op == INDENT)
            count = bru_indent(input, length, output, capacity, option, extra);
        else if (op == TIDY_BYTES)
            count = bru_tidy_bytes(input, length, output, capacity, option);
        else if (op == JSON_ESCAPE)
            count = bru_json_escape(input, length, output, capacity);
        else
            count = bru_html_escape_once(input, length, output, capacity);
        trapped = bru_last_trap_code();
    }
    RB_GC_GUARD(word);
    RB_GC_GUARD(pattern);
    if (trapped || count < 0 || count > capacity)
        return Qnil;
    if (op == XML_ESCAPE && count == 0)
        return word;
    if (NIL_P(result))
        result = rb_str_new((const char *)scratch, (long)count);
    else
        rb_str_set_len(result, (long)count);
    rb_enc_associate_index(result, encoding);
    if (op == STRIP_HEREDOC && OBJ_FROZEN(word))
        rb_obj_freeze(result);
    return result;
}

static VALUE transform(VALUE word, enum operation op, int64_t option, int extra)
{
    return transform_bytes(word, op, option, extra, Qnil);
}

static VALUE indent(VALUE self, VALUE word, VALUE amount, VALUE prefix, VALUE empty_lines)
{
    if (!FIXNUM_P(amount) || FIX2LONG(amount) < 1 || FIX2LONG(amount) > 1024)
        return Qnil;
    int marker = 0;
    if (!NIL_P(prefix)) {
        if (!plain_string(prefix) || !supported(rb_enc_get_index(prefix)) || RSTRING_LEN(prefix) != 1)
            return Qnil;
        marker = (unsigned char)RSTRING_PTR(prefix)[0];
        if (marker == 0 || marker >= 128)
            return Qnil;
    }
    return transform(word, INDENT, FIX2LONG(amount), marker | (RTEST(empty_lines) ? 128 : 0));
}

static VALUE remove_pattern(VALUE self, VALUE word, VALUE pattern)
{
    return transform_bytes(word, REMOVE, 0, 0, pattern);
}

static VALUE truncate_text(VALUE self, VALUE word, VALUE limit)
{
    if (!FIXNUM_P(limit))
        return Qnil;
    return transform(word, TRUNCATE_TEXT, FIX2LONG(limit), 0);
}

static VALUE dasherize(VALUE self, VALUE word)
{
    return transform(word, DASHERIZE, 0, 0);
}

static VALUE html_escape_once(VALUE self, VALUE word)
{
    return transform(word, HTML_ESCAPE_ONCE, 0, 0);
}

static VALUE inflect_number(VALUE self, VALUE word, VALUE plural, VALUE defaults)
{
    return transform(word, INFLECT_NUMBER, RTEST(plural), RTEST(defaults));
}

/* Rails exposes the array and its pairs, including mutable replacements.
 * Check every live pair. A saved Regexp object is compared by identity and
 * the replacement by bytes. No Ruby callbacks while holding array pointers. */
static VALUE same_rules(VALUE self, VALUE live, VALUE snapshot)
{
    if (!RB_TYPE_P(live, T_ARRAY) || RBASIC_CLASS(live) != rb_cArray ||
        !RB_TYPE_P(snapshot, T_ARRAY) || RARRAY_LEN(live) != RARRAY_LEN(snapshot))
        return Qfalse;
    for (long i = 0; i < RARRAY_LEN(live); i++) {
        VALUE pair = RARRAY_AREF(live, i), ref = RARRAY_AREF(snapshot, i);
        if (!RB_TYPE_P(pair, T_ARRAY) || RBASIC_CLASS(pair) != rb_cArray || RARRAY_LEN(pair) != 2 ||
            !RB_TYPE_P(ref, T_ARRAY) || RARRAY_LEN(ref) != 2 ||
            RARRAY_AREF(pair, 0) != RARRAY_AREF(ref, 0))
            return Qfalse;
        VALUE a = RARRAY_AREF(pair, 1), b = RARRAY_AREF(ref, 1);
        if (a == b) continue;
        if (!plain_string(a) || !plain_string(b) || rb_enc_get_index(a) != rb_enc_get_index(b) ||
            RSTRING_LEN(a) != RSTRING_LEN(b) || memcmp(RSTRING_PTR(a), RSTRING_PTR(b), RSTRING_LEN(b)))
            return Qfalse;
    }
    return Qtrue;
}

static VALUE underscore(VALUE self, VALUE word)
{
    return transform(word, UNDERSCORE, 0, 0);
}

static VALUE camelize(VALUE self, VALUE word, VALUE upper)
{
    return transform(word, CAMELIZE, RTEST(upper), 0);
}

/* The builder passes Rails' current TAG_TYPES map. Do not cache a list of
 * boolean attributes or convert an object with user-defined behavior.
 * On any miss discard the scratch result and let Rails render everything. */
struct tag_fields {
    VALUE types, output;
};

static int tag_field(VALUE key, VALUE value, VALUE payload)
{
    struct tag_fields *state = (struct tag_fields *)payload;
    uint8_t bytes[1024];
    int name_is_symbol = SYMBOL_P(key);
    if (!name_is_symbol && !plain_string(key))
        goto fallback;
    VALUE type = rb_hash_lookup2(state->types, key, Qnil);
    if (NIL_P(value))
        return ST_CONTINUE;
    VALUE name = name_is_symbol ? rb_sym2str(key) : key;
    if (type == ID2SYM(rb_intern("boolean"))) {
        if (value == Qfalse)
            return ST_CONTINUE;
        value = name;
    }
    else if (SYMBOL_P(value))
        value = rb_sym2str(value);
    else if (FIXNUM_P(value) && rb_method_basic_definition_p(rb_cInteger, rb_intern("to_s")))
        value = rb_fix2str(value, 10);
    else if ((value == Qtrue || value == Qfalse) &&
             rb_method_basic_definition_p(CLASS_OF(value), rb_intern("to_s")))
        value = rb_obj_as_string(value);
    else if (!plain_string(value))
        goto fallback;

    int enc = rb_enc_get_index(name), valenc = rb_enc_get_index(value);
    if ((enc != rb_utf8_encindex() && enc != rb_usascii_encindex()) ||
        (valenc != rb_utf8_encindex() && valenc != rb_usascii_encindex()))
        goto fallback;

    int64_t n = bru_literal_attribute((const uint8_t *)RSTRING_PTR(name), RSTRING_LEN(name),
                                      (const uint8_t *)RSTRING_PTR(value), RSTRING_LEN(value),
                                      bytes, sizeof(bytes));
    RB_GC_GUARD(value);
    RB_GC_GUARD(name);
    if (bru_last_trap_code() || n < 0 || n > (int64_t)sizeof(bytes))
        goto fallback;
    rb_str_cat(state->output, (const char *)bytes, (long)n);
    return ST_CONTINUE;

fallback:
    state->output = Qnil;
    return ST_STOP;
}

static VALUE tag_attributes(VALUE self, VALUE builder, VALUE klass, VALUE options, VALUE types)
{
    if (!RB_TYPE_P(builder, T_OBJECT) || RBASIC_CLASS(builder) != klass ||
        !RB_TYPE_P(options, T_HASH) || RBASIC_CLASS(options) != rb_cHash ||
        !RB_TYPE_P(types, T_HASH) || RBASIC_CLASS(types) != rb_cHash || !RB_OBJ_FROZEN(types) ||
        !rb_method_basic_definition_p(rb_cHash, rb_intern("each_pair")) ||
        !rb_method_basic_definition_p(rb_cHash, rb_intern("[]")) ||
        !rb_method_basic_definition_p(rb_cString, rb_intern("to_s")) ||
        !rb_method_basic_definition_p(rb_cSymbol, rb_intern("to_s")))
        return Qnil;
    if (RHASH_EMPTY_P(options))
        return Qfalse;

    struct tag_fields state = { types, rb_utf8_str_new(NULL, 0) };
    rb_hash_foreach(options, tag_field, (VALUE)&state);
    if (NIL_P(state.output))
        return Qnil;
    return RSTRING_LEN(state.output) ? state.output : Qfalse;
}

/* Blood identifies ordinary I18n fields without allocating any Ruby
 * objects. Only use values whose conversion can't invoke a user callback.
 * A miss or format directive leaves the full template to I18n. */
static VALUE interpolate(VALUE self, VALUE word, VALUE values)
{
    if (!plain_string(word) || rb_enc_get_index(word) != rb_utf8_encindex() ||
        rb_enc_str_coderange(word) == ENC_CODERANGE_BROKEN ||
        !RB_TYPE_P(values, T_HASH) || RBASIC_CLASS(values) != rb_cHash ||
        !rb_method_basic_definition_p(rb_cHash, rb_intern("[]")) ||
        !rb_method_basic_definition_p(rb_cHash, rb_intern("key?")) ||
        !rb_method_basic_definition_p(rb_cString, rb_intern("gsub")) ||
        !rb_method_basic_definition_p(rb_cString, rb_intern("to_s")))
        return Qnil;

    uint32_t spans[128];
    long n = RSTRING_LEN(word);
    int64_t count = bru_interpolation_spans((const uint8_t *)RSTRING_PTR(word), n, spans, 128);
    if (bru_last_trap_code() || count < 0 || count > 64)
        return Qnil;
    if (count == 0)
        return word;

    long offset = 0;
    VALUE result = rb_utf8_str_new(NULL, 0);
    for (int64_t i = 0; i < count; i++) {
        long a = spans[2*i], b = spans[2*i + 1];
        if (RSTRING_LEN(word) != n || a < offset || b > n || b - a < 2)
            return Qnil;
        rb_str_cat(result, RSTRING_PTR(word) + offset, a - offset);
        offset = b;
        if (b - a == 2) {
            rb_str_cat(result, "%", 1);
            continue;
        }
        if (b - a < 4 || RSTRING_LEN(word) != n)
            return Qnil;
        VALUE key = rb_check_symbol_cstr(RSTRING_PTR(word) + a + 2, b - a - 3, rb_usascii_encoding());
        if (NIL_P(key))
            return Qnil;
        VALUE value = rb_hash_lookup2(values, key, Qundef);
        if (value == Qundef)
            return Qnil;
        if (plain_string(value)) {
            if (rb_enc_get_index(value) != rb_utf8_encindex() ||
                rb_enc_str_coderange(value) == ENC_CODERANGE_BROKEN)
                return Qnil;
        } else if (FIXNUM_P(value) || NIL_P(value) || value == Qtrue || value == Qfalse) {
            if (!rb_method_basic_definition_p(CLASS_OF(value), rb_intern("to_s")))
                return Qnil;
        } else {
            return Qnil;
        }
        if (rb_respond_to(value, rb_intern("call")))
            return Qnil;
        if (NIL_P(value))
            continue;
        if (value == Qtrue || value == Qfalse) {
            rb_str_cat_cstr(result, value == Qtrue ? "true" : "false");
            continue;
        }
        if (FIXNUM_P(value))
            value = rb_fix2str(value, 10);
        rb_str_buf_append(result, value);
        RB_GC_GUARD(value);
    }
    if (RSTRING_LEN(word) != n)
        return Qnil;
    rb_str_cat(result, RSTRING_PTR(word) + offset, n - offset);
    RB_GC_GUARD(word);
    RB_GC_GUARD(values);
    return result;
}

static VALUE nfc(VALUE self, VALUE word)
{
    return transform(word, NFC_LATIN, 0, 0);
}

/* Reuse the immutable UTF-8 spelling of a Latin key. The cache is
 * bounded to U+0080..U+02FF. Rules and translated values stay live. */
static VALUE latin_keys;

static VALUE transliteration_key(const uint8_t *src, int width)
{
    if (width != 2 || src[0] > 0xcb)
        return rb_utf8_str_new((const char *)src, width);
    long slot = (src[0] - 0xc2) * 64 + (src[1] & 63);
    VALUE key = rb_ary_entry(latin_keys, slot);
    if (NIL_P(key)) {
        key = rb_obj_freeze(rb_utf8_str_new((const char *)src, 2));
        rb_ary_store(latin_keys, slot, key);
    }
    return key;
}

/* Read each live I18n rule once. Only ordinary String entries and a
 * callback-free Hash are safe to batch. Do not borrow Ruby pointers
 * across a key allocation, a lookup or an allocation for the result. */
static VALUE approximate(VALUE self, VALUE word, VALUE rules, VALUE replacement)
{
    if (!plain_string(word) || rb_enc_get_index(word) != rb_utf8_encindex() || rb_ivar_count(word) ||
        !RB_TYPE_P(rules, T_HASH) || RBASIC_CLASS(rules) != rb_cHash ||
        !rb_method_basic_definition_p(rb_cHash, rb_intern("[]")) ||
        !rb_method_basic_definition_p(rb_cString, rb_intern("gsub")) ||
        !plain_string(replacement) || RSTRING_LEN(word) > LONG_MAX / 4)
        return Qnil;

    uint8_t keys[256], values[576], scratch[512];
    long n = RSTRING_LEN(word);
    int64_t size = bru_non_ascii((const uint8_t *)RSTRING_PTR(word), n, keys, sizeof(keys));
    if (bru_last_trap_code() || size < 0 || size > (int64_t)sizeof(keys))
        return Qnil;
    if (!size)
        return rb_str_dup(word);

    long used = 0, factor = 1;
    int checked_default = 0;
    for (long i = 0; i < size;) {
        int width = keys[i] < 224 ? 2 : keys[i] < 240 ? 3 : 4;
        if (i + width > size)
            return Qnil;
        VALUE key = transliteration_key(keys + i, width);
        VALUE value = rb_hash_lookup2(rules, key, Qundef);
        if (value == Qundef) {
            if (!checked_default) {
                if (!rb_method_basic_definition_p(rb_cHash, rb_intern("default")) ||
                    !rb_method_basic_definition_p(rb_cHash, rb_intern("default_proc")) ||
                    !NIL_P(rb_funcall(rules, rb_intern("default_proc"), 0)) ||
                    !NIL_P(rb_funcall(rules, rb_intern("default"), 0)))
                    return Qnil;
                checked_default = 1;
            }
            value = replacement;
        } else if (!RTEST(value)) {
            value = replacement;
        }
        if (!plain_string(value) || !supported(rb_enc_get_index(value)) ||
            RSTRING_LEN(value) > 8 || rb_enc_str_coderange(value) != ENC_CODERANGE_7BIT)
            return Qnil;
        long length = RSTRING_LEN(value);
        if (used + length + 1 > (long)sizeof(values) || memchr(RSTRING_PTR(value), 0, length))
            return Qnil;
        memcpy(values + used, RSTRING_PTR(value), length);
        used += length;
        values[used++] = 0;
        long growth = (length + width - 1) / width;
        if (growth > factor)
            factor = growth;
        i += width;
    }

    long cap = factor * n;
    VALUE result = cap > (long)sizeof(scratch) ? rb_utf8_str_new(NULL, cap) : Qnil;
    if (RSTRING_LEN(word) != n)
        return Qnil;
    uint8_t *out = NIL_P(result) ? scratch : (uint8_t *)RSTRING_PTR(result);
    int64_t count = bru_approximate((const uint8_t *)RSTRING_PTR(word), n, out, cap, keys, size, values, used);
    RB_GC_GUARD(word);
    RB_GC_GUARD(rules);
    RB_GC_GUARD(replacement);
    if (bru_last_trap_code() || count < 0 || count > cap)
        return Qnil;
    if (NIL_P(result))
        return rb_utf8_str_new((const char *)scratch, (long)count);
    rb_str_set_len(result, (long)count);
    return result;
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

/* Allocate only the returned prefix and suffix. Keep any Ruby objects with
 * custom state or application-defined coercions on the Rails path. */
static int plain_utf8(VALUE text)
{
    return plain_string(text) && rb_enc_get_index(text) == rb_utf8_encindex() &&
           !rb_ivar_count(text) && valid_text(text, rb_utf8_encindex());
}

static VALUE append_omission(VALUE word, int64_t cut, VALUE omission)
{
    if (bru_last_trap_code() || cut < 0 || cut > RSTRING_LEN(word))
        return Qnil;
    if (cut == RSTRING_LEN(word))
        return rb_str_dup(word);
    long tail = RSTRING_LEN(omission);
    if (cut > LONG_MAX - tail)
        return Qnil;
    VALUE output = rb_utf8_str_new(NULL, (long)cut + tail);
    if (RSTRING_LEN(word) < cut || RSTRING_LEN(omission) != tail)
        return Qnil;
    memcpy(RSTRING_PTR(output), RSTRING_PTR(word), (size_t)cut);
    memcpy(RSTRING_PTR(output) + cut, RSTRING_PTR(omission), (size_t)tail);
    return output;
}

static VALUE truncate_with(VALUE self, VALUE word, VALUE count, VALUE omission, VALUE separator)
{
    if (!FIXNUM_P(count) || !plain_utf8(word) || !plain_utf8(omission))
        return Qnil;
    long chars = rb_str_strlen(omission);
    const uint8_t *bytes = (const uint8_t *)"";
    size_t size = 0;
    if (!NIL_P(separator)) {
        if (!plain_utf8(separator))
            return Qnil;
        bytes = (const uint8_t *)RSTRING_PTR(separator);
        size = RSTRING_LEN(separator);
    }
    int64_t cut = bru_character_prefix((const uint8_t *)RSTRING_PTR(word), RSTRING_LEN(word),
                                       FIX2LONG(count), chars, bytes, size);
    RB_GC_GUARD(separator);
    return append_omission(word, cut, omission);
}

static VALUE truncate_words_with(VALUE self, VALUE word, VALUE count, VALUE omission, VALUE separator)
{
    if (!FIXNUM_P(count) || !plain_utf8(word) || !plain_utf8(omission))
        return Qnil;
    const uint8_t *bytes = (const uint8_t *)"";
    size_t size = 0;
    if (!NIL_P(separator)) {
        if (!plain_utf8(separator) || RSTRING_LEN(separator) == 0)
            return Qnil;
        bytes = (const uint8_t *)RSTRING_PTR(separator);
        size = RSTRING_LEN(separator);
    }
    int64_t cut = bru_word_prefix((const uint8_t *)RSTRING_PTR(word), RSTRING_LEN(word),
                                  FIX2LONG(count), bytes, size);
    RB_GC_GUARD(separator);
    return append_omission(word, cut, omission);
}

static VALUE truncate_bytes_with(VALUE self, VALUE word, VALUE count, VALUE omission)
{
    if (!FIXNUM_P(count) || !plain_utf8(word) || !plain_utf8(omission))
        return Qnil;
    int64_t cut = bru_byte_prefix((const uint8_t *)RSTRING_PTR(word), RSTRING_LEN(word),
                                  FIX2LONG(count), RSTRING_LEN(omission));
    return append_omission(word, cut, omission);
}

static VALUE json_escape(VALUE self, VALUE word)
{
    return transform(word, JSON_ESCAPE, 0, 0);
}

static VALUE checked_blank(VALUE word)
{
    /* Checking the coderange lets Blood stop at the first non-space without
     * masking an invalid byte later in the string. */
    int encoding = rb_enc_get_index(word);
    if (!supported(encoding) || !valid_text(word, encoding))
        return Qnil;
    int64_t answer = bru_blank((const uint8_t *)RSTRING_PTR(word), RSTRING_LEN(word));
    RB_GC_GUARD(word);
    if (bru_last_trap_code() || answer < 0)
        return Qnil;
    return answer ? Qtrue : Qfalse;
}

static VALUE blank(VALUE self, VALUE word)
{
    return plain_string(word) ? checked_blank(word) : Qnil;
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
    /* SafeBuffer and other subclasses can use this read-only check as
     * long as Rails' empty? call would reach Ruby's original predicate.
     * Recheck the method table on each dispatch, including singleton classes. */
    if (!RB_TYPE_P(self, T_STRING) || !rb_method_basic_definition_p(CLASS_OF(self), rb_intern("empty?")))
        return rb_call_super(0, NULL);
    VALUE answer = checked_blank(self);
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

static VALUE string_indent_common(int argc, VALUE *argv, VALUE self, int bang)
{
    if (argc >= 1 && argc <= 3 && !rb_keyword_given_p() && !(bang && OBJ_FROZEN(self))) {
        VALUE answer = indent(Qnil, self, argv[0], argc > 1 ? argv[1] : Qnil, argc > 2 ? argv[2] : Qfalse);
        if (!NIL_P(answer))
            return bang ? rb_str_replace(self, answer) : answer;
    }
    return rb_call_super_kw(argc, argv, RB_PASS_CALLED_KEYWORDS);
}

static VALUE string_indent(int argc, VALUE *argv, VALUE self)
{
    return string_indent_common(argc, argv, self, 0);
}

static VALUE string_indent_bang(int argc, VALUE *argv, VALUE self)
{
    return string_indent_common(argc, argv, self, 1);
}

static VALUE string_remove(int argc, VALUE *argv, VALUE self)
{
    if (argc == 1 && !rb_keyword_given_p()) {
        VALUE answer = remove_pattern(Qnil, self, argv[0]);
        if (!NIL_P(answer))
            return answer;
    }
    return rb_call_super_kw(argc, argv, RB_PASS_CALLED_KEYWORDS);
}

static VALUE string_remove_bang(int argc, VALUE *argv, VALUE self)
{
    if (argc == 1 && !rb_keyword_given_p() && !OBJ_FROZEN(self)) {
        VALUE answer = remove_pattern(Qnil, self, argv[0]);
        if (!NIL_P(answer))
            return rb_str_replace(self, answer);
    }
    return rb_call_super_kw(argc, argv, RB_PASS_CALLED_KEYWORDS);
}

static VALUE truncate_options(int argc, VALUE *argv, VALUE self, int words)
{
    /* String#truncate returns dup before consulting the options. A byte
     * length within the character budget proves no cut is necessary. */
    if (!words && (argc == 1 || argc == 2) && FIXNUM_P(argv[0]) &&
        plain_string(self) && FIX2LONG(argv[0]) >= RSTRING_LEN(self) &&
        rb_enc_get_index(self) == rb_utf8_encindex() && !rb_ivar_count(self))
        return rb_str_dup(self);
    if (argc == 1 && !rb_keyword_given_p()) {
        VALUE answer = words ? truncate_words(Qnil, self, argv[0]) : truncate_text(Qnil, self, argv[0]);
        if (!NIL_P(answer))
            return answer;
    }
    else if (argc == 2 && RB_TYPE_P(argv[1], T_HASH) && RBASIC_CLASS(argv[1]) == rb_cHash &&
             rb_method_basic_definition_p(rb_cHash, rb_intern("[]"))) {
        VALUE sep = rb_hash_lookup2(argv[1], ID2SYM(rb_intern("separator")), Qundef);
        VALUE suffix = rb_hash_lookup2(argv[1], ID2SYM(rb_intern("omission")), Qundef);
        if (sep == Qundef || suffix == Qundef) {
            if (!NIL_P(rb_funcall(argv[1], rb_intern("default_proc"), 0)))
                return rb_call_super_kw(argc, argv, RB_PASS_CALLED_KEYWORDS);
            if (sep == Qundef) sep = rb_hash_aref(argv[1], ID2SYM(rb_intern("separator")));
            if (suffix == Qundef) suffix = rb_hash_aref(argv[1], ID2SYM(rb_intern("omission")));
        }
        if (!RTEST(suffix))
            suffix = rb_utf8_str_new_cstr("...");
        VALUE answer = words ?
            truncate_words_with(Qnil, self, argv[0], suffix, RTEST(sep) ? sep : Qnil) :
            truncate_with(Qnil, self, argv[0], suffix, RTEST(sep) ? sep : Qnil);
        if (!NIL_P(answer))
            return answer;
    }
    return rb_call_super_kw(argc, argv, RB_PASS_CALLED_KEYWORDS);
}

static VALUE string_truncate(int argc, VALUE *argv, VALUE self)
{
    return truncate_options(argc, argv, self, 0);
}

static VALUE string_truncate_words(int argc, VALUE *argv, VALUE self)
{
    return truncate_options(argc, argv, self, 1);
}

static VALUE string_truncate_bytes(int argc, VALUE *argv, VALUE self)
{
    if (argc == 1 && !rb_keyword_given_p()) {
        VALUE answer = truncate_bytes(Qnil, self, argv[0]);
        if (!NIL_P(answer))
            return answer;
    }
    else if (argc == 2 && rb_keyword_given_p() && RB_TYPE_P(argv[1], T_HASH) && RHASH_SIZE(argv[1]) == 1) {
        VALUE suffix = rb_hash_lookup2(argv[1], ID2SYM(rb_intern("omission")), Qundef);
        if (suffix != Qundef) {
            if (!RTEST(suffix))
                suffix = rb_utf8_str_new_cstr("");
            VALUE answer = truncate_bytes_with(Qnil, self, argv[0], suffix);
            if (!NIL_P(answer))
                return answer;
        }
    }
    return rb_call_super_kw(argc, argv, RB_PASS_CALLED_KEYWORDS);
}

static VALUE string_strip_heredoc(VALUE self)
{
    VALUE answer = strip_heredoc(Qnil, self);
    return NIL_P(answer) ? rb_call_super(0, NULL) : answer;
}

/* Rails returns a mutable duplicate for ASCII text. Leave unsupported
 * encodings, singleton behavior and strings carrying user data to Ruby. */
static VALUE ascii_copy(VALUE self, VALUE word)
{
    if (!plain_string(word) || rb_ivar_count(word))
        return Qnil;
    int enc = rb_enc_get_index(word);
    if (enc != rb_utf8_encindex() && enc != rb_usascii_encindex())
        return Qnil;
    return rb_enc_str_coderange(word) == ENC_CODERANGE_7BIT ? rb_str_dup(word) : Qnil;
}

/* ASCII input retains its identity. Valid multibyte input gets a separate
 * mutable string, even when the caller supplied a frozen one. */
static VALUE tidy_bytes(VALUE self, VALUE word, VALUE force)
{
    if (!plain_string(word))
        return Qnil;
    int encoding = rb_enc_get_index(word);
    if (!supported(encoding))
        return Qnil;
    int cr = rb_enc_str_coderange(word);
    if (cr == ENC_CODERANGE_7BIT)
        return word;
    if (encoding != rb_utf8_encindex() || rb_ivar_count(word))
        return Qnil;
    if (!RTEST(force) && cr == ENC_CODERANGE_VALID)
        return rb_str_dup(word);
    return transform(word, TIDY_BYTES, RTEST(force), 0);
}

static VALUE unicode_tidy_bytes(int argc, VALUE *argv, VALUE self)
{
    if (argc == 1 || argc == 2) {
        VALUE result = tidy_bytes(Qnil, argv[0], argc == 2 ? argv[1] : Qfalse);
        if (!NIL_P(result))
            return result;
    }
    return rb_call_super(argc, argv);
}

/* No character substitutions here. Preserve the original Rails method
 * for subclasses, encodings needing conversion and every escaped byte. */
static VALUE unwrapped_html_escape(VALUE self, VALUE word)
{
    if (plain_string(word) && supported(rb_enc_get_index(word))) {
        int64_t plain = bru_html_unchanged((const uint8_t *)RSTRING_PTR(word), RSTRING_LEN(word));
        RB_GC_GUARD(word);
        if (!bru_last_trap_code() && plain == 1)
            return word;
    }
    return rb_call_super(1, &word);
}

static VALUE escape_xml(VALUE self, VALUE word)
{
    VALUE answer = xml_name(self, word);
    return NIL_P(answer) ? transform(word, XML_ESCAPE, 0, 0) : answer;
}

static VALUE xml_name_escape(VALUE self, VALUE name)
{
    VALUE answer = escape_xml(Qnil, SYMBOL_P(name) ? rb_sym_to_s(name) : name);
    return NIL_P(answer) ? rb_call_super(1, &name) : answer;
}

/* Walk Ruby-owned containers under the GVL. No borrowed byte pointer or
 * array slot survives a Ruby allocation. Qundef signals that Rails must
 * handle the original tree (including any custom conversion methods). */
struct key_copy {
    VALUE result;
    int symbols;
    unsigned depth;
    int shallow;
};

static VALUE copy_keys(VALUE input, int symbols, unsigned depth);

static int copy_pair(VALUE key, VALUE value, VALUE arg)
{
    struct key_copy *state = (struct key_copy *)arg;
    if (SYMBOL_P(key)) {
        if (!state->symbols)
            key = rb_sym2str(key);
    } else if (plain_string(key)) {
        if (state->symbols) {
            int enc = rb_enc_get_index(key);
            if (!supported(enc) || !valid_text(key, enc))
                goto fallback;
            key = rb_str_intern(key);
        }
    } else {
        goto fallback;
    }

    VALUE child = state->shallow ? value : copy_keys(value, state->symbols, state->depth + 1);
    if (child == Qundef)
        goto fallback;
    rb_hash_aset(state->result, key, child);
    return ST_CONTINUE;
fallback:
    state->result = Qundef;
    return ST_STOP;
}

static VALUE copy_keys(VALUE input, int symbols, unsigned depth)
{
    if (RB_TYPE_P(input, T_HASH)) {
        if (depth >= 48 || RBASIC_CLASS(input) != rb_cHash)
            return Qundef;
        struct key_copy state = {rb_hash_new(), symbols, depth, 0};
        rb_hash_foreach(input, copy_pair, (VALUE)&state);
        return state.result;
    }
    if (RB_TYPE_P(input, T_ARRAY)) {
        if (depth >= 48 || RBASIC_CLASS(input) != rb_cArray)
            return Qundef;
        const long n = RARRAY_LEN(input);
        VALUE array = rb_ary_new_capa(n);
        for (long i = 0; i < n; ++i) {
            VALUE child = copy_keys(rb_ary_entry(input, i), symbols, depth + 1);
            if (child == Qundef)
                return Qundef;
            rb_ary_push(array, child);
        }
        return array;
    }
    return input;
}

/* Some CRuby releases implement Symbol#to_sym in Ruby and don't tag it
 * as a basic definition. Check that definition's origin before using the
 * identity shortcut. An override installed later must still take effect. */
static int core_symbol_method(ID id)
{
    if (rb_method_basic_definition_p(rb_cSymbol, id))
        return 1;
    if (!rb_method_boundp(rb_cSymbol, id, 1))
        return 0;
    VALUE method = rb_funcall(rb_cSymbol, rb_intern("instance_method"), 1, ID2SYM(id));
    VALUE source = rb_funcall(method, rb_intern("source_location"), 0);
    return RB_TYPE_P(source, T_ARRAY) &&
           rb_funcall(method, rb_intern("owner"), 0) == rb_cSymbol &&
           RTEST(rb_str_equal(rb_str_new_cstr("<internal:symbol>"), rb_ary_entry(source, 0)));
}

static VALUE deep_keys(VALUE self, VALUE input, VALUE symbols)
{
    if (!RB_TYPE_P(input, T_HASH))
        return Qnil;
    ID string_method = RTEST(symbols) ? rb_intern("to_sym") : rb_intern("to_s");
    ID symbol_method = RTEST(symbols) ? rb_intern("to_sym") : rb_intern("name");
    if (!rb_method_basic_definition_p(rb_cString, string_method) ||
        !core_symbol_method(symbol_method))
        return Qnil;
    VALUE result = copy_keys(input, RTEST(symbols), 0);
    return result == Qundef ? Qnil : result;
}

/* Rails interpolates both escaped components into a UTF-8 string.
 * Encode directly from byte snapshots. The output buffer never overlaps
 * either input, and every borrow ends before Ruby code or GC can run. */
static ID id_to_param, id_to_s;
static VALUE query_methods;

static int query_text(VALUE object)
{
    return plain_string(object) && supported(rb_enc_get_index(object)) &&
           RSTRING_LEN(object) <= INT32_MAX;
}

/* saved is either NULL or a key snapshot on the caller's stack. Never
 * keep a pointer into a Ruby string across an allocation. */
static VALUE encoded_pair(VALUE key, const uint8_t *saved, long k, VALUE value)
{
    uint8_t bytes[512];
    long n = RSTRING_LEN(value);
    int64_t size = bru_query_pair(saved ? saved : (const uint8_t *)RSTRING_PTR(key), k,
                                   bytes, sizeof(bytes), (const uint8_t *)RSTRING_PTR(value), n);
    if (bru_last_trap_code() || size < 1 || size > LONG_MAX ||
        size > 3 * ((int64_t)k + n) + 1)
        return Qnil;
    if (size <= (int64_t)sizeof(bytes))
        return rb_utf8_str_new((const char *)bytes, (long)size);
    VALUE answer = rb_utf8_str_new(NULL, (long)size);
    if ((!saved && k != RSTRING_LEN(key)) || n != RSTRING_LEN(value))
        return Qnil;
    int64_t written = bru_query_pair(saved ? saved : (const uint8_t *)RSTRING_PTR(key), k,
                                     (uint8_t *)RSTRING_PTR(answer), size,
                                     (const uint8_t *)RSTRING_PTR(value), n);
    if (bru_last_trap_code() || written != size)
        return Qnil;
    RB_GC_GUARD(key);
    RB_GC_GUARD(value);
    return answer;
}

static VALUE query_pair(VALUE self, VALUE key, VALUE value)
{
    if (!query_text(key) || !query_text(value))
        return Qnil;
    return encoded_pair(key, NULL, RSTRING_LEN(key), value);
}

static VALUE cgi_escape(VALUE text)
{
    VALUE cgi = rb_const_get(rb_cObject, rb_intern("CGI"));
    return rb_funcallv_public(cgi, rb_intern("escape"), 1, &text);
}

static VALUE scalar_to_query(VALUE self, VALUE key)
{
    /* Custom query encoders still own their methods. Keep the conversion
     * order of Object#to_query, even when to_param changes a mutable key. */
    VALUE name = rb_funcallv_public(key, id_to_param, 0, NULL);
    uint8_t saved[256];
    long len = -1;
    VALUE first = Qnil;
    if (query_text(name) && rb_enc_get_index(name) != rb_ascii8bit_encindex() &&
        RSTRING_LEN(name) <= (long)sizeof(saved)) {
        len = RSTRING_LEN(name);
        memcpy(saved, RSTRING_PTR(name), (size_t)len);
    } else {
        first = cgi_escape(name);
    }
    VALUE param = rb_funcallv(self, id_to_param, 0, NULL);
    VALUE value = rb_funcallv_public(param, id_to_s, 0, NULL);
    if (len >= 0) {
        if (query_text(value)) {
            VALUE pair = encoded_pair(Qnil, saved, len, value);
            if (!NIL_P(pair))
                return pair;
        }
        first = cgi_escape(rb_utf8_str_new((const char *)saved, len));
    }
    /* Let the running Ruby interpolate uncommon encodings. Its rules
     * changed in 4.1. Never repeat a user-defined to_param callback. */
    return rb_funcall(query_methods, rb_intern("join_escaped"), 2, first, cgi_escape(value));
}

/* Build Rails' parameter groups under the GVL. Keep each nested value's
 * to_query dispatch, including application-defined encoders, nil behavior
 * and escaped bytes. Only siblings at the same hash level are sorted. */
static ID id_to_query, id_empty, id_include;
struct query_group { VALUE parts, base, prefix; };

static int query_entry(VALUE key, VALUE value, VALUE context)
{
    struct query_group *group = (struct query_group *)context;
    if ((RB_TYPE_P(value, T_HASH) || RB_TYPE_P(value, T_ARRAY)) &&
        RTEST(rb_funcallv_public(value, id_empty, 0, NULL)))
        return ST_CONTINUE;

    VALUE name = key;
    if (RTEST(group->base)) {
        /* Interpolation resolves the key before concatenating. A callback
         * can mutate the namespace between entries or during key.to_s. */
        VALUE part = rb_obj_as_string(key);
        if (RTEST(group->prefix)) {
            name = rb_str_dup(group->prefix);
        } else {
            name = rb_str_dup(group->base);
            rb_str_cat(name, "[", 1);
        }
        rb_str_append(name, part);
        rb_str_cat(name, "]", 1);
    }
    VALUE item = rb_funcallv_public(value, id_to_query, 1, &name);
    if (RTEST(item))
        rb_ary_push(group->parts, item);
    return ST_CONTINUE;
}

static VALUE hash_to_query(int argc, VALUE *argv, VALUE self)
{
    VALUE name;
    rb_scan_args(argc, argv, "01", &name);
    if (!RB_TYPE_P(self, T_HASH) || RBASIC_CLASS(self) != rb_cHash ||
        (RTEST(name) && (!plain_string(name) || rb_enc_get_index(name) != rb_utf8_encindex())))
        return rb_call_super(argc, argv);

    struct query_group group = {rb_ary_new_capa(RHASH_SIZE(self)), name, Qnil};
    if (RTEST(name) && RB_OBJ_FROZEN(name)) {
        group.prefix = rb_str_dup(name);
        rb_str_cat(group.prefix, "[", 1);
    }
    rb_hash_foreach(self, query_entry, (VALUE)&group);
    if (RARRAY_LEN(group.parts) > 1) {
        VALUE brackets = rb_utf8_str_new_cstr("[]");
        if (!RTEST(name) || !RTEST(rb_funcallv_public(name, id_include, 1, &brackets)))
            rb_ary_sort_bang(group.parts);
    }
    return rb_ary_join(group.parts, rb_utf8_str_new_cstr("&"));
}

static VALUE array_to_query(VALUE self, VALUE name)
{
    if (!RB_TYPE_P(self, T_ARRAY) || RBASIC_CLASS(self) != rb_cArray ||
        (!SYMBOL_P(name) && (!plain_string(name) || rb_enc_get_index(name) != rb_utf8_encindex())))
        return rb_call_super(1, &name);
    VALUE prefix = rb_utf8_str_new_cstr("");
    rb_str_append(prefix, rb_obj_as_string(name));
    rb_str_append(prefix, rb_utf8_str_new_cstr("[]"));
    if (!RARRAY_LEN(self))
        return rb_funcallv_public(Qnil, id_to_query, 1, &prefix);
    VALUE parts = rb_ary_new_capa(RARRAY_LEN(self));
    for (long i = 0; i < RARRAY_LEN(self); ++i) {
        VALUE value = rb_ary_entry(self, i);
        rb_ary_push(parts, rb_funcallv_public(value, id_to_query, 1, &prefix));
    }
    return rb_ary_join(parts, rb_utf8_str_new_cstr("&"));
}

/* Keep the hash's own copy semantics (identity comparison, default
 * proc and instance variables). Dispatch deep_dup for every child so a
 * custom implementation runs once, even after the adapter is installed. */
static ID id_deep_dup;

static int duplicate_pair(VALUE key, VALUE value, VALUE result)
{
    if (!SYMBOL_P(key) && !RB_TYPE_P(key, T_STRING)) {
        rb_hash_delete(result, key);
        key = rb_funcallv_public(key, id_deep_dup, 0, NULL);
    }
    VALUE child = rb_funcallv_public(value, id_deep_dup, 0, NULL);
    rb_hash_aset(result, key, child);
    return ST_CONTINUE;
}

static VALUE hash_deep_dup(VALUE self)
{
    if (!RB_TYPE_P(self, T_HASH) || RBASIC_CLASS(self) != rb_cHash ||
        !rb_method_basic_definition_p(rb_cHash, rb_intern("each_pair")) ||
        !rb_method_basic_definition_p(rb_cHash, rb_intern("[]=")) ||
        !rb_method_basic_definition_p(rb_cHash, rb_intern("delete")) ||
        !rb_method_basic_definition_p(rb_cHash, rb_intern("dup")))
        return rb_call_super(0, NULL);
    VALUE result = rb_obj_dup(self);
    rb_hash_foreach(self, duplicate_pair, result);
    return result;
}

static VALUE hash_shallow_keys(VALUE self, int symbols)
{
    if (!RB_TYPE_P(self, T_HASH) || RBASIC_CLASS(self) != rb_cHash ||
        !rb_method_basic_definition_p(rb_cHash, rb_intern("transform_keys")) ||
        !rb_method_basic_definition_p(rb_cString, symbols ? rb_intern("to_sym") : rb_intern("to_s")) ||
        !core_symbol_method(symbols ? rb_intern("to_sym") : rb_intern("name")))
        return rb_call_super(0, NULL);
    struct key_copy state = {rb_hash_new(), symbols, 0, 1};
    rb_hash_foreach(self, copy_pair, (VALUE)&state);
    return state.result == Qundef ? rb_call_super(0, NULL) : state.result;
}

static VALUE hash_stringify_keys(VALUE self)
{
    return hash_shallow_keys(self, 0);
}

static VALUE hash_symbolize_keys(VALUE self)
{
    return hash_shallow_keys(self, 1);
}

RUBY_FUNC_EXPORTED void Init_inflector_native(void)
{
    VALUE base = rb_define_module("BloodRuby");
    VALUE mod = rb_define_module_under(base, "Inflector");
    rb_define_singleton_method(mod, "deep_keys", deep_keys, 2);
    rb_define_singleton_method(mod, "ascii_copy", ascii_copy, 1);
    rb_define_singleton_method(mod, "tidy_bytes", tidy_bytes, 2);
    rb_define_singleton_method(mod, "indent", indent, 4);
    rb_define_singleton_method(mod, "remove", remove_pattern, 2);
    rb_define_singleton_method(mod, "truncate", truncate_text, 2);
    rb_define_singleton_method(mod, "html_escape_once", html_escape_once, 1);
    rb_define_singleton_method(mod, "dasherize", dasherize, 1);
    rb_define_singleton_method(mod, "inflect_number", inflect_number, 3);
    rb_define_singleton_method(mod, "same_rules?", same_rules, 2);
    rb_define_singleton_method(mod, "underscore", underscore, 1);
    rb_define_singleton_method(mod, "camelize", camelize, 2);
    latin_keys = rb_ary_new();
    rb_global_variable(&latin_keys);
    rb_define_singleton_method(mod, "tag_attributes", tag_attributes, 4);
    rb_define_singleton_method(mod, "interpolate", interpolate, 2);
    rb_define_singleton_method(mod, "nfc", nfc, 1);
    rb_define_singleton_method(mod, "approximate", approximate, 3);
    rb_define_singleton_method(mod, "parameterize", parameterize, 3);
    rb_define_singleton_method(mod, "humanize", humanize, 3);
    rb_define_singleton_method(mod, "titleize", titleize, 2);
    rb_define_singleton_method(mod, "truncate_with", truncate_with, 4);
    rb_define_singleton_method(mod, "truncate_words_with", truncate_words_with, 4);
    rb_define_singleton_method(mod, "truncate_bytes_with", truncate_bytes_with, 3);
    rb_define_singleton_method(mod, "truncate_words", truncate_words, 2);
    rb_define_singleton_method(mod, "truncate_bytes", truncate_bytes, 2);
    rb_define_singleton_method(mod, "json_escape", json_escape, 1);
    rb_define_singleton_method(mod, "blank?", blank, 1);
    rb_define_singleton_method(mod, "squish", squish, 1);
    rb_define_singleton_method(mod, "strip_heredoc", strip_heredoc, 1);
    rb_define_singleton_method(mod, "xml_name", xml_name, 1);
    rb_define_singleton_method(mod, "xml_name_escape", escape_xml, 1);

    id_deep_dup = rb_intern("deep_dup");
    VALUE hashes = rb_define_module_under(mod, "HashMethods");
    id_to_param = rb_intern("to_param");
    id_to_s = rb_intern("to_s");
    rb_define_singleton_method(mod, "query_pair", query_pair, 2);
    query_methods = rb_define_module_under(mod, "QueryMethods");
    rb_global_variable(&query_methods);
    rb_define_method(query_methods, "to_query", scalar_to_query, 1);
    id_to_query = rb_intern("to_query");
    id_empty = rb_intern("empty?");
    id_include = rb_intern("include?");
    VALUE arrays = rb_define_module_under(mod, "ArrayMethods");
    rb_define_method(arrays, "to_query", array_to_query, 1);
    rb_define_method(hashes, "to_query", hash_to_query, -1);
    rb_define_method(hashes, "deep_dup", hash_deep_dup, 0);
    rb_define_method(hashes, "stringify_keys", hash_stringify_keys, 0);
    rb_define_method(hashes, "symbolize_keys", hash_symbolize_keys, 0);

    VALUE strings = rb_define_module_under(mod, "StringMethods");
    rb_define_method(strings, "indent", string_indent, -1);
    rb_define_method(strings, "indent!", string_indent_bang, -1);
    rb_define_method(strings, "remove", string_remove, -1);
    rb_define_method(strings, "remove!", string_remove_bang, -1);
    rb_define_method(strings, "truncate", string_truncate, -1);
    rb_define_method(strings, "blank?", string_blank, 0);
    rb_define_method(strings, "squish", string_squish, 0);
    rb_define_method(strings, "squish!", string_squish_bang, 0);
    rb_define_method(strings, "truncate_words", string_truncate_words, -1);
    rb_define_method(strings, "truncate_bytes", string_truncate_bytes, -1);
    rb_define_method(strings, "strip_heredoc", string_strip_heredoc, 0);
    VALUE unicode = rb_define_module_under(mod, "UnicodeMethods");
    rb_define_method(unicode, "tidy_bytes", unicode_tidy_bytes, -1);
    VALUE names = rb_define_module_under(mod, "XMLMethods");
    rb_define_method(names, "unwrapped_html_escape", unwrapped_html_escape, 1);
    rb_define_method(names, "xml_name_escape", xml_name_escape, 1);
}
