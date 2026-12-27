/* The algorithms live in src/{inflector,text_filters}.blood. This bridge
 * owns the Ruby type/encoding checks and the disjoint byte buffers. */
#include <ruby.h>
#include <ruby/encoding.h>
#include <limits.h>
#include <string.h>
#include "bru.h"

enum operation {
    TIDY_BYTES, INDENT, REMOVE, TRUNCATE_TEXT, DASHERIZE, HTML_ESCAPE_ONCE,
    INFLECT_NUMBER, UNDERSCORE, CAMELIZE, SQUISH, STRIP_HEREDOC,
    PARAMETERIZE, HUMANIZE, TITLEIZE, TRUNCATE_WORDS, TRUNCATE_BYTES, JSON_ESCAPE, XML_ESCAPE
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
    if ((op == TIDY_BYTES || op == INDENT || op == TRUNCATE_BYTES || op == TRUNCATE_TEXT || op == REMOVE || op == HTML_ESCAPE_ONCE) &&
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

    VALUE child = copy_keys(value, state->symbols, state->depth + 1);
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
        struct key_copy state = {rb_hash_new(), symbols, depth};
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

RUBY_FUNC_EXPORTED void Init_inflector_native(void)
{
    VALUE base = rb_define_module("BloodRuby");
    VALUE mod = rb_define_module_under(base, "Inflector");
    rb_define_singleton_method(mod, "deep_keys", deep_keys, 2);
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
