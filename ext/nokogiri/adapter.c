// Optional Nokogiri DOM bridge. The VM owns one opaque handle for each
// document. Node numbers are local to the owning document and never expose
// an address. Unlinked nodes stay alive until that document is collected.
#include <libxml/HTMLparser.h>
#include <libxml/HTMLtree.h>
#include <libxml/parser.h>
#include <libxml/xmlsave.h>
#include <libxml/xpath.h>
#include <libxml/xpathInternals.h>
#include <errno.h>
#include <limits.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#if LIBXML_VERSION < 21504
#error Build with the pinned libxml2 release
#endif

typedef void (*Reply)(void *, int32_t, const void *, size_t);
enum { TEXT, NIL, BYTES, SYNTAX, XPATH, UNSUPPORTED, ARGUMENT, FAILURE };
enum { MAX_NODES = 2000000, MAX_BYTES = 32 << 20, MAX_DEPTH = 256 };
typedef struct {
    xmlDoc *doc;
    xmlNode **slots;
    uint32_t used, size;
    char error[2048];
    int line, column, code;
    xmlErrorLevel level;
} Tree;

typedef struct {
    const char *p;
    size_t n;
    void *context;
    Reply send;
    int bad;
} Call;

static void text(Call *c, int status, const char *s) {
    c->send(c->context, s ? status : NIL, s, s ? strlen(s) : 0);
}
static void number(Call *c, int64_t value) {
    char tmp[32];
    snprintf(tmp, sizeof tmp, "%lld", (long long)value);
    text(c, TEXT, tmp);
}
static void invalid(Call *c) {
    text(c, ARGUMENT, "invalid document or node operation");
}
static void unavailable(Call *c) {
    text(c, UNSUPPORTED, "unsupported Nokogiri operation");
}
static void failed(Call *c) {
    text(c, FAILURE, "libxml2 could not complete this document operation");
}
static const char *field(Call *c) {
    const char *s = c->p;
    const char *end = c->n ? memchr(s, 0, c->n) : NULL;
    if (!end) {
        c->bad = 1;
        return "";
    }
    c->p = end + 1;
    c->n -= c->p - s;
    return s;
}
static int integer(Call *c) {
    const char *s = field(c);
    char *end;
    errno = 0;
    long n = strtol(s, &end, 10);
    if (errno || !*s || *end || n < 0 || n > INT_MAX) {
        c->bad = 1;
        return 0;
    }
    return (int)n;
}

static int element(const xmlNode *node) { return node && node->type == XML_ELEMENT_NODE; }
static int container(const xmlNode *node) {
    return node && (element(node) || node->type == XML_DOCUMENT_NODE ||
        node->type == XML_HTML_DOCUMENT_NODE || node->type == XML_DOCUMENT_FRAG_NODE);
}
static int leaf(const xmlNode *node) {
    return node && (node->type == XML_TEXT_NODE || node->type == XML_CDATA_SECTION_NODE ||
        node->type == XML_COMMENT_NODE || node->type == XML_PI_NODE);
}
static int movable(const xmlNode *node) { return element(node) || leaf(node); }

static uint32_t token(Tree *tree, xmlNode *node) {
    // Only expose actual tree nodes. DTD declarations and namespace-axis
    // entries have different layouts and are owned by the parser or XPath.
    if (!node || !(movable(node) || container(node) || node->type == XML_ATTRIBUTE_NODE ||
        node->type == XML_DTD_NODE) || node->doc != tree->doc) return 0;
    uintptr_t key = (uintptr_t)node->_private;
    if (key && key <= tree->used && tree->slots[key-1] == node) return ((uint32_t)key << 5) | node->type;
    if (tree->used >= MAX_NODES) return 0;
    if (tree->size == tree->used) {
        size_t capacity = tree->size ? tree->size * 2 : 64;
        xmlNode **slots = realloc(tree->slots, capacity * sizeof(*slots));
        if (!slots) return 0;
        tree->size = capacity;
        tree->slots = slots;
    }
    tree->slots[tree->used++] = node;
    node->_private = (void *)(uintptr_t)tree->used;
    return (tree->used << 5) | node->type;
}
static xmlNode *lookup(Call *c, Tree *tree) {
    uint32_t key = integer(c);
    uint32_t pos = key >> 5;
    if (!tree || !pos || pos > tree->used || tree->slots[pos-1]->type != (key & 31)) {
        c->bad = 1;
        return NULL;
    }
    return tree->slots[pos-1];
}

static void one(Call *c, Tree *tree, xmlNode *node) {
    if (!node) { text(c, NIL, NULL); return; }
    uint32_t value = token(tree, node);
    if (value) number(c, value);
    else failed(c);
}
static void list(Call *c, Tree *tree, xmlNode *first, int elements) {
    size_t n = 0;
    for (xmlNode *p = first; p; p = p->next) {
        if (!elements || element(p)) n++;
        if (n > MAX_NODES) { failed(c); return; }
    }
    uint32_t *ids = n ? malloc(n * sizeof(*ids)) : NULL;
    if (n && !ids) { failed(c); return; }
    size_t i = 0;
    for (xmlNode *p = first; p; p = p->next) {
        if (elements && !element(p)) continue;
        if (!(ids[i++] = token(tree, p))) { free(ids); failed(c); return; }
    }
    c->send(c->context, BYTES, ids, n * sizeof(*ids));
    free(ids);
}
static void free_detached(xmlNode *node) {
    if (node->type == XML_ATTRIBUTE_NODE) xmlFreeProp((xmlAttr *)node);
    else if (node->type == XML_DTD_NODE) xmlFreeDtd((xmlDtd *)node);
    else xmlFreeNode(node);
}
static void dispose(Tree *tree) {
    if (!tree) return;
    // Discard all child references before freeing any detached roots.
    for (uint32_t i = 0; i < tree->used; i++) {
        xmlNode *node = tree->slots[i];
        if (node == (xmlNode *)tree->doc || node->parent) tree->slots[i] = NULL;
    }
    for (uint32_t i = 0; i < tree->used; i++)
        if (tree->slots[i]) free_detached(tree->slots[i]);
    xmlFreeDoc(tree->doc);
    free(tree->slots);
    free(tree);
}
static void diagnostic(void *userdata, const xmlError *err) {
    Tree *tree = userdata;
    if (!err || !err->message || err->level < tree->level) return;
    tree->line = err->line;
    tree->column = err->int2;
    tree->code = err->code;
    tree->level = err->level;
    snprintf(tree->error, sizeof tree->error, "%s", err->message);
}
static xmlParserErrors deny(void *ctx, const char *url, const char *id,
                            xmlResourceType type, xmlParserInputFlags flags, xmlParserInput **out) {
    (void)ctx; (void)url; (void)id; (void)type; (void)flags;
    *out = NULL;
    return XML_IO_ENOENT;
}
static void document(Call *c, uintptr_t *handle, int parse) {
    int html = integer(c);
    int flags = integer(c);
    const char *encoding = field(c);
    const char *url = field(c);
    if (c->bad || *handle || html > 1 || c->n > MAX_BYTES) { invalid(c); return; }
    // HTML_PARSE_NODEFDTD shares a bit with XML_PARSE_DTDLOAD.
    if ((flags & XML_PARSE_HUGE) || (!html && (flags & (XML_PARSE_NOENT |
          XML_PARSE_DTDLOAD | XML_PARSE_DTDATTR | XML_PARSE_DTDVALID | XML_PARSE_XINCLUDE)))) {
        text(c, UNSUPPORTED, "unsafe or unsupported XML parsing option");
        return;
    }
    Tree *t = calloc(1, sizeof(*t));
    if (!t) { failed(c); return; }
    if (!parse) {
        t->doc = html ? htmlNewDocNoDtD(NULL, NULL) : xmlNewDoc(BAD_CAST "1.0");
    } else {
        xmlParserCtxt *ctx = html ? htmlNewParserCtxt() : xmlNewParserCtxt();
        if (!ctx) { free(t); failed(c); return; }
        xmlCtxtSetResourceLoader(ctx, deny, NULL);
        xmlCtxtSetErrorHandler(ctx, diagnostic, t);
        const char *enc = *encoding ? encoding : NULL;
        const char *file = *url ? url : NULL;
        if (html) {
            int options = flags & (HTML_PARSE_NODEFDTD | HTML_PARSE_NOBLANKS |
                                   HTML_PARSE_NOIMPLIED | HTML_PARSE_IGNORE_ENC);
            t->doc = htmlCtxtReadMemory(ctx, c->p, (int)c->n, file, enc, options);
        } else {
            int options = XML_PARSE_NO_XXE | (flags & (XML_PARSE_RECOVER | XML_PARSE_NOBLANKS |
                XML_PARSE_NSCLEAN | XML_PARSE_NOCDATA | XML_PARSE_BIG_LINES | XML_PARSE_PEDANTIC));
            t->doc = xmlCtxtReadMemory(ctx, c->p, (int)c->n, file, enc, options);
        }
        xmlFreeParserCtxt(ctx);
    }
    if (!t->doc || (!(flags & XML_PARSE_RECOVER) && t->level >= XML_ERR_ERROR)) {
        text(c, SYNTAX, *t->error ? t->error : "invalid document");
        dispose(t);
        return;
    }
    if (!html && (t->doc->extSubset || (t->doc->intSubset &&
        (t->doc->intSubset->entities || t->doc->intSubset->pentities)))) {
        text(c, SYNTAX, "entity declarations are disabled");
        dispose(t);
        return;
    }
    if (!token(t, (xmlNode *)t->doc)) { dispose(t); failed(c); return; }
    *handle = (uintptr_t)t;
    one(c, t, (xmlNode *)t->doc);
}

static int space(unsigned char ch) {
    return ch == ' ' || ch == '\t' || ch == '\r' || ch == '\n' || ch == '\f';
}
// Functions used by the installed gem's CSS-to-XPath visitor.
static void css_class(xmlXPathParserContext *ctx, int argc) {
    if (argc != 2) { xmlXPathSetArityError(ctx); return; }
    xmlChar *wanted = xmlXPathPopString(ctx);
    xmlChar *classes = xmlXPathPopString(ctx);
    int found = 0;
    if (wanted && *wanted && classes) {
        size_t n = xmlStrlen(wanted);
        const xmlChar *p = classes;
        while (*p) {
            while (space(*p)) p++;
            const xmlChar *s = p;
            while (*p && !space(*p)) p++;
            if ((size_t)(p-s) == n && !memcmp(s, wanted, n)) { found = 1; break; }
        }
    }
    xmlFree(wanted);
    xmlFree(classes);
    xmlXPathReturnBoolean(ctx, found);
}
static void local_name(xmlXPathParserContext *ctx, int argc) {
    if (argc != 1) { xmlXPathSetArityError(ctx); return; }
    xmlChar *wanted = xmlXPathPopString(ctx);
    xmlNode *p = ctx->context->node;
    int found = element(p) && wanted && xmlStrEqual(wanted, p->name);
    xmlFree(wanted);
    xmlXPathReturnBoolean(ctx, found);
}
static void xpath_value(Call *c, Tree *t, xmlXPathObject *result) {
    if (result->type == XPATH_NODESET) {
        xmlNodeSet *set = result->nodesetval;
        int n = set ? set->nodeNr : 0;
        if (n < 0 || n > MAX_NODES) { failed(c); return; }
        if (n && set->nodeTab[0]->type == XML_NAMESPACE_DECL) {
            // Namespace-axis entries belong to the temporary XPath result,
            // so copy prefix and href before the result is released.
            xmlBuffer *out = xmlBufferCreate();
            if (!out || xmlBufferAdd(out, BAD_CAST "P", 1)) {
                xmlBufferFree(out); failed(c); return;
            }
            for (int i = 0; i < n; i++) {
                xmlNs *ns = (xmlNs *)set->nodeTab[i];
                if (ns->type != XML_NAMESPACE_DECL || !ns->href ||
                    xmlBufferAdd(out, ns->prefix ? ns->prefix : BAD_CAST "", -1) ||
                    xmlBufferAdd(out, BAD_CAST "", 1) || xmlBufferAdd(out, ns->href, -1) ||
                    xmlBufferAdd(out, BAD_CAST "", 1)) {
                    xmlBufferFree(out); unavailable(c); return;
                }
            }
            c->send(c->context, TEXT, xmlBufferContent(out), xmlBufferLength(out));
            xmlBufferFree(out);
            return;
        }
        uint32_t *ids = n ? malloc(sizeof(*ids) * n) : NULL;
        if (n && !ids) { failed(c); return; }
        for (int i = 0; i < n; i++) {
            xmlNode *node = set->nodeTab[i];
            if (!node || node->type == XML_NAMESPACE_DECL) { free(ids); unavailable(c); return; }
            if (!(ids[i] = token(t, node))) { free(ids); failed(c); return; }
        }
        c->send(c->context, BYTES, ids, n * sizeof(*ids));
        free(ids);
    } else if (result->type == XPATH_BOOLEAN) {
        text(c, TEXT, result->boolval ? "T" : "F");
    } else if (result->type == XPATH_STRING || result->type == XPATH_NUMBER) {
        xmlChar *value = xmlXPathCastToString(result);
        if (!value) { failed(c); return; }
        size_t n = xmlStrlen(value);
        char *bytes = malloc(n+1);
        if (bytes) {
            bytes[0] = result->type == XPATH_NUMBER ? 'N' : 'S';
            memcpy(bytes + 1, value, n);
            c->send(c->context, TEXT, bytes, n+1);
            free(bytes);
        } else failed(c);
        xmlFree(value);
    } else unavailable(c);
}
static void xpath(Call *c, Tree *t, xmlNode *node) {
    const char *query = field(c);
    if (c->bad || strlen(query) > (1u << 20)) { invalid(c); return; }
    xmlXPathContext *ctx = xmlXPathNewContext(t->doc);
    if (!ctx) { failed(c); return; }
    Tree errors = {0};
    xmlXPathSetErrorHandler(ctx, diagnostic, &errors);
    const xmlChar *uri = BAD_CAST "urn:blood-ruby:nokogiri-builtin";
    if (xmlXPathSetContextNode(node, ctx) != 0 ||
        xmlXPathRegisterNs(ctx, BAD_CAST "nokogiri-builtin", uri) != 0 ||
        xmlXPathRegisterFuncNS(ctx, BAD_CAST "css-class", uri, css_class) != 0 ||
        xmlXPathRegisterFuncNS(ctx, BAD_CAST "local-name-is", uri, local_name) != 0) {
        xmlXPathFreeContext(ctx);
        failed(c);
        return;
    }
    while (c->n && !c->bad) {
        const char *kind = field(c);
        const char *key = field(c);
        const char *val = field(c);
        if (c->bad || !*key) { c->bad = 1; break; }
        if (!strcmp(kind, "ns")) {
            if (xmlXPathRegisterNs(ctx, BAD_CAST key, BAD_CAST val)) c->bad = 1;
        } else if (!strcmp(kind, "var")) {
            xmlXPathObject *v = xmlXPathNewString(BAD_CAST val);
            if (!v || xmlXPathRegisterVariable(ctx, BAD_CAST key, v)) {
                xmlXPathFreeObject(v);
                c->bad = 1;
            }
        } else c->bad = 1;
    }
    if (c->bad) invalid(c);
    else {
        xmlXPathObject *result = xmlXPathEvalExpression(BAD_CAST query, ctx);
        if (!result) text(c, XPATH, *errors.error ? errors.error : "invalid XPath expression");
        else {
            xpath_value(c, t, result);
            xmlXPathFreeObject(result);
        }
    }
    xmlXPathFreeContext(ctx);
}

static void write_node(Call *c, xmlNode *node) {
    int flags = integer(c);
    const char *encoding = field(c);
    const char *indent = field(c);
    if (c->bad || flags > 127 || strlen(indent) > 64) { invalid(c); return; }
    xmlBuffer *out = xmlBufferCreate();
    if (!out) { failed(c); return; }
    xmlSaveCtxt *ctx = xmlSaveToBuffer(out, *encoding ? encoding : NULL, flags);
    if (!ctx) { xmlBufferFree(out); failed(c); return; }
    if (*indent) xmlSaveSetIndentString(ctx, indent);
    long result = xmlSaveTree(ctx, node);
    int status = xmlSaveClose(ctx);
    if (result < 0 || status < 0) failed(c);
    else c->send(c->context, BYTES, xmlBufferContent(out), xmlBufferLength(out));
    xmlBufferFree(out);
}
static void xml_string(Call *c, xmlChar *str) {
    text(c, TEXT, (const char *)str);
    xmlFree(str);
}
static void namespaces(Call *c, xmlNode *node, int all) {
    xmlBuffer *out = xmlBufferCreate();
    if (!out) { failed(c); return; }
    int ok = 1;
    while (node && element(node)) {
        for (xmlNs *ns = node->nsDef; ns; ns = ns->next) {
            if (xmlBufferAdd(out, ns->prefix ? ns->prefix : BAD_CAST "", -1) ||
                xmlBufferAdd(out, BAD_CAST "", 1) ||
                xmlBufferAdd(out, ns->href ? ns->href : BAD_CAST "", -1) ||
                xmlBufferAdd(out, BAD_CAST "", 1)) ok = 0;
        }
        node = all ? node->parent : NULL;
    }
    if (!ok) failed(c);
    else c->send(c->context, TEXT, xmlBufferContent(out), xmlBufferLength(out));
    xmlBufferFree(out);
}

static int depth_ok(const xmlNode *p, int room) {
    if (room < 1) return 0;
    for (const xmlNode *n = p->children; n; n = n->next)
        if (!depth_ok(n, room - 1)) return 0;
    return 1;
}
static int valid_name(const char *name) {
    return name && *name && xmlValidateName(BAD_CAST name, 0) == 0;
}
// Create only a declaration. No resource is fetched or parsed.
static void create_subset(Call *c, Tree *t) {
    const char *name = field(c);
    const char *external = field(c);
    const char *system = field(c);
    if (c->bad || !valid_name(name) || strpbrk(external, "\"<>") ||
        strpbrk(system, "\"<>")) {
        invalid(c);
        return;
    }
    if (t->doc->intSubset) {
        text(c, FAILURE, "Document already has an internal subset");
        return;
    }
    xmlDtd *dtd = xmlCreateIntSubset(t->doc, BAD_CAST name,
        *external ? BAD_CAST external : NULL, *system ? BAD_CAST system : NULL);
    if (!dtd) { failed(c); return; }
    one(c, t, (xmlNode *)dtd);
}
static void create(Call *c, Tree *t) {
    int type = integer(c);
    const xmlChar *value = BAD_CAST field(c);
    if (c->bad) { invalid(c); return; }
    xmlNode *node = NULL;
    switch (type) {
        case XML_ELEMENT_NODE:
            if (!valid_name((const char *)value)) { invalid(c); return; }
            node = xmlNewDocNode(t->doc, NULL, value, NULL);
            break;
        case XML_TEXT_NODE: node = xmlNewDocText(t->doc, value); break;
        case XML_CDATA_SECTION_NODE: node = xmlNewCDataBlock(t->doc, value, xmlStrlen(value)); break;
        case XML_COMMENT_NODE: node = xmlNewDocComment(t->doc, value); break;
        case XML_DOCUMENT_FRAG_NODE: node = xmlNewDocFragment(t->doc); break;
        default: unavailable(c); return;
    }
    if (!node || !token(t, node)) { xmlFreeNode(node); failed(c); return; }
    one(c, t, node);
}
static void attach(Call *c, Tree *t, Tree *src, xmlNode *anchor, const char *op) {
    if (!src) src = t;
    xmlNode *child = lookup(c, src);
    int append = !strcmp(op, "append");
    int replace = !strcmp(op, "replace");
    int before = replace || !strcmp(op, "before");
    xmlNode *parent = append ? anchor : anchor->parent;
    if (c->bad || !movable(child) || !container(parent) || (!append && !movable(anchor)) ||
        child == anchor || child == parent) { invalid(c); return; }
    int room = MAX_DEPTH;
    for (xmlNode *p = parent; p; p = p->parent) {
        if (p == child || --room <= 0) { invalid(c); return; }
    }
    if (!depth_ok(child, room)) { invalid(c); return; }
    if (parent == (xmlNode *)t->doc) {
        xmlNode *root = xmlDocGetRootElement(t->doc);
        if (element(child) && root && root != child && !(replace && anchor == root)) {
            text(c, ARGUMENT, "a document may only have one root");
            return;
        }
    }
    if (src != t) {
        child = xmlDocCopyNode(child, t->doc, 1);
        if (!child || !token(t, child)) { xmlFreeNode(child); failed(c); return; }
    }
    xmlUnlinkNode(child);
    // Sibling insertion keeps adjacent text nodes separate. Coalescing
    // them would invalidate existing wrappers in the VM.
    xmlNode *result;
    if (append) {
        result = parent->last ? xmlAddNextSibling(parent->last, child) : xmlAddChild(parent, child);
    } else {
        result = before ? xmlAddPrevSibling(anchor, child) : xmlAddNextSibling(anchor, child);
    }
    if (!result) { failed(c); return; }
    if (replace) xmlUnlinkNode(anchor);
    // Keep both wrappers valid when adjacent text becomes one node.
    // xmlTextMerge frees one of its arguments, so retain the detached text
    // under its old token and return the surviving node for Ruby to rebind.
    if (result->type == XML_TEXT_NODE && result->prev && result->prev->type == XML_TEXT_NODE) {
        xmlNode *previous = result->prev;
        if (xmlNodeAddContent(previous, result->content)) { failed(c); return; }
        xmlUnlinkNode(result);
        result = previous;
    } else if (result->type == XML_TEXT_NODE && result->next && result->next->type == XML_TEXT_NODE) {
        xmlNode *next = result->next;
        xmlChar *merged = xmlStrncatNew(result->content, next->content, -1);
        if (!merged || xmlNodeSetContent(next, merged)) { xmlFree(merged); failed(c); return; }
        xmlFree(merged);
        xmlUnlinkNode(result);
        result = next;
    }
    one(c, t, result);
}
static void copy_document(Call *c, uintptr_t *handle, Tree *src) {
    int level = integer(c);
    if (*handle || !src || c->bad || level > 1) { invalid(c); return; }
    Tree *tree = calloc(1, sizeof(*tree));
    if (!tree) { failed(c); return; }
    tree->doc = xmlCopyDoc(src->doc, level);
    if (!tree->doc || !token(tree, (xmlNode *)tree->doc)) {
        dispose(tree);
        failed(c);
        return;
    }
    *handle = (uintptr_t)tree;
    one(c, tree, (xmlNode *)tree->doc);
}
static void copy_node(Call *c, Tree *tree, Tree *src) {
    xmlNode *node = lookup(c, src);
    int level = integer(c);
    if (!node || c->bad || level > 2 || !(movable(node) ||
        node->type == XML_DOCUMENT_FRAG_NODE || node->type == XML_ATTRIBUTE_NODE)) {
        invalid(c);
        return;
    }
    xmlNode *copy = xmlDocCopyNode(node, tree->doc, level);
    if (!copy || !token(tree, copy)) {
        if (copy) free_detached(copy);
        failed(c);
        return;
    }
    one(c, tree, copy);
}
static int set_text(Tree *t, xmlNode *p, const char *value) {
    if (leaf(p)) return xmlNodeSetContent(p, BAD_CAST value) == 0;
    if (!element(p) && p->type != XML_ATTRIBUTE_NODE) return 0;
    // Never let a libxml2 setter free a child with a live Ruby wrapper.
    for (xmlNode *ch = p->children; ch; ch = ch->next)
        if (!token(t, ch)) return 0;
    while (p->children) xmlUnlinkNode(p->children);
    if (!*value && element(p)) return 1;
    xmlNode *str = xmlNewDocText(t->doc, BAD_CAST value);
    if (!str) return 0;
    if (!xmlAddChild(p, str)) { xmlFreeNode(str); return 0; }
    return 1;
}
static void attribute(Call *c, Tree *t, xmlNode *p, const char *op) {
    const char *key = field(c);
    if (c->bad) { invalid(c); return; }
    if (!element(p)) { text(c, NIL, NULL); return; }
    xmlAttr *found = NULL;
    for (xmlAttr *attr = p->properties; attr; attr = attr->next) {
        if (xmlStrEqual(attr->name, BAD_CAST key)) { found = attr; break; }
    }
    if (!strcmp(op, "attr")) one(c, t, (xmlNode *)found);
    else if (!strcmp(op, "get")) {
        if (found) xml_string(c, xmlNodeGetContent((xmlNode *)found));
        else text(c, NIL, NULL);
    } else {
        const char *value = field(c);
        if (c->bad || !valid_name(key)) { invalid(c); return; }
        if (!found) found = xmlNewProp(p, BAD_CAST key, BAD_CAST value);
        else if (!set_text(t, (xmlNode *)found, value)) { failed(c); return; }
        if (!found) { failed(c); return; }
        one(c, t, (xmlNode *)found);
    }
}
static void ns_op(Call *c, Tree *t, xmlNode *p, const char *op) {
    int attr = p->type == XML_ATTRIBUTE_NODE;
    if (!strcmp(op, "definitions") || !strcmp(op, "scopes")) {
        namespaces(c, attr ? p->parent : p, !strcmp(op, "scopes"));
        return;
    }
    if (!element(p) && !attr) { text(c, NIL, NULL); return; }
    if (!strcmp(op, "prefix") || !strcmp(op, "href")) {
        xmlNs *ns = p->ns;
        text(c, TEXT, !ns ? NULL : (const char *)(!strcmp(op, "prefix") ? ns->prefix : ns->href));
        return;
    }
    const char *prefix = field(c);
    const char *href = field(c);
    if (c->bad || (*prefix && !valid_name(prefix))) { invalid(c); return; }
    if (!*href) { xmlSetNs(p, NULL); text(c, NIL, NULL); return; }
    xmlNode *target = attr ? p->parent : p;
    if (!element(target)) { invalid(c); return; }
    const xmlChar *name = *prefix ? BAD_CAST prefix : NULL;
    xmlNs *ns = xmlSearchNs(t->doc, target, name);
    if (!ns || !xmlStrEqual(ns->href, BAD_CAST href))
        ns = xmlNewNs(target, BAD_CAST href, name);
    if (!ns) { failed(c); return; }
    if (!strcmp(op, "set_ns") || !*prefix) xmlSetNs(p, ns);
    text(c, NIL, NULL);
}

static void node_call(Call *c, Tree *t, Tree *src, const char *op) {
    xmlNode *p = lookup(c, t);
    if (!p || c->bad) { invalid(c); return; }
    int attr = p->type == XML_ATTRIBUTE_NODE;
    int doc = p == (xmlNode *)t->doc;
    if (p->type == XML_DTD_NODE) {
        xmlDtd *dtd = (xmlDtd *)p;
        if (!strcmp(op, "public_id")) { text(c, TEXT, (const char *)dtd->ExternalID); return; }
        if (!strcmp(op, "system_id")) { text(c, TEXT, (const char *)dtd->SystemID); return; }
        if (!strcmp(op, "unlink")) {
            // Clears the document's subset pointer. The old wrapper owns
            // a token until disposal, even if a new doctype is installed.
            xmlUnlinkNode(p);
            one(c, t, p);
            return;
        }
        if (strcmp(op, "name") && strcmp(op, "parent") && strcmp(op, "prev") &&
            strcmp(op, "next") && strcmp(op, "serialize")) {
            unavailable(c);
            return;
        }
    }
    if (!strcmp(op, "name")) text(c, TEXT, doc ? "document" : (const char *)p->name);
    else if (!strcmp(op, "line")) number(c, xmlGetLineNo(p));
    else if (!strcmp(op, "content")) xml_string(c, xmlNodeGetContent(p));
    else if (!strcmp(op, "path")) xml_string(c, xmlGetNodePath(p));
    else if (!strcmp(op, "lang")) xml_string(c, xmlNodeGetLang(p));
    else if (!strcmp(op, "parent")) one(c, t, p->parent);
    else if (!strcmp(op, "next")) one(c, t, p->next);
    else if (!strcmp(op, "prev")) one(c, t, p->prev);
    else if (!strcmp(op, "child")) one(c, t, p->children);
    else if (!strcmp(op, "children")) list(c, t, p->children, 0);
    else if (!strcmp(op, "elements")) list(c, t, p->children, 1);
    else if (!strcmp(op, "attrs")) list(c, t, element(p) ? (xmlNode *)p->properties : NULL, 0);
    else if (!strcmp(op, "attr") || !strcmp(op, "set") || !strcmp(op, "get")) attribute(c, t, p, op);
    else if (!strcmp(op, "definitions") || !strcmp(op, "scopes") ||
             !strcmp(op, "prefix") || !strcmp(op, "href") ||
             !strcmp(op, "set_ns") || !strcmp(op, "add_ns")) ns_op(c, t, p, op);
    else if (!strcmp(op, "serialize")) write_node(c, p);
    else if (!strcmp(op, "xpath")) xpath(c, t, p);
    else if (!strcmp(op, "unlink")) {
        if (!movable(p) && !attr) { invalid(c); return; }
        xmlUnlinkNode(p);
        one(c, t, p);
    } else if (!strcmp(op, "rename")) {
        const char *name = field(c);
        if (c->bad || !(element(p) || attr) || !valid_name(name)) { invalid(c); return; }
        xmlNodeSetName(p, BAD_CAST name);
        one(c, t, p);
    } else if (!strcmp(op, "text")) {
        const char *s = field(c);
        if (c->bad || !set_text(t, p, s)) { invalid(c); return; }
        one(c, t, p);
    } else if (!strcmp(op, "append") || !strcmp(op, "before") ||
               !strcmp(op, "after") || !strcmp(op, "replace")) attach(c, t, src, p, op);
    else if (!strcmp(op, "compare")) {
        xmlNode *other = lookup(c, t);
        if (!other || c->bad) { invalid(c); return; }
        int result = xmlXPathCmpNodes(p, other);
        if (result == -2) text(c, NIL, NULL);
        else number(c, -result);
    } else unavailable(c);
}

__attribute__((visibility("default")))
void br_nokogiri_v1(uintptr_t *handle, uintptr_t source, const void *input, size_t size,
                    void *context, Reply send) {
    Tree *t = (Tree *)*handle;
    if (!send) {
        dispose(t);
        *handle = 0;
        return;
    }
    Call req = {input, size, context, send, 0};
    Call *c = &req;
    if (!size) {
        text(c, TEXT, "nokogiri/1.19.8\t" LIBXML_VERSION_STRING "\t" LIBXML_DOTTED_VERSION);
        return;
    }
    if (size > MAX_BYTES) { invalid(c); return; }
    const char *op = field(c);
    if (c->bad) { invalid(c); return; }
    if (!strcmp(op, "open") || !strcmp(op, "parse")) {
        document(c, handle, !strcmp(op, "parse"));
        return;
    }
    if (!strcmp(op, "copy_doc")) {
        copy_document(c, handle, (Tree *)source);
        return;
    }
    if (!t) { invalid(c); return; }
    if (!strcmp(op, "copy_node")) copy_node(c, t, (Tree *)source);
    else if (!strcmp(op, "root")) one(c, t, xmlDocGetRootElement(t->doc));
    else if (!strcmp(op, "encoding")) text(c, TEXT, (const char *)t->doc->encoding);
    else if (!strcmp(op, "version")) text(c, TEXT, (const char *)t->doc->version);
    else if (!strcmp(op, "url")) text(c, TEXT, (const char *)t->doc->URL);
    else if (!strcmp(op, "subset")) one(c, t, (xmlNode *)t->doc->intSubset);
    else if (!strcmp(op, "create_subset")) create_subset(c, t);
    else if (!strcmp(op, "error")) text(c, TEXT, *t->error ? t->error : NULL);
    else if (!strcmp(op, "error_line")) number(c, t->line);
    else if (!strcmp(op, "error_column")) number(c, t->column);
    else if (!strcmp(op, "error_code")) number(c, t->code);
    else if (!strcmp(op, "error_level")) number(c, t->level);
    else if (!strcmp(op, "create")) create(c, t);
    else node_call(c, t, (Tree *)source, op);
}
