#!/usr/bin/env bash
# runs the rex launcher path and the rex picker library in a copy of the repo
# without tmux/, against a stand-in rex CLI

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"
# shellcheck source=tmux/scripts/tests/_test-helpers.sh
source "$SCRIPT_DIR/../../tmux/scripts/tests/_test-helpers.sh"

TEST_DIR=$(cd "$(mktemp -d)" && pwd -P)
trap 'rm -rf "$TEST_DIR"' EXIT
COPY="$TEST_DIR/repo"
mkdir -p "$COPY/scripts" "$COPY/themes" "$COPY/rex" "$TEST_DIR/bin" "$TEST_DIR/project" "$TEST_DIR/config/dotfiles/launchers"
/bin/cp -R "$REPO_ROOT/launchers" "$COPY/launchers"
/bin/cp -R "$REPO_ROOT/scripts/_lib" "$COPY/scripts/_lib"
/bin/cp "$REPO_ROOT/scripts/fzf-theme.sh" "$COPY/scripts/"
/bin/cp "$REPO_ROOT"/themes/*.sh "$REPO_ROOT"/themes/*.theme "$COPY/themes/"
/bin/cp -R "$REPO_ROOT/rex/bash" "$COPY/rex/bash"

cat >"$TEST_DIR/config/dotfiles/launchers/acme.toml" <<TOML
description = "acme"
session = "acme"
root = "$TEST_DIR/project"

[[window]]
name = "dev"
TOML

cat >"$TEST_DIR/bin/rex" <<'REX'
#!/usr/bin/env bash
printf '%s\n' "$*" >>"$REX_LOG"
case "$*" in
    "ls --json") printf '{"sessions":[]}\n' ;;
    *session.create*) printf '{"session_id":"s1","initial_windows":[{"window_id":"w1","block_ids":["b1"]}]}\n' ;;
    *list_clients*) printf '{"clients":[{"client_id":"app"}]}\n' ;;
    *) printf '{}\n' ;;
esac
REX
chmod +x "$TEST_DIR/bin/rex"

in_copy() {
    env -u TMUX -u DEV_ROOT -u PROJECTS_ROOT PATH="$TEST_DIR/bin:$PATH" REX_LOG="$TEST_DIR/rex.log" PICK_CLIENT=app \
        LAUNCHER_BACKEND=rex XDG_CONFIG_HOME="$TEST_DIR/config" XDG_DATA_HOME="$TEST_DIR/data" \
        XDG_CACHE_HOME="$TEST_DIR/cache" "$@"
}

section "Rex without tmux/"

if output=$(in_copy bash "$COPY/launchers/bin/launch.sh" acme 2>&1); then
    pass "launch.sh builds a launcher"
else
    fail "launch.sh should build a launcher (got: $output)"
fi
assert_equals "one session is created" "1" "$(grep -c 'session.create' "$TEST_DIR/rex.log" || true)"
assert_equals "the app is sent to it" "1" "$(grep -c 'client.perform.*"session_id":"s1"' "$TEST_DIR/rex.log" || true)"

if output=$(in_copy bash "$COPY/launchers/bin/list.sh" 2>&1) && [[ "$output" == *acme* ]]; then
    pass "list.sh lists launchers"
else
    fail "list.sh should list launchers (got: $output)"
fi

assert_equals "query.sh lists launchers as JSON" \
    '{"name":"acme","source":"user","session":"acme","instance":"","description":"acme"}' \
    "$(in_copy bash "$COPY/launchers/bin/query.sh" list | jq -c '.[] | select(.name == "acme") | del(.path, .problem)')"
in_copy bash "$COPY/launchers/bin/query.sh" launch btop >/dev/null 2>&1 || true
assert_equals "a launch puts its launcher first" "btop" \
    "$(in_copy bash "$COPY/launchers/bin/query.sh" list | jq -r '.[0].name')"

mkdir -p "$TEST_DIR/cache/zsh" "$TEST_DIR/projects/one"
printf "export DEV_ROOT='%s'\nexport PROJECT_DIRS='%s'\n" "$TEST_DIR" "$TEST_DIR/projects" >"$TEST_DIR/cache/zsh/project-env.sh"
assert_equals "query.sh lists the project folders and roots" "$TEST_DIR/projects/one DEV_ROOT" \
    "$(in_copy env -u PROJECT_DIRS bash "$COPY/launchers/bin/query.sh" folders |
        jq -r '"\(.folders[0]) \(.roots[0].name)"')"

for script in run capture picker save delete duplicate settings new new-dir prompt; do
    # the libraries a script sources, without running it
    sources=$(grep -E '^source ' "$COPY/launchers/bin/$script.sh" || true)
    # shellcheck disable=SC2016 # expanded by the inner bash
    if output=$(in_copy bash -c 'set -euo pipefail; SCRIPT_DIR="$1"; eval "$2"' _ \
        "$COPY/launchers/bin" "$sources" 2>&1); then
        pass "$script.sh finds its libraries"
    else
        fail "$script.sh should find its libraries (got: $output)"
    fi
done

# shellcheck disable=SC2016 # expanded by the inner bash
if output=$(in_copy bash -c 'set -euo pipefail; source "$1/_lib.sh"; declare -F show_visual_confirm show_notification' _ \
    "$COPY/rex/bash" 2>&1); then
    pass "rex/bash/_lib.sh loads"
else
    fail "rex/bash/_lib.sh should load (got: $output)"
fi

print_summary
[[ $FAIL -eq 0 ]]
