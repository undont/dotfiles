#!/usr/bin/env bash
set -euo pipefail

# what rex's launcher (rex/plugins/launchers.lua) asks for and runs, as JSON
# usage:
#   query.sh list               [{name, source, session, instance, description,
#                               path, problem}], the last two on user ones
#   query.sh folders            {folders, roots: [{name, path}], project_dirs}
#   query.sh new NAME DIR       (these two print the new file's path)
#   query.sh copy NAME NEW_NAME
#   query.sh launch NAME [DIR]  (SESSION_NAME picks an instance name)
#   query.sh capture SESSION    {rows, session, name, dir, worktrees, windows, notes}
# these take capture's rows on stdin, so what's saved is what was shown:
#   query.sh check NAME         {name, state, changes, backup}; state is new,
#                               update or builtin
#   query.sh save NAME

SCRIPT_DIR="${BASH_SOURCE%/*}"
# shellcheck source=launchers/lib/data.sh
source "$SCRIPT_DIR/../lib/data.sh"

# a launcher with a mistake in it is listed too, so it can be fixed
# shellcheck disable=SC2016 # jq source
list() {
    launchers_in_order | jq -cRn --arg problems "$(user_launcher_problems)" --arg dir "$USER_LAUNCHERS" '
        ($problems | split("\n") | map(select(. != "") | split("\t") | {key: .[0], value: .[1]}) | from_entries) as $bad |
        [inputs | split("\t") |
            {name: .[0], source: .[1], session: .[2], instance: .[3], description: .[4]}] as $good |
        ($good | map({key: .name, value: true}) | from_entries) as $listed |
        [$good[], ($bad | keys[] | select($listed[.] | not) |
            {name: ., source: "user", session: "", instance: "", description: ""})] |
        map(if .source == "user" then . + {path: "\($dir)/\(.name).toml", problem: $bad[.name]} else . end)'
}

# where NAME would be written; fails when it's taken
# usage: free_launcher NAME
free_launcher() {
    local name
    name=$(sanitise_launcher_name "$1")
    if [[ -z "$name" ]]; then
        error "Type a name with letters or numbers"
        return 1
    fi
    if launcher_file "$name" >/dev/null; then
        error "There's already a launcher called '$name'"
        return 1
    fi
    mkdir -p "$USER_LAUNCHERS"
    printf '%s' "$USER_LAUNCHERS/$name.toml"
}

# a starter file to edit; prints its path
# shellcheck disable=SC2016 # jq source
new() {
    local file name
    file=$(free_launcher "$1")
    name=$(basename "$file" .toml)
    jq -nr --arg name "$name" --arg session "$(_derived_session "$name")" --arg root "$(display_path "$2")" \
        --arg template "$(display_path "$DOTFILES_LAUNCHERS")/launcher.toml.template" '
        "# every setting is described in \($template)",
        "description = \($name | tojson)", "session = \($session | tojson)", "root = \($root | tojson)", "",
        "[[window]]", "name = \"edit\"", "cmd = \"nvim\""' >"$file"
    printf '%s' "$file"
}

# a copy under another name, with a session of its own; prints its path
# shellcheck disable=SC2016 # jq source
copy() {
    local source file json
    source=$(launcher_file "$1")
    json=$(launcher_json "$source" 2>/dev/null) || {
        error "'$1' isn't valid TOML"
        return 1
    }
    file=$(free_launcher "$2")
    command cp "$source" "$file"
    launcher_write "$file" "$(jq -c --arg name "$1" --arg session "$(_derived_session "$(basename "$file" .toml)")" '
        .description = "Copy of \($name)" | if has("session") then .session = $session else . end' <<<"$json")"
    printf '%s' "$file"
}

# shellcheck disable=SC2016 # jq source
folders() {
    import_shell_env
    list_project_dirs | jq -cRn --arg dev "${DEV_ROOT:-}" --arg projects "${PROJECTS_ROOT:-}" \
        --arg dirs "${PROJECT_DIRS:-}" '{
            folders: [inputs],
            roots: [{name: "DEV_ROOT", path: $dev}, {name: "PROJECTS_ROOT", path: $projects}],
            project_dirs: $dirs
        }'
}

# shellcheck disable=SC2016 # jq source
capture() {
    local rows i k panes
    rows=$("$SCRIPT_DIR/capture.sh" "$1")
    build_state_from_capture "$rows"
    # window name, then a command per pane
    for ((i = 0; i < ${#win_names[@]}; i++)); do
        printf '%s' "${win_names[i]}"
        panes="${win_panes[i]:-0}"
        for ((k = 1; k <= panes; k++)); do
            printf '\t%s' "${pane_cmds["$i:$k"]:-}"
        done
        if ((panes == 0)); then
            printf '\t%s' "${win_cmds[i]}"
            [[ "${win_splits[i]}" == yes ]] && printf '\t%s' "${win_split_cmds[i]}"
        fi
        printf '\n'
    done | jq -cRn --arg rows "$rows" --arg session "$cap_session" --arg name "$(default_launcher_name)" \
        --arg dir "$(display_path "$cap_dir")" --arg target "$cap_target" \
        --arg worktrees "$(display_path "$cap_worktrees_dir")" \
        --args '{
            rows: $rows, session: $session, name: $name, dir: $dir,
            worktrees: (if $target == "" then $worktrees else "" end),
            windows: [inputs | split("\t") | {name: .[0], commands: .[1:]}],
            notes: $ARGS.positional
        }' -- "${save_notes[@]}"
}

# shellcheck disable=SC2016 # jq source
check() {
    local name state=new changes=""
    name=$(sanitise_launcher_name "$1")
    build_state_from_capture "$(cat)"
    if [[ -e "$USER_LAUNCHERS/$name.toml" ]]; then
        state=update
        changes=$(update_changes "$name")
    elif [[ -e "$DOTFILES_LAUNCHERS/$name.toml" ]]; then
        state=builtin
    fi
    jq -nc --arg name "$name" --arg state "$state" --arg changes "$changes" \
        --arg backup "$(display_path "$LAUNCHER_BACKUPS/$name.toml")" \
        '{name: $name, state: $state, changes: ($changes | split("\n") | map(select(. != ""))), backup: $backup}'
}

save() {
    build_state_from_capture "$(cat)"
    if [[ -e "$USER_LAUNCHERS/$1.toml" ]]; then
        update_launcher "$1"
    else
        write_new_launcher "$1"
    fi
}

case "${1:-}" in
    capture | check | save | new | copy)
        # shellcheck source=launchers/bin/save.sh
        source "$SCRIPT_DIR/save.sh"
        "$1" "${2:?name required}" "${3:-}"
        ;;
    list) list ;;
    folders) folders ;;
    launch)
        record_launch "${2:?launcher name required}"
        exec "$SCRIPT_DIR/launch.sh" "${@:2}"
        ;;
    *)
        error "usage: query.sh list | folders | launch NAME [DIR] | new NAME DIR | copy NAME NEW_NAME | capture SESSION | check NAME | save NAME"
        exit 2
        ;;
esac
