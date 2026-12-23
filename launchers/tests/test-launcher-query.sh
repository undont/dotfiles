#!/usr/bin/env bash
# bin/query.sh and bin/settings.sh --set, which rex's launcher runs

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=tmux/scripts/tests/_test-helpers.sh
source "$SCRIPT_DIR/../../tmux/scripts/tests/_test-helpers.sh"

TEST_DIR=$(cd "$(mktemp -d)" && pwd -P)
trap 'rm -rf "$TEST_DIR"' EXIT
LAUNCHERS="$TEST_DIR/.config/dotfiles/launchers"
mkdir -p "$LAUNCHERS" "$TEST_DIR/.cache/zsh" "$TEST_DIR/work place"

in_home() {
    env -u TMUX HOME="$TEST_DIR" XDG_CONFIG_HOME="$TEST_DIR/.config" XDG_DATA_HOME="$TEST_DIR/.local/share" \
        XDG_CACHE_HOME="$TEST_DIR/.cache" "$@"
}
query() { in_home bash "$SCRIPT_DIR/../bin/query.sh" "$@"; }
set_root() { in_home bash "$SCRIPT_DIR/../bin/settings.sh" --set "$@"; }
field() { yq -p toml ".$2 // \"\"" "$LAUNCHERS/$1.toml"; }

cat >"$LAUNCHERS/acme.toml" <<'TOML'
# notes
description = "Acme"
session = "acme"

[[window]]
name = "dev"
TOML

section "query.sh list"

assert_equals "a valid launcher has no problem" "null" "$(query list | jq -r '.[] | select(.name == "acme") | .problem')"
printf 'x = [' >"$LAUNCHERS/broken.toml"
printf 'description = "Bad"\n[[window]]\ncmd = 1\n' >"$LAUNCHERS/bad.toml"
assert_equals "a file that isn't TOML is still listed" "not valid TOML" \
    "$(query list | jq -r '.[] | select(.name == "broken") | .problem')"
assert_equals "a mistake is named" "window[1].cmd: not a string" \
    "$(query list | jq -r '.[] | select(.name == "bad") | .problem')"
assert_equals "the valid ones survive a broken file" "Acme" \
    "$(query list | jq -r '.[] | select(.name == "acme") | .description')"

section "query.sh new and copy"

assert_equals "new prints the file it made" "$LAUNCHERS/my-thing.toml" "$(query new "My Thing" "$TEST_DIR/a \"b\"")"
# shellcheck disable=SC2088 # as written in the file
assert_equals "it's valid, with the folder quoted" '~/a "b"' "$(field my-thing root)"
assert_equals "the starter file has no problems" "null" \
    "$(query list | jq -r '.[] | select(.name == "my-thing") | .problem')"
assert_failure "a taken name is refused" query new acme "$TEST_DIR"
assert_failure "so is a repo launcher's" query new dev "$TEST_DIR"
query copy acme acme-two >/dev/null
assert_equals "a copy gets its own session" "acme-two" "$(field acme-two session)"
assert_equals "and keeps the comments" "# notes" "$(head -1 "$LAUNCHERS/acme-two.toml")"
assert_equals "the original is unchanged" "acme" "$(field acme session)"

section "settings.sh --set"

printf '# mine\nexport DEV_ROOT="$HOME/old"\n' >"$TEST_DIR/.zshrc"
touch "$TEST_DIR/.cache/zsh/project-env.sh"
# shellcheck disable=SC2088 # settings.sh expands it
set_root DEV_ROOT "~/work place"
# shellcheck disable=SC2016 # the literal line
assert_equals "a folder under home is stored with \$HOME" 'export DEV_ROOT="$HOME/work place"' \
    "$(grep DEV_ROOT= "$TEST_DIR/.zshrc")"
if [[ ! -e "$TEST_DIR/.cache/zsh/project-env.sh" ]]; then
    pass "the cached values are dropped"
else
    fail "the cached values should be dropped"
fi
set_root PROJECTS_ROOT /opt
assert_equals "one elsewhere is stored as it is" 'export PROJECTS_ROOT="/opt"' "$(grep PROJECTS_ROOT= "$TEST_DIR/.zshrc")"
before=$(cat "$TEST_DIR/.zshrc")
# shellcheck disable=SC2016 # not to be expanded
assert_failure "a path the shell would expand is refused" set_root DEV_ROOT '/tmp/$(id)'
assert_failure "so is any other variable" set_root PATH /tmp
assert_equals "and neither touches the file" "$before" "$(cat "$TEST_DIR/.zshrc")"

print_summary
[[ $FAIL -eq 0 ]]
