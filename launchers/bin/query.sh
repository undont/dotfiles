#!/usr/bin/env bash
set -euo pipefail

# what rex's launcher (rex/plugins/launchers.lua) asks for and runs, as JSON
# usage:
#   query.sh list               [{name, source, session, instance, description}]
#   query.sh folders            {folders, roots: [{name, path}], project_dirs}
#   query.sh launch NAME [DIR]  (SESSION_NAME picks an instance name)

SCRIPT_DIR="${BASH_SOURCE%/*}"
# shellcheck source=launchers/lib/data.sh
source "$SCRIPT_DIR/../lib/data.sh"

# shellcheck disable=SC2016 # jq source
list() {
    launchers_in_order | jq -cRn '[inputs | split("\t") |
        {name: .[0], source: .[1], session: .[2], instance: .[3], description: .[4]}]'
}

# shellcheck disable=SC2016 # jq source
folders() {
    import_shell_env
    list_project_dirs | jq -cRn --arg dev "${DEV_ROOT:-}" --arg projects "${PROJECTS_ROOT:-}" \
        --arg dirs "${PROJECT_DIRS:-}" '{
            folders: [inputs],
            roots: [{name: "DEV_ROOT", path: $dev}, {name: "PROJECTS_ROOT", path: $projects} | select(.path != "")],
            project_dirs: $dirs
        }'
}

case "${1:-}" in
    list) list ;;
    folders) folders ;;
    launch)
        record_launch "${2:?launcher name required}"
        exec "$SCRIPT_DIR/launch.sh" "${@:2}"
        ;;
    *)
        error "usage: query.sh list | folders | launch NAME [DIR]"
        exit 2
        ;;
esac
