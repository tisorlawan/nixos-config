/* Emacs binding for libfff_c, the FFF file search library.
 *
 * Built by `mini-fff-install' against the upstream fff.h header and linked to
 * libfff_c.so, which sits next to this module (rpath $ORIGIN). */

#include <emacs-module.h>
#include <fff.h>

#include <stdbool.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>

int plugin_is_GPL_compatible;

static const uint64_t SCAN_TIMEOUT_MS = 10000;
static const uint32_t GREP_PAGE_LIMIT = 100;

/* One FFF index per project root. Each index is built on first use and kept
 * for the life of Emacs, so later searches in that project skip the scan. */
typedef struct Index {
    char *root;
    void *handle;
    struct Index *next;
} Index;

static Index *indexes;

static emacs_value nil(emacs_env *env) {
    return env->intern(env, "nil");
}

static emacs_value make_string(emacs_env *env, const char *text) {
    return env->make_string(env, text ? text : "", text ? (ptrdiff_t)strlen(text) : 0);
}

static emacs_value make_list(emacs_env *env, ptrdiff_t count, emacs_value *items) {
    return env->funcall(env, env->intern(env, "list"), count, items);
}

static emacs_value cons(emacs_env *env, emacs_value car, emacs_value cdr) {
    emacs_value pair[] = {car, cdr};
    return env->funcall(env, env->intern(env, "cons"), 2, pair);
}

static void signal_error(emacs_env *env, const char *message) {
    emacs_value data = make_string(env, message);
    env->non_local_exit_signal(env, env->intern(env, "error"), make_list(env, 1, &data));
}

/* Return a malloc'd copy of the Lisp string VALUE, or NULL after signaling. */
static char *copy_string(emacs_env *env, emacs_value value) {
    ptrdiff_t size = 0;

    if (!env->copy_string_contents(env, value, NULL, &size)) return NULL;

    char *text = malloc((size_t)size);

    if (!text) {
        signal_error(env, "FFF: out of memory");
        return NULL;
    }

    if (!env->copy_string_contents(env, value, text, &size)) {
        free(text);
        return NULL;
    }

    return text;
}

/* Free the RESULT envelope. On success, store its payload in *PAYLOAD (when
 * PAYLOAD is non-NULL) and return true. On failure, signal its error, or
 * FALLBACK when it has none, and return false. */
static bool finish(emacs_env *env, FffResult *result, const char *fallback, void **payload) {
    bool success = result && result->success;

    if (!success) signal_error(env, result && result->error ? result->error : fallback);

    if (success && payload) *payload = result->handle;

    if (result) fff_free_result(result);

    return success;
}

/* Return the FFF index for ROOT, building it on first use. */
static void *index_for(emacs_env *env, const char *root) {
    for (Index *index = indexes; index; index = index->next) {
        if (strcmp(index->root, root) == 0) return index->handle;
    }

    FffCreateOptions options = {
        .version = FFF_CREATE_OPTIONS_VERSION,
        .base_path = root,
        .enable_mmap_cache = true,
        .enable_content_indexing = true,
        .watch = true,
    };
    void *handle = NULL;

    if (!finish(env, fff_create_instance_with(&options), "FFF: could not create an index",
                &handle)) {
        return NULL;
    }

    /* A scan that times out still leaves a usable, partial index. */
    if (!finish(env, fff_wait_for_scan(handle, SCAN_TIMEOUT_MS), "FFF: scan failed", NULL)) {
        fff_destroy(handle);
        return NULL;
    }

    Index *index = malloc(sizeof *index);
    char *root_copy = strdup(root);

    if (!index || !root_copy) {
        free(index);
        free(root_copy);
        fff_destroy(handle);
        signal_error(env, "FFF: out of memory");
        return NULL;
    }

    *index = (Index){.root = root_copy, .handle = handle, .next = indexes};
    indexes = index;

    return handle;
}

/* Count the UTF-8 characters in the first BYTES bytes of TEXT. */
static intmax_t char_offset(const char *text, uint32_t bytes) {
    intmax_t chars = 0;

    for (uint32_t i = 0; i < bytes && text[i]; i++) {
        if (((unsigned char)text[i] & 0xC0) != 0x80) chars++;
    }

    return chars;
}

/* (mini-fff-module-search ROOT QUERY CURRENT-FILE) */
static emacs_value Fsearch(emacs_env *env, ptrdiff_t nargs, emacs_value *args, void *data) {
    (void)nargs;
    (void)data;

    char *root = copy_string(env, args[0]);
    char *query = root ? copy_string(env, args[1]) : NULL;
    char *current_file = query ? copy_string(env, args[2]) : NULL;
    emacs_value paths = nil(env);
    void *handle = current_file ? index_for(env, root) : NULL;
    FffSearchResult *result = NULL;

    if (handle
        && finish(env, fff_search(handle, query, current_file, 0, 0, 0, 0, 0),
                  "FFF: file search failed", (void **)&result)) {
        for (uint32_t i = result->count; i > 0; i--) {
            paths = cons(env, make_string(env, result->items[i - 1].relative_path), paths);
        }

        fff_free_search_result(result);
    }

    free(root);
    free(query);
    free(current_file);

    return paths;
}

/* Return MATCH as (PATH LINE TEXT RANGES), RANGES being (START . END) pairs
 * of character offsets into TEXT. */
static emacs_value grep_match(emacs_env *env, const FffGrepMatch *match) {
    emacs_value ranges = nil(env);

    for (uint32_t i = match->match_ranges_count; i > 0; i--) {
        FffMatchRange range = match->match_ranges[i - 1];
        emacs_value start = env->make_integer(env, char_offset(match->line_content, range.start));
        emacs_value end = env->make_integer(env, char_offset(match->line_content, range.end));

        ranges = cons(env, cons(env, start, end), ranges);
    }

    emacs_value fields[] = {
        make_string(env, match->relative_path),
        env->make_integer(env, (intmax_t)match->line_number),
        make_string(env, match->line_content),
        ranges,
    };

    return make_list(env, 4, fields);
}

/* (mini-fff-module-grep ROOT QUERY MODE) */
static emacs_value Fgrep(emacs_env *env, ptrdiff_t nargs, emacs_value *args, void *data) {
    (void)nargs;
    (void)data;

    intmax_t mode = env->extract_integer(env, args[2]);

    if (env->non_local_exit_check(env) != emacs_funcall_exit_return) return nil(env);

    if (mode < 0 || mode > 2) {
        signal_error(env, "FFF: grep mode must be 0 (plain), 1 (regex), or 2 (fuzzy)");
        return nil(env);
    }

    char *root = copy_string(env, args[0]);
    char *query = root ? copy_string(env, args[1]) : NULL;
    emacs_value matches = nil(env);
    void *handle = query ? index_for(env, root) : NULL;
    FffGrepResult *result = NULL;

    if (handle
        && finish(env,
                  fff_live_grep(handle, query, (uint8_t)mode, 0, 0, true, 0, GREP_PAGE_LIMIT, 0,
                                0, 0, false),
                  "FFF: grep failed", (void **)&result)) {
        for (uint32_t i = result->count; i > 0; i--) {
            matches = cons(env, grep_match(env, &result->items[i - 1]), matches);
        }

        fff_free_grep_result(result);
    }

    free(root);
    free(query);

    return matches;
}

static void define_function(emacs_env *env, const char *name, ptrdiff_t arity,
                            emacs_value (*function)(emacs_env *, ptrdiff_t, emacs_value *, void *),
                            const char *doc) {
    emacs_value args[] = {
        env->intern(env, name),
        env->make_function(env, arity, arity, function, doc, NULL),
    };

    env->funcall(env, env->intern(env, "defalias"), 2, args);
}

int emacs_module_init(struct emacs_runtime *runtime) {
    emacs_env *env = runtime->get_environment(runtime);

    define_function(env, "mini-fff-module-search", 3, Fsearch,
                    "Return project-relative paths in ROOT matching QUERY.\n\n"
                    "(fn ROOT QUERY CURRENT-FILE)");
    define_function(env, "mini-fff-module-grep", 3, Fgrep,
                    "Return (PATH LINE TEXT RANGES) matches for QUERY in ROOT.\n"
                    "MODE is 0 for plain text, 1 for regex, 2 for fuzzy.\n\n"
                    "(fn ROOT QUERY MODE)");

    emacs_value feature = env->intern(env, "mini-fff-module");

    env->funcall(env, env->intern(env, "provide"), 1, &feature);

    return 0;
}
