// The optional Linux sqlite3 adapter. Link the CLI without SQLite headers
// or a dependency on SQLite at startup. Only the native host can call this.
#include <dlfcn.h>
#include <limits.h>
#include <pthread.h>
#include <stdint.h>
#include <string.h>

typedef struct sqlite3 DB;
typedef struct sqlite3_stmt Stmt;
typedef void (*Destructor)(void *);
#define TRANSIENT ((Destructor)-1)

// Public SQLite 3 ABI. Keep optional entry points out of this required list.
#define FUNCTIONS(F) \
    F(libversion, const char *, void) \
    F(libversion_number, int, void) \
    F(threadsafe, int, void) \
    F(open_v2, int, const char *, DB **, int, const char *) \
    F(close_v2, int, DB *) \
    F(db_config, int, DB *, int, ...) \
    F(db_filename, const char *, DB *, const char *) \
    F(extended_result_codes, int, DB *, int) \
    F(busy_timeout, int, DB *, int) \
    F(complete, int, const char *) \
    F(changes, int, DB *) \
    F(total_changes, int, DB *) \
    F(last_insert_rowid, long long, DB *) \
    F(get_autocommit, int, DB *) \
    F(interrupt, void, DB *) \
    F(errcode, int, DB *) \
    F(errmsg, const char *, DB *) \
    F(errstr, const char *, int) \
    F(prepare_v2, int, DB *, const char *, int, Stmt **, const char **) \
    F(db_handle, DB *, Stmt *) \
    F(sql, const char *, Stmt *) \
    F(expanded_sql, char *, Stmt *) \
    F(free, void, void *) \
    F(finalize, int, Stmt *) \
    F(reset, int, Stmt *) \
    F(step, int, Stmt *) \
    F(bind_parameter_count, int, Stmt *) \
    F(bind_parameter_index, int, Stmt *, const char *) \
    F(bind_int64, int, Stmt *, int, long long) \
    F(bind_double, int, Stmt *, int, double) \
    F(bind_text, int, Stmt *, int, const char *, int, Destructor) \
    F(bind_blob, int, Stmt *, int, const void *, int, Destructor) \
    F(bind_null, int, Stmt *, int) \
    F(clear_bindings, int, Stmt *) \
    F(column_count, int, Stmt *) \
    F(data_count, int, Stmt *) \
    F(column_name, const char *, Stmt *, int) \
    F(column_decltype, const char *, Stmt *, int) \
    F(column_type, int, Stmt *, int) \
    F(column_bytes, int, Stmt *, int) \
    F(column_blob, const void *, Stmt *, int) \
    F(column_text, const unsigned char *, Stmt *, int) \
    F(column_int64, long long, Stmt *, int) \
    F(column_double, double, Stmt *, int) \
    F(stmt_status, int, Stmt *, int, int)

#define DECLARE(name, result, ...) result (*name)(__VA_ARGS__);
static struct {
    FUNCTIONS(DECLARE)
    int (*error_offset)(DB *);
    const char *(*column_database_name)(Stmt *, int);
    int ready;
} api;
static pthread_once_t once = PTHREAD_ONCE_INIT;

static void load_sqlite(void) {
    void *lib = dlopen("libsqlite3.so.0", RTLD_NOW | RTLD_LOCAL);
    if (!lib) return;
#define RESOLVE(name, ...) \
    if (!(api.name = dlsym(lib, "sqlite3_" #name))) { dlclose(lib); return; }
    FUNCTIONS(RESOLVE)
    api.error_offset = dlsym(lib, "sqlite3_error_offset");
    api.column_database_name = dlsym(lib, "sqlite3_column_database_name");
    api.ready = 1;
}

// Matches SqlRequest and SqlResult in sqlite_host.blood. No VM objects or
// callbacks cross this boundary. Values use SQLite's own storage class IDs.
enum { DB_HANDLE = 1, STMT_HANDLE = 2 };
enum { INTEGER = 1, FLOAT, TEXT, BLOB, SQL_NULL };
enum { OK = 0, ERROR = 1, NOMEM = 7, MISUSE = 21, RANGE = 25, ROW = 100, DONE = 101 };
typedef struct {
    uint64_t handle;
    int64_t integer;
    double number;
    int32_t resource, type, index;
} Request;
typedef struct {
    uint64_t handle;
    int64_t integer;
    double number;
    const void *data;
    uint64_t size;
    int32_t type, status, offset, owned;
} Result;

static void string_result(Result *r, const char *text) {
    if (!text) return;
    r->type = TEXT;
    r->data = text;
    r->size = strlen(text);
}

static void error_result(Result *r, DB *db, int code) {
    r->status = code;
    r->offset = db && api.error_offset ? api.error_offset(db) : -1;
    string_result(r, db && (api.errcode(db) & 255) == (code & 255)
        ? api.errmsg(db) : api.errstr(code));
}

static void int_result(Result *r, int64_t value) {
    r->type = INTEGER;
    r->integer = value;
}

static int read_column(Stmt *st, int i, Result *r) {
    // sqlite3_column_* requires a current row, even for an in-range index.
    if (i < 0 || i >= api.data_count(st)) return RANGE;
    r->type = api.column_type(st, i);
    switch (r->type) {
    case INTEGER: r->integer = api.column_int64(st, i); break;
    case FLOAT: r->number = api.column_double(st, i); break;
    case BLOB:
    case TEXT:
        r->data = r->type == BLOB ? api.column_blob(st, i) : api.column_text(st, i);
        if (!r->data && api.errcode(api.db_handle(st)) == NOMEM) return NOMEM;
        r->size = api.column_bytes(st, i);
        break;
    }
    return OK;
}

static int bind_value(Stmt *st, const Request *q, const char *data, int size) {
    int i = q->index;
    switch (q->type) {
    case INTEGER: return api.bind_int64(st, i, q->integer);
    case FLOAT: return api.bind_double(st, i, q->number);
    case TEXT: return api.bind_text(st, i, data, size, TRANSIENT);
    case BLOB: return api.bind_blob(st, i, data, size, TRANSIENT);
    case SQL_NULL: return api.bind_null(st, i);
    default: return MISUSE;
    }
}
#define OP(name) (strcmp(op, name) == 0)
static int connection(DB *db, const char *op, const Request *q, const char *data, int size, Result *r) {
    if (OP("prepare")) {
        Stmt *st = NULL;
        const char *tail = data;
        int rc = api.prepare_v2(db, data, size, &st, &tail);
        if (rc != OK) return rc;
        r->handle = (uintptr_t)st;
        int_result(r, tail - data);
    } else if (OP("changes")) int_result(r, api.changes(db));
    else if (OP("total_changes")) int_result(r, api.total_changes(db));
    else if (OP("last_insert_row_id")) int_result(r, api.last_insert_rowid(db));
    else if (OP("transaction_active")) int_result(r, !api.get_autocommit(db));
    else if (OP("errmsg")) string_result(r, api.errmsg(db));
    else if (OP("errcode")) int_result(r, api.errcode(db));
    else if (OP("db_filename")) string_result(r, api.db_filename(db, data));
    else if (OP("complete")) int_result(r, api.complete(data));
    else if (OP("interrupt")) api.interrupt(db);
    else if (OP("busy_timeout")) return api.busy_timeout(db, q->index);
    else if (OP("extended_result_codes")) return api.extended_result_codes(db, q->index);
    else if (OP("strict")) {
        // SQLITE_DBCONFIG_DQS_DML and SQLITE_DBCONFIG_DQS_DDL
        int rc = api.db_config(db, 1013, 0, (int *)NULL);
        return rc == OK ? api.db_config(db, 1014, 0, (int *)NULL) : rc;
    } else return MISUSE;
    return OK;
}

static int statement(Stmt *st, const char *op, const Request *q, const char *data, int size, Result *r) {
    int i = q->index;
    if (OP("step") || OP("text_step")) {
        int rc = api.step(st);
        if (rc == ROW) int_result(r, api.column_count(st));
        else if (rc != DONE) {
            api.reset(st);
            return rc;
        }
    } else if (OP("column")) return read_column(st, i, r);
    else if (OP("column_text")) {
        // sqlite3_exec yields NUL-terminated strings for non-NULL columns.
        if (i < 0 || i >= api.data_count(st)) return RANGE;
        if (api.column_type(st, i) != SQL_NULL) {
            const unsigned char *text = api.column_text(st, i);
            if (!text) return NOMEM;
            r->type = BLOB;
            r->data = text;
            r->size = strlen((const char *)text);
        }
    } else if (OP("reset")) api.reset(st);
    else if (OP("bind")) return bind_value(st, q, data, size);
    else if (OP("clear_bindings")) return api.clear_bindings(st);
    else if (OP("bind_parameter_index")) int_result(r, api.bind_parameter_index(st, data));
    else if (OP("bind_parameter_count")) int_result(r, api.bind_parameter_count(st));
    else if (OP("column_count")) int_result(r, api.column_count(st));
    else if (OP("sql")) string_result(r, api.sql(st));
    else if (OP("expanded_sql")) {
        char *text = api.expanded_sql(st);
        string_result(r, text);
        r->owned = 1;
    } else if (OP("memused")) int_result(r, api.stmt_status(st, 99, 0));
    else {
        if (i < 0 || i >= api.column_count(st)) return OK;
        if (OP("column_name")) string_result(r, api.column_name(st, i));
        else if (OP("column_decltype")) string_result(r, api.column_decltype(st, i));
        else if (OP("database_name") && api.column_database_name)
            string_result(r, api.column_database_name(st, i));
        else return MISUSE;
    }
    return OK;
}

// Input has one extra NUL for filenames and parameter names. Text/blob binds
// and SQL use explicit byte lengths, including the zero-length case.
void br_sqlite(const Request *q, const char *name, size_t length,
               const char *data, size_t bytes, Result *r) {
    pthread_once(&once, load_sqlite);
    *r = (Result){.type = SQL_NULL, .offset = -1};
    if (!api.ready) { r->status = -1; return; }
    // Copy the bounded operation name on the stack. Avoid constructing
    // an arena with a guard page for every call and every single column.
    char op[32];
    if (!length || length >= sizeof op || memchr(name, 0, length)) {
        error_result(r, NULL, MISUSE);
        return;
    }
    memcpy(op, name, length);
    op[length] = 0;
    if (!bytes) { data = ""; bytes = 1; }
    if (bytes - 1 > INT_MAX || data[bytes - 1] != 0) {
        error_result(r, NULL, MISUSE);
        return;
    }
    int size = (int)(bytes - 1);
    DB *db = NULL;
    int rc = OK;
    if (q->resource == DB_HANDLE && q->handle) {
        db = (DB *)(uintptr_t)q->handle;
        rc = connection(db, op, q, data, size, r);
    } else if (q->resource == STMT_HANDLE && q->handle) {
        Stmt *st = (Stmt *)(uintptr_t)q->handle;
        db = api.db_handle(st);
        rc = statement(st, op, q, data, size, r);
    } else if (OP("open")) {
        DB *opened = NULL;
        rc = api.open_v2(data, &opened, q->index, NULL);
        if (rc == OK) r->handle = (uintptr_t)opened;
        else if (opened) api.close_v2(opened);
    } else if (OP("version")) string_result(r, api.libversion());
    else if (OP("libversion")) int_result(r, api.libversion_number());
    else if (OP("threadsafe")) int_result(r, api.threadsafe());
    else rc = MISUSE;
    if (rc != OK) error_result(r, db, rc);
}

// Called immediately, before advancing a statement or entering Ruby again.
void br_sqlite_copy(const Result *r, void *dest, size_t size) {
    if (size && size == r->size && r->data) memcpy(dest, r->data, size);
    if (r->owned) api.free((void *)r->data);
}

void br_sqlite_drop(uint64_t handle, int32_t resource) {
    if (resource == DB_HANDLE) api.close_v2((DB *)(uintptr_t)handle);
    if (resource == STMT_HANDLE) api.finalize((Stmt *)(uintptr_t)handle);
}
