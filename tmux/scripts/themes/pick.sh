#!/usr/bin/env bash
# shellcheck disable=SC2155,SC2059
set -euo pipefail

# ══════════════════════════════════════════════════════════════
# tmux theme list provider
# ══════════════════════════════════════════════════════════════
# lists themes (with current/favourite markers) for the picker
# called by picker.sh to feed fzf; also handles --reload/--pos/--toggle-fav

SCRIPT_DIR="${BASH_SOURCE%/*}"

# shellcheck source=tmux/scripts/_lib/common.sh
source "$SCRIPT_DIR/../_lib/common.sh"

load_fzf_theme
THEME_LIST="$DOTFILES_ROOT/scripts/theme-list"

# theme-list's rows in fzf's format: the name, then what the picker shows
list_themes_for_fzf() {
    local name current tags marker display
    # \x1f, since read collapses tabs around an empty field
    while IFS=$'\x1f' read -r name current tags; do
        marker="${GREY}○ ${NC}"
        [[ "$current" == 1 ]] && marker="${GREEN}● ${NC}"
        display=""
        [[ ",$tags," == *,custom,* ]] && display+=" ${YELLOW}#custom${NC}"
        [[ ",$tags," == *,bright,* ]] && display+=" ${RED}#bright${NC}"
        [[ ",$tags," == *,favourite,* ]] && display+=" ${CYAN}★${NC}"
        printf "%s %b%s%b\n" "$name" "$marker" "$name" "$display"
    done < <("$THEME_LIST" | tr '\t' '\037')
}

# 1-based position of the current theme in the fzf item list: generates the
# list and finds the ● marker
get_current_position() {
    local output
    output=$(list_themes_for_fzf)
    local pos
    pos=$(printf '%s\n' "$output" | grep -n '● ' | head -1 | cut -d: -f1) || true
    echo "${pos:-1}"
}

# generate theme list for fzf reload and stash the target theme's position
# usage: pick.sh --reload THEME
# outputs the full list to stdout (for fzf reload-sync)
# writes "pos(N)" to /tmp/.fzf-theme-pos (for fzf transform)
reload_with_position() {
    local target="$1"
    local pos_file="/tmp/.fzf-theme-pos"
    local output
    output=$(list_themes_for_fzf)
    local pos
    pos=$(printf '%s\n' "$output" | grep -n "^${target} " | head -1 | cut -d: -f1)
    printf 'pos(%s)\n' "${pos:-1}" >"$pos_file"
    printf '%s\n' "$output"
}

main() {
    case "${1:-}" in
        --pos)
            get_current_position
            ;;
        --reload)
            reload_with_position "${2:?theme name required}"
            ;;
        --toggle-fav)
            "$THEME_LIST" toggle-favourite "${2:?theme name required}"
            ;;
        *)
            list_themes_for_fzf
            ;;
    esac
}

main "$@"
