#!/usr/bin/env bash
# shellcheck disable=SC2155,SC2059
set -euo pipefail

# ══════════════════════════════════════════════════════════════
# tmux launcher list provider
# ══════════════════════════════════════════════════════════════
# lists available session launchers with descriptions and status.
# tab-delimited output; called from picker.sh to feed fzf

SCRIPT_DIR="${BASH_SOURCE%/*}"

# shellcheck source=launchers/lib/data.sh
source "$SCRIPT_DIR/../lib/data.sh"

load_fzf_theme

# argument parsing
SHOW_LOGO=1
for arg in "$@"; do
    case "$arg" in
        --no-logo) SHOW_LOGO=0 ;;
    esac
done

# list launchers in fzf-compatible format, sorted by most recently used
list_launchers_for_fzf() {
    # header (consumed by fzf --header-lines)
    # prefix with tab so --with-nth=2 in picker.sh still displays the logo
    if ((SHOW_LOGO)); then
        local logo_line
        while IFS= read -r logo_line; do
            printf '\t%s\n' "$logo_line"
        done < <(print_dotfiles_logo)
    fi

    local name source description
    while IFS=$'\x1f' read -r name source _ _ description; do
        printf "%s\t    %-16s ${GREY}%s${NC} ${GREY}(%s)${NC}\n" "$name" "$name" "$description" "$source"
    done < <(launchers_in_order | tr '\t' '\037')
}

main() {
    list_launchers_for_fzf
}

main "$@"
