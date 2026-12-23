#!/usr/bin/env bash
# the rex config's logic, and what the switcher is allowed to load. two-servers.sh
# checks the pickers themselves, by hand

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REX_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
# shellcheck source=tmux/scripts/tests/_test-helpers.sh
source "$SCRIPT_DIR/../../tmux/scripts/tests/_test-helpers.sh"

section "the switcher stands alone"

outside=$(grep -rnoE 'require\("[^"]+"\)' "$REX_DIR/switcher" | grep -v 'require("switcher\.' || true)
assert_equals "it only loads its own modules" "" "$outside"
assert_equals "it names no other part of the dotfiles" "" \
    "$(grep -rnE '(scripts|launchers|tmux)/|\.config/rex' "$REX_DIR/switcher" || true)"

# the hub runs these outside a plugin, where rex.tui doesn't exist
assert_equals "nothing the hub loads draws" "" \
    "$(cd "$REX_DIR/switcher" && grep -nE '^[^-]*rex\.tui' hosts/hub.lua rows/*.lua constants.lua files.lua \
        recent.lua screens.lua server.lua || true)"

section "logic"

if ! command -v luajit >/dev/null 2>&1; then
    skip "luajit isn't installed"
elif ! results=$(luajit "$SCRIPT_DIR/logic.lua" "$REX_DIR" 2>&1); then
    fail "logic.lua stopped: $results"
else
    while IFS=$'\t' read -r result name; do
        if [[ "$result" == "ok" ]]; then
            pass "$name"
        else
            fail "$name"
        fi
    done <<<"$results"
fi

print_summary
[[ $FAIL -eq 0 ]]
