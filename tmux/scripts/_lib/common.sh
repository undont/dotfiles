#!/usr/bin/env bash
# common utilities for tmux scripts
# source this file: source "${BASH_SOURCE%/*}/_lib/common.sh"

[[ -n "${_TMUX_COMMON_SH_LOADED:-}" ]] && return 0
_TMUX_COMMON_SH_LOADED=1

# scripts set strict mode themselves

# shellcheck source=scripts/_lib/picker.sh
source "$(cd -P "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)/scripts/_lib/picker.sh"

require_tmux() {
    if ! command -v tmux &>/dev/null; then
        error "tmux is not installed"
        exit 1
    fi

    # TMUX_TEST_MODE=1 bypasses the inside-tmux requirement
    if [[ -z "${TMUX:-}" && "${TMUX_TEST_MODE:-0}" != "1" ]]; then
        error "Not running inside tmux"
        exit 1
    fi
}

# ═════════════════════════════════════════════════════════════════
# session validation
# ═════════════════════════════════════════════════════════════════

# session names are alphanumeric plus underscore and hyphen. dots are rejected
# because tmux uses '.' as a separator in target syntax.
# failures are reported via error(), so callers add no message of their own
validate_session_name() {
    local name="$1"

    if [[ -z "$name" ]]; then
        error "Session name cannot be empty"
        return 1
    fi

    if [[ ! "$name" =~ ^[a-zA-Z0-9_-]+$ ]]; then
        error "Invalid session name: '$name'. Use only letters, numbers, underscores, hyphens."
        return 1
    fi

    return 0
}

# check if a session exists (exact match, not prefix)
session_exists() {
    local session="$1"
    tmux list-sessions -F '#{session_name}' 2>/dev/null | grep -qxF "$session"
}

# bring a session into focus: switch-client inside tmux, attach outside
focus_session() {
    if [[ -n "${TMUX:-}" ]]; then
        tmux switch-client -t "$1"
    else
        tmux attach-session -t "$1"
    fi
}

get_window_count() {
    local session="$1"
    tmux list-windows -t "$session" 2>/dev/null | wc -l | tr -d ' '
}

is_last_session() {
    local count
    count=$(tmux list-sessions 2>/dev/null | wc -l | tr -d ' ')
    [[ "$count" -eq 1 ]]
}

# check whether a pane runs a command by inspecting its child processes: CLI
# tools run as children of the pane shell, so pane_current_command shows the
# runtime instead. suspended (Ctrl+Z) processes don't match
# usage: is_pane_running <pane_pid> <command_name> [-f]
#   -f  match against the full command line (default: exact process name)
is_pane_running() {
    local pane_pid="$1"
    local command_name="$2"
    local match_flag="-x"
    [[ "${3:-}" == "-f" ]] && match_flag="-f"

    local pid
    pid=$(pgrep -P "$pane_pid" "$match_flag" "$command_name" 2>/dev/null) || return 1
    # filter out stopped/suspended processes (state 'T')
    [[ "$(ps -o state= -p "$pid" 2>/dev/null)" != T* ]]
}

# ═════════════════════════════════════════════════════════════════
# cross-platform helpers
# ═════════════════════════════════════════════════════════════════

# clipboard_backend / clipboard_copy_cmd / clipboard_copy come from the shared
# lib, so tmux scripts and theme-switch resolve the same backend
# shellcheck source=scripts/_lib/clipboard.sh
source "$DOTFILES_ROOT/scripts/_lib/clipboard.sh"

# open a URL or file with the system handler (works on macOS and Linux)
# on macOS, the tmux user option `@browser-app` overrides the default browser:
# when set, URLs open via `open -a <app>` instead of the LaunchServices default
# set in ~/.config/tmux/local.conf, e.g.:  set -g @browser-app 'Arc'
open_url() {
    local url="$1"
    if [[ "$(uname)" == "Darwin" ]]; then
        local browser_app=""
        if command -v tmux &>/dev/null; then
            browser_app=$(tmux show-options -gv "@browser-app" 2>/dev/null || true)
        fi
        if [[ -n "$browser_app" ]]; then
            open -a "$browser_app" "$url"
        else
            open "$url"
        fi
    elif command -v xdg-open &>/dev/null; then
        xdg-open "$url" &>/dev/null &
    elif command -v wslview &>/dev/null; then
        wslview "$url"
    else
        error "No handler found to open URLs"
        return 1
    fi
}

# reverse lines (cross-platform replacement for macOS 'tail -r')
reverse_lines() {
    if command -v tac &>/dev/null; then
        tac
    else
        awk '{lines[NR]=$0} END {for(i=NR;i>=1;i--) print lines[i]}'
    fi
}

# return the platform-appropriate modifier key label
# usage: mod_key  ->  "Opt" on macOS, "Alt" on Linux
mod_key() {
    if [[ "$(uname)" == "Darwin" ]]; then
        printf 'Opt'
    else
        printf 'Alt'
    fi
}

# portable in-place sed (macOS BSD sed vs GNU sed)
# writes to a temp file first to prevent corruption on sed errors
# usage: sed_inplace 'sed-expression' file
sed_inplace() {
    local args=("$@")
    local file="${args[-1]}"
    local sed_args=("${args[@]:0:${#args[@]}-1}")
    local tmp
    tmp=$(mktemp "${file}.XXXXXX") || return 1
    # preserve the original file's permissions across the swap (mktemp
    # defaults to 600, which would silently drop e.g. an executable bit)
    cp -p "$file" "$tmp" 2>/dev/null
    if sed "${sed_args[@]}" "$file" >"$tmp"; then
        mv "$tmp" "$file"
    else
        rm -f "$tmp"
        return 1
    fi
}
