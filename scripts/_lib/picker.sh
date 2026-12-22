#!/usr/bin/env bash
# helpers for the interactive scripts in tmux/, rex/ and launchers/: theme
# colours, messages, name checks and dialog boxes
# source this file: source "$DOTFILES_ROOT/scripts/_lib/picker.sh"

[[ -n "${_DOTFILES_PICKER_SH_LOADED:-}" ]] && return 0
_DOTFILES_PICKER_SH_LOADED=1

# scripts set strict mode themselves

# dotfiles root, from this file's physical location (symlinks resolved)
DOTFILES_ROOT="$(cd -P "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"

# shellcheck source=scripts/_lib/colours.sh
source "$DOTFILES_ROOT/scripts/_lib/colours.sh"

# convert hex colour (#RRGGBB) to ANSI truecolour foreground escape
# usage: local c; c=$(hex_fg "#ff0000"); printf "${c}text${NC}\n"
hex_fg() {
    printf '\033[38;2;%d;%d;%dm' "0x${1:1:2}" "0x${1:3:2}" "0x${1:5:2}"
}

# dim a hex colour by a percentage (0-100, where 100 = full brightness)
# usage: dimmed=$(hex_dim "#8be9fd" 65)
hex_dim() {
    local hex="$1" pct="${2:-65}"
    printf '#%02x%02x%02x' \
        "$((16#${hex:1:2} * pct / 100))" \
        "$((16#${hex:3:2} * pct / 100))" \
        "$((16#${hex:5:2} * pct / 100))"
}

# print the dotfiles ASCII art logo with a TMUX_ACCENT_CYAN to TMUX_ACCENT_PURPLE
# gradient. call load_fzf_theme first so the theme colours are set
# shellcheck disable=SC1003
print_dotfiles_logo() {
    local from="${TMUX_ACCENT_CYAN:-#8baf9e}"
    local to="${TMUX_ACCENT_PURPLE:-#38604a}"

    local r1=$((16#${from:1:2})) g1=$((16#${from:3:2})) b1=$((16#${from:5:2}))
    local r2=$((16#${to:1:2})) g2=$((16#${to:3:2})) b2=$((16#${to:5:2}))

    # logo lines (matching scripts/_lib/logo.txt)
    local lines=(
        '     _       _    __ _ _'
        '  __| | ___ | |_ / _(_) | ___  ___'
        ' / _` |/ _ \| __| |_| | |/ _ \/ __|'
        '| (_| | (_) | |_|  _| | |  __/\__ \'
        ' \__,_|\___/ \__|_| |_|_|\___||___/'
    )

    printf "\n"
    local i
    for i in 0 1 2 3 4; do
        local r=$((r1 + (r2 - r1) * i / 4))
        local g=$((g1 + (g2 - g1) * i / 4))
        local b=$((b1 + (b2 - b1) * i / 4))
        printf "\033[38;2;%d;%d;%dm%s${NC}\n" "$r" "$g" "$b" "${lines[$i]}"
    done
    printf "\n"
}

# launcher path constants
DOTFILES_LAUNCHERS="$DOTFILES_ROOT/launchers"
USER_LAUNCHERS="${XDG_CONFIG_HOME:-$HOME/.config}/dotfiles/launchers"
LAUNCHER_BACKUPS="${XDG_CACHE_HOME:-$HOME/.cache}/tmux/launcher-backups"
LAUNCHER_HISTORY="${XDG_DATA_HOME:-$HOME/.local/share}/dotfiles/launcher-history"

# wrapper for tmux command that respects test socket
# when TMUX_TEST_SOCKET is set, all tmux commands use that socket
# exported so subshells (e.g. pipefail-safety tests) inherit the isolation
tmux() {
    if [[ -n "${TMUX_TEST_SOCKET:-}" ]]; then
        command tmux -L "$TMUX_TEST_SOCKET" "$@"
    else
        command tmux "$@"
    fi
}
export -f tmux

# call before fzf so it uses the active theme
load_fzf_theme() {
    if [[ -f "$DOTFILES_ROOT/scripts/fzf-theme.sh" ]]; then
        # shellcheck disable=SC1091
        source "$DOTFILES_ROOT/scripts/fzf-theme.sh"
    fi
}

error() {
    printf "${RED}Error:${NC} %s\n" "$1" >&2
}

warn() {
    printf "${YELLOW}Warning:${NC} %s\n" "$1" >&2
}

info() {
    printf "${CYAN}%s${NC}\n" "$1"
}

success() {
    printf "${GREEN}%s${NC}\n" "$1"
}

# show error via tmux display-message (visible after popup closes)
# use this for errors in popup/fzf contexts instead of error()
# falls back to stderr when running outside tmux
show_error() {
    if [[ -n "${TMUX:-}" ]]; then
        tmux display-message "Error: $1"
    else
        error "$1"
    fi
}

require_fzf() {
    if ! command -v fzf &>/dev/null; then
        error "fzf is not installed (required for this picker)"
        exit 1
    fi
}

# sanitise a launcher name for use as a filename
# - lowercase, replace invalid chars with hyphen, strip leading dots/dashes
# - truncate to 64 characters
# - suffix reserved words to avoid shadowing shell builtins
# usage: sanitised=$(sanitise_launcher_name "My Launcher!")
sanitise_launcher_name() {
    local raw="$1"
    raw=$(printf '%s' "$raw" | tr -c '[:alnum:]_.-' '-' | tr '[:upper:]' '[:lower:]')
    raw="${raw#"${raw%%[[:alnum:]_]*}"}"
    raw="${raw:0:64}"
    case "$raw" in
        test | cd | ls | rm | cp | mv | cat | echo | printf | export | source | exec | eval | exit) raw="${raw}_launcher" ;;
    esac
    printf '%s' "$raw"
}

# sanitise session name (convert spaces, dots, and invalid chars to dashes, then trim trailing dashes)
# note: dots are replaced because tmux uses '.' as a separator in target syntax (session:window.pane)
sanitise_session_name() {
    local name="$1"
    echo "$name" | tr -c '[:alnum:]_-' '-' | sed 's/-*$//'
}

# a popup starts from the rex server's environment, without what ~/.zshrc
# exports (PROJECT_DIRS, *_ROOT); tmux popups get those via update-environment.
# only variables the popup lacks are taken, so rex's own and readonly ones stay
import_shell_env() {
    local entry name line
    # written by dotfiles.zsh at each shell's first prompt; the zsh fallback
    # below covers a machine where no shell has reached a prompt yet
    local cached="${XDG_CACHE_HOME:-$HOME/.cache}/zsh/project-env.sh"
    if [[ -f "$cached" ]]; then
        while IFS= read -r line; do
            name="${line#export }"
            name="${name%%=*}"
            [[ -v "$name" ]] || eval "$line"
        done <"$cached"
        return 0
    fi
    while IFS= read -r -d '' entry; do
        name="${entry%%=*}"
        [[ "$name" =~ ^[A-Za-z_][A-Za-z0-9_]*$ ]] || continue
        [[ -v "$name" ]] && continue
        # shellcheck disable=SC2163 # entry is NAME=value
        export "$entry"
    # nomonitor: with job control on, the interactive zsh takes the terminal's
    # foreground and leaves this script in the background, where fzf can't read it
    done < <(zsh -o nomonitor -ic 'env -0 >&3' 3>&1 >/dev/null 2>&1 </dev/null)
}

# list project directories from PROJECT_DIRS (colon-separated, like PATH)
# outputs paths with ~ prefix for display, one per line
# uses fd if available, falls back to find
list_project_dirs() {
    local project_dirs="${PROJECT_DIRS:-$HOME/src}"
    local roots
    IFS=':' read -ra roots <<<"$project_dirs"
    for root in "${roots[@]}"; do
        [[ -n "$root" ]] || continue
        root="${root/#\~/$HOME}"
        [[ -d "$root" ]] || continue
        if command -v fd &>/dev/null; then
            fd --type d --max-depth 1 . "$root" 2>/dev/null
        else
            find "$root" -maxdepth 1 -mindepth 1 -type d 2>/dev/null | sort
        fi
    done | while IFS= read -r d; do
        # fd prints directories with a trailing slash (find doesn't); strip it so
        # a picked directory matches the stored one and edits don't drift
        d="${d%/}"
        printf '%s\n' "${d/#$HOME/\~}"
    done
}

# convert hex colour (#rrggbb) to truecolour ANSI foreground escape
# returns empty string if input is empty (caller should use fallback)
_hex_fg() {
    local hex="${1:-}"
    [[ -z "$hex" ]] && return
    printf '\033[38;2;%d;%d;%dm' \
        "$((16#${hex:1:2}))" "$((16#${hex:3:2}))" "$((16#${hex:5:2}))"
}

# display a centred message box
# usage: show_centered_message "Title" "Message line 1" "Message line 2" ...
show_centered_message() {
    local title="$1"
    shift
    local lines=("$@")

    local max_width=0
    for line in "$title" "${lines[@]}"; do
        local len=${#line}
        ((len > max_width)) && max_width=$len
    done

    local box_width=$((max_width + 6))
    local box_height=$((${#lines[@]} + 4))

    # use LINES/COLUMNS if set (tmux popup), otherwise fall back to tput
    local term_height term_width
    term_height=${LINES:-$(tput lines)}
    term_width=${COLUMNS:-$(tput cols)}

    local v_pad=$(((term_height - box_height) / 2))
    [[ $v_pad -lt 0 ]] && v_pad=0

    local h_pad=$(((term_width - box_width) / 2))
    [[ $h_pad -lt 0 ]] && h_pad=0

    local pad
    pad=$(printf '%*s' "$h_pad" '')

    clear

    for ((i = 0; i < v_pad; i++)); do
        printf '\n'
    done

    # theme-aware colours (fall back to 256-colour defaults)
    local title_col sep_col
    title_col=$(_hex_fg "${TMUX_STATUS_ACTIVE_BG:-}") || true
    sep_col=$(_hex_fg "${TMUX_FG_SECONDARY:-}") || true
    [[ -z "$title_col" ]] && title_col=$'\033[38;5;141m'
    [[ -z "$sep_col" ]] && sep_col=$'\033[38;5;60m'

    printf '%s%s%s\033[0m\n' "$pad" "$title_col" "$title"
    printf '%s%s%s\033[0m\n' "$pad" "$sep_col" "$(printf '%.0s─' $(seq 1 ${#title}))"
    printf '\n'

    for line in "${lines[@]}"; do
        printf '%s%s\n' "$pad" "$line"
    done

    printf '\n'
}

# display a confirmation dialog (y/n)
# usage: confirm_action "Are you sure?" && do_something
confirm_action() {
    local prompt="${1:-Are you sure?}"
    local response

    read -r -p "$prompt [y/N] " response
    [[ "$response" =~ ^[Yy]$ ]]
}

# display a centred confirmation dialog
# usage: show_centered_confirm "Title" "Message" && do_something
show_centered_confirm() {
    local title="$1"
    local message="$2"

    show_centered_message "$title" "$message" "" "Press y to confirm, any other key to cancel"

    local response
    read -rsn1 response
    [[ "$response" =~ ^[Yy]$ ]]
}

# visual confirmation dialog using fzf with Yes/No options
# usage: show_visual_confirm "Title" "Message"
# returns: 0 if confirmed, 1 if cancelled
show_visual_confirm() {
    local title="$1"
    local message="$2"

    load_fzf_theme

    local choice
    # use printf to interpret \n in the message
    choice=$(printf "yes\nno" | fzf \
        --height=100% --layout=reverse --disabled --cycle \
        --prompt=': ' \
        --border=rounded \
        --border-label=" ${title} " \
        --border-label-pos=top \
        --header="$(printf '%b' "$message")" \
        --no-info \
        --pointer='▌' \
        --bind 'j:down,k:up,space:accept,enter:accept' \
        --bind 'y:pos(1)+accept,n:pos(2)+accept' \
        --bind 'esc:abort,q:abort' \
        --bind 'change:clear-query') || return 1

    [[ "$choice" == "yes" ]]
}

# wait for any key press
# usage: wait_for_key "prompt" [true], pass true as second arg to centre the prompt
wait_for_key() {
    local prompt="${1:-Press any key to continue...}"
    local centred="${2:-false}"

    if [[ "$centred" == "true" ]]; then
        local term_width
        term_width=${COLUMNS:-$(tput cols)}
        local h_pad=$(((term_width - ${#prompt}) / 2))
        [[ $h_pad -lt 0 ]] && h_pad=0
        prompt=$(printf '%*s%s' "$h_pad" '' "$prompt")
    fi

    read -rsn1 -p "$prompt"
}

# show a brief notification that auto-dismisses
# usage: show_notification "Success!" 2
show_notification() {
    local message="$1"
    local duration="${2:-1}"

    # use LINES/COLUMNS if set (tmux popup), otherwise fall back to tput
    local term_height term_width
    term_height=${LINES:-$(tput lines)}
    term_width=${COLUMNS:-$(tput cols)}

    local h_pad=$(((term_width - ${#message}) / 2))
    [[ $h_pad -lt 0 ]] && h_pad=0

    local v_pad=$((term_height / 2))

    clear
    for ((i = 0; i < v_pad; i++)); do
        printf '\n'
    done

    local notify_col
    notify_col=$(_hex_fg "${TMUX_ACCENT_GREEN:-}") || true
    [[ -z "$notify_col" ]] && notify_col=$'\033[32m'

    printf '%*s%s%s\033[0m\n' "$h_pad" '' "$notify_col" "$message"

    sleep "$duration"
}
