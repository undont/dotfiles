#!/usr/bin/env bash
set -euo pipefail

# ══════════════════════════════════════════════════════════════
# delete launcher (with confirmation)
# ══════════════════════════════════════════════════════════════
# deletes a user-created launcher file after showing a
# confirmation dialog. repo launchers cannot be deleted.
#
# usage: delete.sh <launcher_name> [--yes]   (--yes: already confirmed)

SCRIPT_DIR="${BASH_SOURCE%/*}"

# shellcheck source=scripts/_lib/picker.sh
source "$SCRIPT_DIR/../../scripts/_lib/picker.sh"

load_fzf_theme

name="${1:-}"
[[ -n "$name" ]] || exit 0

# prevent path traversal: strip to basename and reject path separators
name=$(basename "$name")
if [[ "$name" == *"/"* ]] || [[ "$name" == "." ]] || [[ "$name" == ".." ]]; then
    show_error "Invalid launcher name: $name"
    exit 1
fi

# only user launchers can be deleted
if [[ -f "$USER_LAUNCHERS/$name.toml" ]]; then
    if [[ "${2:-}" != "--yes" ]] && ! show_visual_confirm "Delete Launcher" "Delete launcher '${name}'?"; then
        exit 0
    fi
    rm "$USER_LAUNCHERS/$name.toml"
elif [[ -f "$DOTFILES_LAUNCHERS/$name.toml" ]]; then
    show_error "Cannot delete repo launcher '$name' — edit it in dotfiles instead"
    exit 1
else
    show_error "Launcher not found: $name"
    exit 1
fi
