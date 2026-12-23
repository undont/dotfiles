#!/usr/bin/env bash
# tmux confirmation prompts; the dialog boxes are in scripts/_lib/picker.sh
# source this file after common.sh

[[ -n "${_TMUX_UI_SH_LOADED:-}" ]] && return 0
_TMUX_UI_SH_LOADED=1

# display a visual confirmation for last window/pane scenarios
# shows confirmation first, then switches to another session if user confirms
# usage: tmux_confirm_last_item "window" "session_name" "target" "window_name" ["window_id"]
#        tmux_confirm_last_item "pane" "session_name" "target" "" ""
tmux_confirm_last_item() {
    local item_type="$1"       # "window" or "pane"
    local current_session="$2" # session being affected
    local target="$3"          # full target (e.g. "session:window" or "session:window.pane")
    local window_name="$4"     # window name (for clearing alerts, optional)
    local window_id="${5:-}"   # window id (for clearing alerts, optional)

    local other_session
    other_session=$(find_other_session "$current_session")

    # clear alerts before showing confirmation
    if [[ -n "$window_name" && "$item_type" == "window" ]]; then
        clear_window_alerts "$current_session" "$window_name" "$window_id"
    fi

    local message command

    if [[ -n "$other_session" ]]; then
        message="Last ${item_type} in '${current_session}'. Kill and switch to '${other_session}'?"
        command="switch-client -t \"${other_session}\" \\; kill-${item_type} -t \"${target}\""
    else
        message="Kill session '${current_session}' (last ${item_type})?"
        command="kill-${item_type} -t \"${target}\""
    fi

    tmux confirm-before -p "$message (y/n) " "$command"
    return $?
}
