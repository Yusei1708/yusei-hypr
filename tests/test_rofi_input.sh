#!/usr/bin/env bash
# ==============================================================================
# yusei-hypr: Rofi Native Wayland Input & Zero-IM-Switch Regression Test Suite
# ==============================================================================
# - Verifies bin/rofi exists, is executable, passes bash -n, and never switches IM
# - Verifies lib/rofi-no-text-input.c builds cleanly (-Wall -Wextra -Werror)
# - Verifies hyprland.lua (luac -p), lua/*.lua, legacy confs, & keybinds_parser.py
# - Verifies config/fcitx5/{config,profile,conf/unikey.conf} keep ShareInputState=All
#   & AltTriggerKeys= (no cross-window or Shift_L auto-flip)
# - Tests bin/rofi with isolated mock real-rofi & fcitx5-remote binaries:
#   * CLI introspection passthrough (-dump-config, -V, -h, -e) skips LD_PRELOAD
#   * Interactive invocations inject librofi-no-text-input.so cleanly
#   * Zero calls to fcitx5-remote (zero US <-> VN switching)
#   * dmenu pipeline stdin/stdout & exit code fidelity (1, 10)
# - Tests compiled librofi-no-text-input.so via C harness:
#   * Filters zwp_text_input_manager_v3 for rofi while forwarding other globals
#   * Strips librofi-no-text-input.so from LD_PRELOAD for child processes
#   * Passes zwp_text_input_manager_v3 through for non-rofi processes
# ==============================================================================

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"

BLUE='\033[0;34m'
GREEN='\033[0;32m'
RED='\033[0;31m'
BOLD='\033[1m'
NC='\033[0m'

ROFI_WRAPPER="$REPO_ROOT/bin/rofi"
ROFI_SHIM_C="$REPO_ROOT/lib/rofi-no-text-input.c"
HYPRLAND_LUA="$REPO_ROOT/config/hypr/hyprland.lua"
HYPR_LUA_DIR="$REPO_ROOT/config/hypr/lua"
KEYBINDS_CONF="$REPO_ROOT/config/hypr/legacy/keybinds.conf"
RULES_CONF="$REPO_ROOT/config/hypr/legacy/rules.conf"
STARTUP_APPS="$REPO_ROOT/config/hypr/UserConfigs/Startup_Apps.conf"
PARSER_PY="$REPO_ROOT/config/hypr/scripts/keybinds_parser.py"
FCITX_CONFIG="$REPO_ROOT/config/fcitx5/config"
FCITX_PROFILE="$REPO_ROOT/config/fcitx5/profile"
FCITX_UNIKEY="$REPO_ROOT/config/fcitx5/conf/unikey.conf"

TMP_ROOT="$(mktemp -d -t yusei_rofi_test_XXXXXX)"
trap 'rm -rf "$TMP_ROOT"' EXIT

TOTAL_TESTS=12
echo -e "${BLUE}${BOLD}:: [Test Suite] Rofi Native Input & Zero-IM-Switch Stability${NC}"
echo "1..${TOTAL_TESTS}"

TEST_INDEX=0
PASSED=0
FAILED=0
FAILED_LIST=()

assert_check() {
    local description="$1"
    local condition_cmd="$2"
    TEST_INDEX=$((TEST_INDEX + 1))

    if eval "$condition_cmd"; then
        echo "ok ${TEST_INDEX} - ${description}"
        PASSED=$((PASSED + 1))
    else
        echo "not ok ${TEST_INDEX} - ${description} # FAIL"
        FAILED=$((FAILED + 1))
        FAILED_LIST+=("${description}")
    fi
}

# Build sandboxed shim library & dummy valid preload .so for clean ld.so tests
SHIM_SO="$TMP_ROOT/librofi-no-text-input.so"
DUMMY_OTHER_SO="$TMP_ROOT/dummy_other.so"
BUILD_LOG="$TMP_ROOT/shim_build.log"
SHIM_BUILT=0
if command -v gcc >/dev/null 2>&1 && [[ -f "$ROFI_SHIM_C" ]]; then
    if gcc -shared -fPIC -O2 -Wall -Wextra -Werror "$ROFI_SHIM_C" -o "$SHIM_SO" -ldl >"$BUILD_LOG" 2>&1; then
        printf 'void yusei_dummy_sym(void) {}\n' | gcc -shared -fPIC -x c - -o "$DUMMY_OTHER_SO" 2>/dev/null || true
        SHIM_BUILT=1
    fi
fi

# Isolated mocks for bin/rofi
MOCK_BIN="$TMP_ROOT/bin"
mkdir -p "$MOCK_BIN"

cat <<'EOF' > "$MOCK_BIN/real-rofi"
#!/usr/bin/env bash
set -euo pipefail
{
    printf 'ROFI_START args=%s PRELOAD=%s\n' "$*" "${LD_PRELOAD:-}"
} >> "${MOCK_LOG:?}"
if [[ "${MOCK_READ_STDIN:-0}" == "1" ]]; then
    while IFS= read -r line; do
        printf 'STDIN:%s\n' "$line" >> "$MOCK_LOG"
    done
    printf '%s\n' "${MOCK_STDOUT:-selected_item}"
fi
exit "${MOCK_EXIT:-0}"
EOF

cat <<'EOF' > "$MOCK_BIN/fcitx5-remote"
#!/usr/bin/env bash
printf 'FCITX_CALLED %s\n' "$*" >> "${MOCK_LOG:?}"
exit 0
EOF

chmod +x "$MOCK_BIN/real-rofi" "$MOCK_BIN/fcitx5-remote"

# 1. Wrapper check (zero fcitx5-remote / busctl toggling)
assert_check "bin/rofi exists, is executable, passes bash -n, and never calls fcitx5-remote or busctl" \
    "[ -f '$ROFI_WRAPPER' ] && [ -x '$ROFI_WRAPPER' ] && bash -n '$ROFI_WRAPPER' && ! grep -qE 'fcitx5-remote|busctl' '$ROFI_WRAPPER'"

# 2. C shim build check
assert_check "lib/rofi-no-text-input.c builds cleanly (-Wall -Wextra -Werror) without linking libwayland-client" \
    "[ '$SHIM_BUILT' -eq 1 ] && ! ldd '$SHIM_SO' 2>/dev/null | grep -q 'libwayland-client'"

# 3. Hyprland Lua config check
check_lua_rofi_config() {
    if command -v luac >/dev/null 2>&1; then
        luac -p "$HYPRLAND_LUA" "$HYPR_LUA_DIR"/*.lua
    fi
    grep -q 'C.rofiMenu    = "pkill -x rofi || rofi -show drun' "$HYPR_LUA_DIR/helpers.lua"
    grep -q 'current_path:sub(1, #local_bin + 1)' "$HYPR_LUA_DIR/env.lua"
    grep -q 'bindCommand(mainMod .. " + D", rofiMenu, { release = true })' "$HYPR_LUA_DIR/keybinds.lua"
    grep -q 'bindCommand(mainMod .. " + CTRL + S", "rofi -show window", { release = true })' "$HYPR_LUA_DIR/keybinds.lua"
    grep -q '    "rofi",' "$HYPR_LUA_DIR/rules.lua"
    ! grep -qE 'layer_rule\(.*namespace\s*=\s*"rofi".*no_anim\s*=\s*true' "$HYPR_LUA_DIR/rules.lua"
}

assert_check "hyprland.lua and lua/*.lua pass luac -p and configure release binds, PATH prefix, and rofi layer rules" \
    "check_lua_rofi_config"

# 4. Legacy conf & Startup_Apps check
check_conf_files() {
    grep -qE '^binddr = \$mainMod, D, app launcher, exec, pkill -x rofi \|\| rofi ' "$KEYBINDS_CONF"
    grep -qE '^binddr = \$mainMod CTRL, S, window switcher, exec, rofi -show window' "$KEYBINDS_CONF"
    grep -q '^layerrule = match:namespace rofi, ignore_alpha 0.5' "$RULES_CONF"
    ! grep -q '^layerrule = match:namespace rofi, no_anim on' "$RULES_CONF"
    ! grep -qE '^[[:space:]]*exec-once[[:space:]]*=[[:space:]]*fcitx5' "$STARTUP_APPS"
    [ ! -d "$REPO_ROOT/config/hypr/configs" ]
}

assert_check "legacy/keybinds.conf, legacy/rules.conf, and Startup_Apps.conf match stability policy (no legacy configs/)" \
    "check_conf_files"

# 5. Fcitx5 defaults prevent auto US <-> VN switching
check_fcitx5_defaults() {
    [ -f "$FCITX_CONFIG" ] && \
    grep -qx 'ShareInputState=All' "$FCITX_CONFIG" && \
    grep -qx 'resetStateWhenFocusIn=No' "$FCITX_CONFIG" && \
    grep -qx 'AltTriggerKeys=' "$FCITX_CONFIG" && \
    [ -f "$FCITX_PROFILE" ] && \
    awk '/^\[Groups\/0\/Items\/0\]/{in0=1;next}/^\[/{in0=0}in0&&/^Name=keyboard-us$/{ok=1}END{exit ok?0:1}' "$FCITX_PROFILE" && \
    [ -f "$FCITX_UNIKEY" ] && \
    grep -qx 'ModifySurroundingText=True' "$FCITX_UNIKEY"
}

assert_check "config/fcitx5/{config,profile,conf/unikey.conf} set ShareInputState=All, AltTriggerKeys=, Items/0=keyboard-us, ModifySurroundingText=True" \
    "check_fcitx5_defaults"

# 6. keybinds_parser.py compatibility
check_parser_compat() {
    if ! command -v python3 >/dev/null 2>&1; then
        return 0
    fi
    python3 - "$PARSER_PY" "$HYPRLAND_LUA" "$KEYBINDS_CONF" <<'PY'
import importlib.util
import sys

parser_path, lua_path, conf_path = sys.argv[1:4]
spec = importlib.util.spec_from_file_location("kp", parser_path)
kp = importlib.util.module_from_spec(spec)
spec.loader.exec_module(kp)

lua_binds, _ = kp.parse_files([lua_path])
assert any("SUPER, D" in b and "exec, pkill -x rofi" in b for b in lua_binds), lua_binds[:5]
lua_fmt = kp.format_for_rofi(lua_binds)
assert any("SUPER+D" in item and "pkill -x rofi" in item for item in lua_fmt), lua_fmt[:5]

conf_binds, _ = kp.parse_files([conf_path])
conf_fmt = kp.format_for_rofi(conf_binds)
assert any("SUPER+D" in item and "app launcher" in item for item in conf_fmt), conf_fmt[:5]
PY
}

assert_check "keybinds_parser.py parses modular hyprland.lua and legacy/keybinds.conf cleanly including SUPER+D" \
    "check_parser_compat"

# 7. CLI introspection flags skip LD_PRELOAD & fcitx5-remote
test_passthrough() {
    local d="$TMP_ROOT/t7"
    mkdir -p "$d"
    : > "$d/log"

    for flag in "-dump-config" "-V" "-h"; do
        ROFI_REAL_BIN="$MOCK_BIN/real-rofi" \
        ROFI_NO_TEXT_INPUT_LIB="$SHIM_SO" \
        MOCK_LOG="$d/log" \
        PATH="$MOCK_BIN:$PATH" \
            "$ROFI_WRAPPER" "$flag" >/dev/null
    done

    ROFI_REAL_BIN="$MOCK_BIN/real-rofi" \
    ROFI_NO_TEXT_INPUT_LIB="$SHIM_SO" \
    MOCK_LOG="$d/log" \
    PATH="$MOCK_BIN:$PATH" \
        "$ROFI_WRAPPER" -e "msg" >/dev/null

    ! grep -q 'FCITX_CALLED' "$d/log" && \
    ! grep -q 'librofi-no-text-input.so' "$d/log" && \
    grep -q 'ROFI_START args=-dump-config' "$d/log" && \
    grep -q 'ROFI_START args=-V' "$d/log" && \
    grep -q 'ROFI_START args=-h' "$d/log" && \
    grep -q 'ROFI_START args=-e msg' "$d/log"
}

assert_check "CLI introspection flags (-dump-config, -V, -h, -e) pass through without LD_PRELOAD or fcitx5 calls" \
    "test_passthrough"

# 8. Interactive run injects LD_PRELOAD without duplicating or calling fcitx5-remote
test_interactive_preload() {
    local d="$TMP_ROOT/t8"
    mkdir -p "$d"
    : > "$d/log"

    ROFI_REAL_BIN="$MOCK_BIN/real-rofi" \
    ROFI_NO_TEXT_INPUT_LIB="$SHIM_SO" \
    MOCK_LOG="$d/log" \
    PATH="$MOCK_BIN:$PATH" \
        "$ROFI_WRAPPER" -show drun >/dev/null

    ROFI_REAL_BIN="$MOCK_BIN/real-rofi" \
    ROFI_NO_TEXT_INPUT_LIB="$SHIM_SO" \
    LD_PRELOAD="$DUMMY_OTHER_SO" \
    MOCK_LOG="$d/log" \
    PATH="$MOCK_BIN:$PATH" \
        "$ROFI_WRAPPER" -show drun >/dev/null

    ROFI_REAL_BIN="$MOCK_BIN/real-rofi" \
    ROFI_NO_TEXT_INPUT_LIB="$SHIM_SO" \
    LD_PRELOAD="$SHIM_SO:$DUMMY_OTHER_SO" \
    MOCK_LOG="$d/log" \
    PATH="$MOCK_BIN:$PATH" \
        "$ROFI_WRAPPER" -show window >/dev/null

    ! grep -q 'FCITX_CALLED' "$d/log" && \
    grep -q "PRELOAD=${SHIM_SO}$" "$d/log" && \
    grep -q "PRELOAD=${SHIM_SO}:${DUMMY_OTHER_SO}$" "$d/log" && \
    [ "$(grep -c "PRELOAD=${SHIM_SO}:${DUMMY_OTHER_SO}$" "$d/log")" -eq 2 ]
}

assert_check "Interactive runs inject librofi-no-text-input.so cleanly, preserve existing LD_PRELOAD without duplicates, and never call fcitx5-remote" \
    "test_interactive_preload"

# 9. dmenu stdin/stdout & exit code fidelity (1, 10)
test_dmenu_and_exit_codes() {
    local d="$TMP_ROOT/t9"
    mkdir -p "$d"
    : > "$d/log"

    local out
    out="$(printf 'alpha\nbeta\ngamma\n' | \
        ROFI_REAL_BIN="$MOCK_BIN/real-rofi" \
        ROFI_NO_TEXT_INPUT_LIB="$SHIM_SO" \
        MOCK_LOG="$d/log" \
        MOCK_READ_STDIN=1 \
        MOCK_STDOUT="beta" \
        PATH="$MOCK_BIN:$PATH" \
        "$ROFI_WRAPPER" -dmenu -i)"

    set +e
    ROFI_REAL_BIN="$MOCK_BIN/real-rofi" ROFI_NO_TEXT_INPUT_LIB="$SHIM_SO" MOCK_LOG="$d/log" MOCK_EXIT=10 PATH="$MOCK_BIN:$PATH" "$ROFI_WRAPPER" -dmenu >/dev/null
    local rc10=$?
    ROFI_REAL_BIN="$MOCK_BIN/real-rofi" ROFI_NO_TEXT_INPUT_LIB="$SHIM_SO" MOCK_LOG="$d/log" MOCK_EXIT=1 PATH="$MOCK_BIN:$PATH" "$ROFI_WRAPPER" -dmenu >/dev/null
    local rc1=$?
    set -e

    [ "$out" = "beta" ] && [ "$rc10" -eq 10 ] && [ "$rc1" -eq 1 ] && \
    grep -q 'STDIN:alpha' "$d/log" && grep -q 'STDIN:beta' "$d/log" && grep -q 'STDIN:gamma' "$d/log" && \
    ! grep -q 'FCITX_CALLED' "$d/log"
}

assert_check "dmenu pipe preserves stdin/stdout and exit codes (1, 10) with zero fcitx5 calls" \
    "test_dmenu_and_exit_codes"

# 10-12: Compiled C harness verifying wl_registry filtering, LD_PRELOAD sanitization, and process isolation
HARNESS_DIR="$TMP_ROOT/harness"
mkdir -p "$HARNESS_DIR"
cat <<'EOF' > "$HARNESS_DIR/mock_wl.c"
#include <stdint.h>
#include <stddef.h>

struct wl_proxy {
    const char *cls;
    void (**impl)(void);
    void *data;
};

int wl_proxy_add_listener(struct wl_proxy *proxy, void (**implementation)(void), void *data) {
    proxy->impl = implementation;
    proxy->data = data;
    return 0;
}

const char *wl_proxy_get_class(struct wl_proxy *proxy) {
    return proxy ? proxy->cls : NULL;
}
EOF

cat <<'EOF' > "$HARNESS_DIR/wl_mock_harness.c"
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>

struct wl_proxy {
    const char *cls;
    void (**impl)(void);
    void *data;
};

extern int wl_proxy_add_listener(struct wl_proxy *proxy, void (**implementation)(void), void *data);

static void on_global(void *data, struct wl_proxy *reg, uint32_t name, const char *iface, uint32_t ver) {
    (void)data; (void)reg;
    printf("GLOBAL:%u:%s:%u\n", name, iface, ver);
}

static void on_remove(void *data, struct wl_proxy *reg, uint32_t name) {
    (void)data; (void)reg;
    printf("REMOVE:%u\n", name);
}

int main(void) {
    const char *env_preload = getenv("LD_PRELOAD");
    printf("ENV_PRELOAD=%s\n", env_preload ? env_preload : "<unset>");

    struct wl_proxy reg = { .cls = "wl_registry", .impl = NULL, .data = NULL };
    void (*reg_funcs[2])(void) = { (void (*)(void))on_global, (void (*)(void))on_remove };
    wl_proxy_add_listener(&reg, reg_funcs, NULL);

    typedef void (*global_fn)(void *, struct wl_proxy *, uint32_t, const char *, uint32_t);
    typedef void (*remove_fn)(void *, struct wl_proxy *, uint32_t);

    ((global_fn)reg.impl[0])(reg.data, &reg, 1, "wl_compositor", 6);
    ((global_fn)reg.impl[0])(reg.data, &reg, 2, "zwp_text_input_manager_v3", 1);
    ((global_fn)reg.impl[0])(reg.data, &reg, 3, "wl_seat", 9);
    ((global_fn)reg.impl[0])(reg.data, &reg, 4, "zwlr_layer_shell_v1", 4);
    ((remove_fn)reg.impl[1])(reg.data, &reg, 4);

    return 0;
}
EOF

HARNESS_ROFI="$HARNESS_DIR/rofi"
HARNESS_OTHER="$HARNESS_DIR/other_proc"
HARNESS_OK=0
if command -v gcc >/dev/null 2>&1; then
    if gcc -shared -fPIC -O2 -Wall -Wextra "$HARNESS_DIR/mock_wl.c" -o "$HARNESS_DIR/libmock_wl.so" 2>/dev/null && \
       gcc -O2 -Wall -Wextra "$HARNESS_DIR/wl_mock_harness.c" -L"$HARNESS_DIR" -lmock_wl "-Wl,-rpath,$HARNESS_DIR" -o "$HARNESS_ROFI" 2>/dev/null; then
        cp -f "$HARNESS_ROFI" "$HARNESS_OTHER"
        chmod +x "$HARNESS_ROFI" "$HARNESS_OTHER"
        HARNESS_OK=1
    fi
fi

test_c_shim_filters_rofi() {
    [ "$HARNESS_OK" -eq 1 ] && [ "$SHIM_BUILT" -eq 1 ] || return 1
    local out
    out="$(LD_PRELOAD="$SHIM_SO" "$HARNESS_ROFI")"
    grep -q '^GLOBAL:1:wl_compositor:6$' <<< "$out" && \
    grep -q '^GLOBAL:3:wl_seat:9$' <<< "$out" && \
    grep -q '^GLOBAL:4:zwlr_layer_shell_v1:4$' <<< "$out" && \
    grep -q '^REMOVE:4$' <<< "$out" && \
    ! grep -q 'zwp_text_input_manager_v3' <<< "$out"
}

assert_check "librofi-no-text-input.so drops zwp_text_input_manager_v3 for rofi while forwarding all other globals and removals" \
    "test_c_shim_filters_rofi"

test_c_shim_strips_child_preload() {
    [ "$HARNESS_OK" -eq 1 ] && [ "$SHIM_BUILT" -eq 1 ] || return 1
    local out_single out_multi
    out_single="$(LD_PRELOAD="$SHIM_SO" "$HARNESS_ROFI")"
    out_multi="$(LD_PRELOAD="$SHIM_SO:$DUMMY_OTHER_SO" "$HARNESS_ROFI")"

    grep -qx 'ENV_PRELOAD=<unset>' <<< "$out_single" && \
    grep -qx "ENV_PRELOAD=${DUMMY_OTHER_SO}" <<< "$out_multi"
}

assert_check "librofi-no-text-input.so strips itself from LD_PRELOAD at startup so child apps launched by Rofi keep full Fcitx5 IME" \
    "test_c_shim_strips_child_preload"

test_c_shim_ignores_other_procs() {
    [ "$HARNESS_OK" -eq 1 ] && [ "$SHIM_BUILT" -eq 1 ] || return 1
    local out
    out="$(LD_PRELOAD="$SHIM_SO" "$HARNESS_OTHER")"
    grep -q '^GLOBAL:2:zwp_text_input_manager_v3:1$' <<< "$out"
}

assert_check "librofi-no-text-input.so passes zwp_text_input_manager_v3 untouched for non-rofi processes" \
    "test_c_shim_ignores_other_procs"

echo ""
echo -e "${BOLD}Summary: ${GREEN}${PASSED} passed${NC}, ${RED}${FAILED} failed${NC} (total ${TOTAL_TESTS})"
if [[ $FAILED -gt 0 ]]; then
    printf 'Failed checks:\n'
    printf ' - %s\n' "${FAILED_LIST[@]}"
    exit 1
fi
