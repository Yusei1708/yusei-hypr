#define _GNU_SOURCE
#include <dlfcn.h>
#include <errno.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

struct wl_proxy;

typedef int (*wl_proxy_add_listener_fn)(struct wl_proxy *, void (**)(void), void *);
typedef const char *(*wl_proxy_get_class_fn)(struct wl_proxy *);

static wl_proxy_add_listener_fn real_wl_proxy_add_listener = NULL;
static wl_proxy_get_class_fn real_wl_proxy_get_class = NULL;

struct registry_wrap {
    void (*orig_global)(void *, struct wl_proxy *, uint32_t, const char *, uint32_t);
    void (*orig_remove)(void *, struct wl_proxy *, uint32_t);
    void *orig_data;
};

static const char *token_basename(const char *s) {
    const char *slash = strrchr(s, '/');
    return slash ? (slash + 1) : s;
}

static int is_rofi_process(void) {
    const char *force = getenv("ROFI_NO_TEXT_INPUT_FORCE");
    if (force && strcmp(force, "1") == 0) {
        return 1;
    }
    const char *name = program_invocation_short_name;
    if (name && *name) {
        const char *base = token_basename(name);
        if (strcmp(base, "rofi") == 0 ||
            strcmp(base, "real-rofi") == 0 ||
            strcmp(base, ".rofi-wrapped") == 0) {
            return 1;
        }
    }
    return 0;
}

static void resolve_wl_syms(void) {
    if (!real_wl_proxy_add_listener) {
        real_wl_proxy_add_listener =
            (wl_proxy_add_listener_fn)dlsym(RTLD_NEXT, "wl_proxy_add_listener");
    }
    if (!real_wl_proxy_get_class) {
        real_wl_proxy_get_class =
            (wl_proxy_get_class_fn)dlsym(RTLD_NEXT, "wl_proxy_get_class");
    }
}

static void sanitize_ld_preload(void) {
    const char *orig = getenv("LD_PRELOAD");
    if (!orig || !*orig) {
        return;
    }
    char *copy = strdup(orig);
    if (!copy) {
        return;
    }
    char *out = calloc(1, strlen(orig) + 1);
    if (!out) {
        free(copy);
        return;
    }

    int first = 1;
    char *saveptr = NULL;
    for (char *tok = strtok_r(copy, ": \t\n", &saveptr);
         tok != NULL;
         tok = strtok_r(NULL, ": \t\n", &saveptr)) {
        if (!*tok) {
            continue;
        }
        if (strcmp(token_basename(tok), "librofi-no-text-input.so") == 0) {
            continue;
        }
        if (!first) {
            strcat(out, ":");
        }
        strcat(out, tok);
        first = 0;
    }

    if (out[0] == '\0') {
        unsetenv("LD_PRELOAD");
    } else {
        setenv("LD_PRELOAD", out, 1);
    }

    free(out);
    free(copy);
}

__attribute__((constructor))
static void rofi_shim_init(void) {
    resolve_wl_syms();
    if (is_rofi_process()) {
        sanitize_ld_preload();
    }
}

static void wrapped_global(
    void *data,
    struct wl_proxy *registry,
    uint32_t name,
    const char *interface,
    uint32_t version
) {
    struct registry_wrap *w = (struct registry_wrap *)data;
    if (interface && strcmp(interface, "zwp_text_input_manager_v3") == 0) {
        return;
    }
    if (w && w->orig_global) {
        w->orig_global(w->orig_data, registry, name, interface, version);
    }
}

static void wrapped_remove(
    void *data,
    struct wl_proxy *registry,
    uint32_t name
) {
    struct registry_wrap *w = (struct registry_wrap *)data;
    if (w && w->orig_remove) {
        w->orig_remove(w->orig_data, registry, name);
    }
}

static void (*wrapped_registry_impl[2])(void) = {
    (void (*)(void))wrapped_global,
    (void (*)(void))wrapped_remove,
};

int wl_proxy_add_listener(
    struct wl_proxy *proxy,
    void (**implementation)(void),
    void *data
) {
    resolve_wl_syms();
    if (!real_wl_proxy_add_listener) {
        errno = ENOSYS;
        return -1;
    }

    if (is_rofi_process() && proxy && implementation && real_wl_proxy_get_class) {
        const char *cls = real_wl_proxy_get_class(proxy);
        if (cls && strcmp(cls, "wl_registry") == 0) {
            struct registry_wrap *wrap = calloc(1, sizeof(*wrap));
            if (wrap) {
                wrap->orig_global = (void (*)(void *, struct wl_proxy *, uint32_t, const char *, uint32_t))implementation[0];
                wrap->orig_remove = (void (*)(void *, struct wl_proxy *, uint32_t))implementation[1];
                wrap->orig_data = data;
                return real_wl_proxy_add_listener(proxy, wrapped_registry_impl, wrap);
            }
        }
    }

    return real_wl_proxy_add_listener(proxy, implementation, data);
}
