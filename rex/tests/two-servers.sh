#!/usr/bin/env bash
# drives the rex pickers with real key presses, on two throwaway servers standing in
# for this machine and another host. run it by hand before a bigger change: it needs
# macOS with the rex app, so the test suite leaves it out
# usage: rex/tests/two-servers.sh
#
# not covered, since it needs an app: which tab the app shows, and the clipboard

# without -e, so one failed check doesn't hide the rest
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REX_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
# shellcheck source=tmux/scripts/tests/_test-helpers.sh
source "$SCRIPT_DIR/../../tmux/scripts/tests/_test-helpers.sh"

SERVER="Library/Application Support/com.superlogical.rex/RexServer"
if [[ ! -d "$HOME/$SERVER" ]]; then
    echo "this needs the rex app's server, which isn't installed here" >&2
    exit 1
fi

# short, since a unix socket's path can only have 103 bytes. kept for its logs
T=$(mktemp -d /tmp/rex.XXXX)
FAKE_HOME="$T/h"
REX="$FAKE_HOME/$SERVER/Versions/Current/Rex Server.app/Contents/MacOS/rex"
SHELL_BLOCK='{"flavor":"com.superlogical.terminal.shell"}'
trap 'pkill -f "$T/h/" || true; echo "logs are in $T"' EXIT

# ──────────────────────────────────────────────────────────────
# servers: "here" has the hub and the watcher, and knows the other as "there"
# ──────────────────────────────────────────────────────────────

# usage: in_env SERVER COMMAND...
in_env() {
    env -i HOME="$FAKE_HOME" USER="$USER" SHELL=/bin/zsh PATH=/usr/bin:/bin:/usr/sbin:/sbin \
        XDG_CACHE_HOME="$T/$1/cache" XDG_STATE_HOME="$T/$1/pins" REX_SERVER="unix://$T/$1.sock" "${@:2}"
}
rex_on() { in_env "$1" "$REX" --autostart=false "${@:2}"; }
api() { rex_on "$1" api call "$2" "$3"; }

# usage: wait_for SECONDS COMMAND...
wait_for() {
    local tries=$(($1 * 10))
    shift
    while ! "$@" >/dev/null 2>&1; do
        ((tries-- > 0)) || return 1
        sleep 0.1
    done
}

start_server() {
    in_env "$1" "$REX" server run --listen "unix://$T/$1.sock" "${@:2}" --state-dir "$T/$1/state" \
        --config "$T/$1.lua" --restore=false >"$T/$1.log" 2>&1 &
    wait_for 10 rex_on "$1" ls
}

# usage: new_session SERVER NAME
new_session() {
    api "$1" session.create "{\"label\":\"$2\",\"initial_windows\":[{\"window_label\":\"$2-tab\",\"layout\":{\"block\":$SHELL_BLOCK}}]}" >/dev/null
}

mkdir -p "$FAKE_HOME/.config" "$FAKE_HOME/$(dirname "$SERVER")" "$FAKE_HOME/Library/Application Support/rex" \
    "$T"/{here,there}/{cache/rex,state}
ln -s "$REX_DIR" "$FAKE_HOME/.config/rex"
ln -s "$HOME/$SERVER" "$FAKE_HOME/$SERVER"
echo 'export PATH=/opt/homebrew/bin:$PATH' >"$FAKE_HOME/.zprofile"
printf 'export EDITOR=vi\nPS1="$ "\nsource %s\n' "$REX_DIR/../scripts/hooks/cmd-alert-hook.zsh" >"$FAKE_HOME/.zshrc"
# project_dirs of its own, in place of local.lua's
cat >"$T/here.lua" <<EOF
rex.host({ label = "there", endpoint = "unix://$T/there.sock" })
local load = dofile
function dofile(path)
    local result = load(path)
    if path:find("/local.lua$") then
        result.project_dirs = { "~/notes/", "~/gone" }
    end
    return result
end
dofile("$FAKE_HOME/.config/rex/init.lua")
EOF
# both servers are on this machine, and only one can run the watcher
printf 'package.preload.history = function() return { setup = function() end } end\ndofile("%s/init.lua")\n' \
    "$FAKE_HOME/.config/rex" >"$T/there.lua"

start_server there || exit 1
# rex looks hosts up on the machine's default server
start_server here --extra-listen "unix://$FAKE_HOME/Library/Application Support/rex/server.sock" || exit 1
new_session here alpha
new_session here dot-dev
new_session there gamma
new_session there delta

# ──────────────────────────────────────────────────────────────
# pickers: opened over the first tab of a session on "here"
# ──────────────────────────────────────────────────────────────

names() { rex_on "$1" ls --json | jq -r '[.sessions[].label] | join(" ")'; }
session_id() { rex_on "$1" ls --json | jq -r --arg name "$2" '.sessions[] | select(.label == $name).session_id'; }
view() { api "$1" session.attach "{\"session_id\":\"$2\"}" | jq -c .view; }

# sets session, window and pane
over() {
    session=$(session_id here "$1")
    local shown
    shown=$(view here "$session")
    window=$(jq -r '.windows[0].window_id' <<<"$shown")
    pane=$(jq -r '[.windows[0].layers[] | select(.kind == "tiled")][0] | .. | .block_id? // empty' <<<"$shown" | head -1)
}

find_picker() {
    picker=$(view here "$session" | jq -r '[.windows[].layers[].blocks[] | select(.label == "picker").block_id][0] // empty')
    [[ -n "$picker" ]]
}
is_closed() { ! find_picker; }

# usage: act ACTION, stopped after 5s so a stuck one fails the checks after it
act() {
    in_env here /usr/bin/perl -e 'alarm 5; exec @ARGV' "$REX" --autostart=false "do" -s "$session" "$1" >/dev/null
}

# usage: open_with ACTION, which has no other hosts here: rex.servers() needs an app
open_with() {
    act "$1"
    wait_for 3 find_picker
    sleep 0.5
}

# the header's blue name
current_view() {
    rex_on here block capture -s "$session" -b "$picker" --format vt |
        perl -ne 'if (/\e\[38;5;4m(sessions|blocks|agents|nvim|processes)/) { print $1; exit }'
}
is_on() { [[ "$(current_view)" == "$1" ]]; }
# usage: comes_on VIEW
comes_on() { wait_for 3 is_on "$1"; }
# usage: press ACTION, over the open picker
press() {
    act "$1"
    sleep 0.5
}

# the switcher as the action opens it for an app that's connected to "there"
# usage: open_switcher VIEW
open_switcher() {
    api here session.new_layer "$(jq -n --arg s "$session" --arg w "$window" --arg b "$pane" --arg v "$1" '{
        session_id: $s, window_id: $w, bounds: [0.02, 0.02, 0.96, 0.96], focus: true,
        layout: {block: {flavor: "com.dotfiles.switcher.switcher", label: "picker", options: {
            client: "client:none", session: $s, window: $w, block: $b, view: $v, host: "this mac",
            views: ["sessions", "blocks", "agents", "nvim", "processes"], hosts: ["there"]}}}}')" >/dev/null
    find_picker
}
start_hub() {
    in_env here "$REX" "do" --all "$FAKE_HOME/.config/rex/switcher/hosts/hub.lua" host=there "seat=this mac" \
        session="$session" block="$picker" client=client:none >>"$T/hub.log" 2>&1 &
}

key() {
    rex_on here block send-key -s "$session" -b "$picker" "$@"
    sleep 0.25
}
typed() {
    rex_on here block send -s "$session" -b "$picker" "$1"
    sleep 0.2
}
close_picker() { rex_on here block close -s "$session" "$picker" >/dev/null 2>&1 || true; }
screen() { rex_on here block capture -s "$session" -b "$picker"; }
shows() { [[ "$(screen)" == *"$1"* ]]; }
# without an app, a picker only draws after a key
# usage: comes_up TEXT
comes_up() {
    local _
    for _ in 1 2 3 4 5 6 7 8 9 10; do
        key down
        shows "$1" && return
        sleep 0.25
    done
    return 1
}
# the row with the blue marker on a coloured background
selected() {
    rex_on here block capture -s "$session" -b "$picker" --format vt |
        perl -Mutf8 -CSD -ne 'if (/48;[25];[0-9;]*m▌\e\[0m(.*)/) { $_ = $1; s/\e\[[0-9;:]*m//g; print((split)[0]); exit }'
}
run_in_pane() {
    rex_on here send -s "$session" -b "$pane" "$1"
    rex_on here block send-key -s "$session" -b "$pane" enter
}

# usage: resize SERVER SESSION BLOCK COLUMNS ROWS
resize() {
    api "$1" block.method "$(jq -n --arg s "$2" --arg b "$3" --argjson c "$4" --argjson r "$5" '{session_id: $s, block_id: $b,
        creator: "com.superlogical.terminal", method: "resize", args: {columns: $c, rows: $r}}')" >/dev/null
    sleep 0.8
}

# the shown pane's box, as COLUMNSxROWS with its border
box_size() {
    screen | perl -Mutf8 -CSD -ne 'if (/(╭─ pane .*?╮)/) { $w = length $1; $x = $-[0]; $top = $. }
        if ($top && substr($_, $x, 1) eq "╰") { print $w . "x" . ($. - $top + 1); exit }'
}

# sets split to a new pane right of BLOCK, with TEXT typed in it
# usage: split_pane SERVER SESSION BLOCK TEXT
split_pane() {
    split=$(api "$1" session.new_split "$(jq -n --arg s "$2" --arg b "$3" --argjson l "{\"block\":$SHELL_BLOCK}" \
        '{session_id: $s, anchor_id: $b, direction: "horizontal", side: "after", layout: $l}')" | jq -r '.block_ids[0]')
    rex_on "$1" send -s "$2" -b "$split" "echo $4"
}

section "loading"

for server in here there; do
    assert_equals "both plugins run on $server" "com.dotfiles.popups com.dotfiles.switcher" \
        "$(api "$server" block_creator.list '{}' | jq -r '[.creators[].name | select(startswith("com.dotfiles"))] | sort | join(" ")')"
done

section "the switcher"

over dot-dev
open_with switch_session
key /
key esc
assert_equals "it starts on the session it was opened over" "dot-dev" "$(selected)"
key j
assert_equals "j wraps to the first row" "alpha" "$(selected)"
key /
typed "dev dot"
key esc
assert_success "the first esc keeps the search" shows "/ dev dot"
key esc
assert_success "the second clears it" shows "processes"
assert_equals "and keeps the row" "dot-dev" "$(selected)"
key esc
assert_success "the third closes" wait_for 2 is_closed

open_with switch_session
key n
typed fresh
key enter
assert_success "a new session closes it" wait_for 2 is_closed
assert_equals "and is there" "alpha dot-dev fresh" "$(names here)"

open_with switch_session
key n
key enter
assert_success "so does one with no name" wait_for 2 is_closed
named=$(names here | tr ' ' '\n' | grep -vxE 'alpha|dot-dev|fresh')
assert_success "which rex names" grep -qxE '[a-z]+-[a-z]+' <<<"$named"
api here session.destroy "{\"session_id\":\"$(session_id here "$named")\"}" >/dev/null
assert_equals "and is cleaned up" "alpha dot-dev fresh" "$(names here)"

open_with switch_session
opened=$picker
key down
assert_success "it opens on its key's view" comes_on sessions
left=$(selected)
assert_failure "down leaves the starting row" test "$left" = dot-dev
key l
assert_success "l goes to the next view" comes_on blocks
key h
assert_success "and h back" comes_on sessions
assert_equals "to the row it was left on" "$left" "$(selected)"
press switch_agent
assert_success "another view's key switches to it" comes_on agents
press switch_block
assert_success "and so does the next one" comes_on blocks
find_picker
assert_equals "in the same switcher" "$opened" "$picker"
press switch_process
assert_success "and the processes, which are listed by an action too" comes_on processes
press switch_block
comes_on blocks
press switch_block
assert_success "the shown view's key closes it" wait_for 2 is_closed
open_with kill_session
opened=$picker
press switch_session
find_picker
assert_equals "a view's key does nothing over another picker" "$opened" "$picker"
close_picker

section "pins"

pins() { jq -c 'with_entries(.value |= .host + ":" + .label)' "$T/here/pins/rex/switcher-pins.json"; }
over dot-dev
open_with switch_session
key 2
assert_equals "a number pins the selected session" '{"2":"this mac:dot-dev"}' "$(pins)"
assert_equals "and shows on its row" 2 "$(selected)"
key 1
assert_equals "another number moves it" '{"1":"this mac:dot-dev"}' "$(pins)"
close_picker
open_with switch_session
key f1
assert_equals "the next switcher shows it" 1 "$(selected)"
# an empty slot, since showing a session needs an app
in_env here "$REX" --autostart=false "do" -s "$session" -b "$picker" go_to_pinned_session slot=9 >/dev/null
assert_success "a pin's key closes the switcher" wait_for 2 is_closed
open_with switch_session
key 1
assert_equals "its own number unpins it" 0 "$(pins | jq length)"
close_picker

open_switcher sessions
start_hub
comes_up gamma
key /
typed "gamma there"
key esc
key 3
assert_equals "another host's session can be pinned" '{"3":"there:gamma"}' "$(pins)"
close_picker

# a switcher over a session on "there" saves its pins on "here"
there=$(session_id there gamma)
far=$(api there session.new_layer "$(jq -n --arg s "$there" --argjson pins "$(cat "$T/here/pins/rex/switcher-pins.json")" '{
    session_id: $s, bounds: [0.02, 0.02, 0.96, 0.96], focus: true,
    layout: {block: {flavor: "com.dotfiles.switcher.switcher", label: "picker", options: {
        client: "client:none", session: $s, view: "sessions", host: "there", pins: $pins,
        views: ["sessions"], hosts: ["this mac"]}}}}')" | jq -r '.block_ids[0]')
in_env here "$REX" "do" --all "$FAKE_HOME/.config/rex/switcher/hosts/hub.lua" "host=this mac" seat=there \
    session="$there" block="$far" client=client:none >>"$T/hub.log" 2>&1 &
far_key() { rex_on there block send-key -s "$there" -b "$far" "$1"; }
sleep 1
for pressed in / g a m m a esc 4; do
    far_key "$pressed"
    sleep 0.25
done
far_pinned() { [[ "$(pins)" == '{"4":"there:gamma"}' ]]; }
assert_success "a switcher there saves a pin here" wait_for 3 far_pinned
assert_failure "and nothing there" test -e "$T/there/pins/rex/switcher-pins.json"
rex_on there block close -s "$there" "$far" >/dev/null

section "a session in a project dir"

mkdir -p "$FAKE_HOME"/code/{acme,widgets,zz{1..20}} "$FAKE_HOME/notes"
# usage: starts_in SERVER SESSION_NAME DIR
starts_in() {
    local id block
    id=$(session_id "$1" "$2")
    block=$(view "$1" "$id" | jq -r '.windows[0].focused_block_id')
    [[ "$(api "$1" block.method "$(jq -n --arg s "$id" --arg b "$block" '{session_id: $s, block_id: $b,
        creator: "com.superlogical.terminal", method: "process", args: {}}')" | jq -r .foreground.cwd)" == *"$3" ]]
}
open_with switch_session
key shift+n
sleep 0.7
key f1
assert_success "N lists the project dirs" shows "/code/acme"
assert_failure "without an extra one that isn't there" shows "/gone"
key shift+g
assert_success "and with one that is" shows "/notes"
key g
key d
assert_success "d goes down half a page" shows "6/23"
key u
assert_success "and u back" shows "1/23"
key ctrl+d
assert_success "ctrl+d is d" shows "6/23"
key ctrl+u
assert_success "and ctrl+u is u" shows "1/23"
key /
typed widg
assert_failure "/ searches them" shows "/code/acme"
key enter
assert_success "enter closes it" wait_for 3 is_closed
assert_success "with a session named after the dir" grep -qw widgets <<<"$(names here)"
assert_success "that starts in it" wait_for 3 starts_in here widgets /code/widgets
before=$(names here)
open_with switch_session
key shift+n
sleep 0.7
key enter
assert_success "the last picked dir is first" wait_for 3 is_closed
assert_equals "and its session is reused" "$before" "$(names here)"
api here session.destroy "{\"session_id\":\"$(session_id here widgets)\"}" >/dev/null

section "stepping through panes"

over alpha
split_pane here "$session" "$pane" right-pane
rex_on here send -s "$session" -b "$pane" "echo left-pane"
api here session.focus_block "{\"session_id\":\"$session\",\"block_id\":\"$pane\"}" >/dev/null
resize here "$session" "$pane" 40 5
open_with switch_session
key down
key up
assert_success "the whole tab shows both" shows right-pane
assert_success "with their numbers" shows "─ 2 ─"
assert_success "and offers one alone" shows "t show pane"
key j
key t
key k
assert_success "t does nothing on a tab with one pane" shows "─ 2 ─"
key t
assert_success "t shows the focused pane" shows left-pane
assert_success "and says which it is" shows "pane 1/2"
assert_equals "in a box of its own size" "42x7" "$(box_size)"
assert_success "and offers the next" shows "t next pane"
assert_failure "alone" shows right-pane
key j
key k
assert_success "another row and back keeps it" shows "pane 1/2"
key l
assert_success "and so does the next view" shows "pane 1/2"
key h
key t
assert_success "then the other" shows right-pane
assert_success "with its number" shows "pane 2/2"
assert_success "and offers the whole tab" shows "t show whole tab"
assert_failure "alone too" shows left-pane
key l
key h
assert_success "the next view and back keeps it" shows "pane 2/2"
key t
assert_success "then the whole tab" shows "─ 2 ─"
key l
assert_success "in the next view too" shows "─ 2 ─"
key h
key t
key t
key enter
assert_success "enter closes it" wait_for 2 is_closed
assert_equals "and focuses the pane shown" "$split" "$(view here "$session" | jq -r '.windows[0].focused_block_id')"

section "blocks"

panes() { view here "$session" | jq '[.windows[].layers[] | select(.kind == "tiled").blocks[]] | length'; }
over alpha
open_with switch_block
key f1
assert_success "every session is a header" shows dot-dev
assert_success "over the pane it was opened from" shows right-pane
key shift+]
assert_failure "} goes to another session" shows right-pane
key shift+[
assert_success "and { back to the first one's panes" shows left-pane
key /
typed alpha
key esc
key shift+g
key x
assert_success "x asks about one pane of a split" shows "Kill pane"
key y
sleep 0.5
assert_equals "and closes only that" 1 "$(panes)"
key x
assert_success "and about the tab for a pane on its own" shows "Kill tab"
key n
close_picker
tabs() { view "$1" "$(session_id "$1" "$2")" | jq '.windows | length'; }
over dot-dev
open_with switch_block
key /
typed fresh
key esc
key n
assert_success "n closes it" wait_for 3 is_closed
assert_equals "with a new tab in the selected row's session" "2 1" "$(tabs here fresh) $(tabs here dot-dev)"

section "moving a tab"

# usage: labels_of SERVER SESSION_NAME
labels_of() { view "$1" "$(session_id "$1" "$2")" | jq -r '[.windows[].label] | join(" ")'; }
# usage: is_gone SESSION_NAME
is_gone() { ! grep -qw "$1" <<<"$(names here)"; }
new_session here solo
new_session here other
moved=$(view here "$(session_id here solo)" | jq -r '.windows[0].focused_block_id')
over dot-dev
open_with switch_block
key /
typed solo
key esc
key m
assert_success "m offers a new session" shows "+ new session"
key k
key enter
typed other
key enter
assert_success "an existing name moves it there, and closes" wait_for 3 is_closed
assert_equals "with both tabs in it" "other-tab solo-tab" "$(labels_of here other)"
assert_equals "the moved pane focused" "$moved" \
    "$(view here "$(session_id here other)" | jq -r '.windows[1].focused_block_id')"
assert_success "and the emptied session gone" wait_for 3 is_gone solo

# the switcher's own tab, a session's only one
new_session here lonely
over lonely
moved=$pane
open_with switch_block
key m
key k
key enter
typed renamed
key enter
session=$(session_id here renamed)
assert_success "the tab the switcher is over moves to a new session" test -n "$session"
assert_success "and it closes" wait_for 3 is_closed
assert_equals "with its pane" "$moved" "$(view here "$session" | jq -r '.windows[0].focused_block_id')"
assert_success "and the emptied session gone too" wait_for 3 is_gone lonely
# the app only takes over a terminal without an owner, and a move makes the switcher its owner
last_owner=$(grep "terminal ownership changed.*block_id=$moved " "$T/here.log" | tail -1)
assert_success "and its terminal given up" grep -q "reason=disown" <<<"$last_owner"

over other
before=$(names here)
open_with switch_block
key m
assert_success "the list's footer has every key" shows "j/k move · g/G top/bottom · space/enter pick · q/esc cancel"
key shift+g
key g
key shift+g
key enter
assert_success "G goes to the list's last item" shows "tab to new session"
key enter
assert_success "no name closes it" wait_for 3 is_closed
named=$(names here | tr ' ' '\n' | grep -vxF "$(tr ' ' '\n' <<<"$before")")
assert_success "and rex names the session" grep -qxE '[a-z]+-[a-z]+' <<<"$named"
assert_equals "leaving the other tab where it was" 1 "$(tabs here other)"
for name in other renamed "$named"; do
    id=$(session_id here "$name")
    [[ -n "$id" ]] && api here session.destroy "{\"session_id\":\"$id\"}" >/dev/null
done
over dot-dev

section "another host"

open_switcher sessions
start_hub
assert_success "its sessions are listed" comes_up gamma
key g
first=$(selected)
key shift+]
assert_success "} goes to its first one" grep -qE "^(gamma|delta)$" <<<"$(selected)"
key shift+[
assert_equals "and { back to this host's" "$first" "$(selected)"
key /
typed "gamma there"
key esc
there=$(session_id there gamma)
there_pane=$(view there "$there" | jq -r '.windows[0].focused_block_id')
rex_on there send -s "$there" -b "$there_pane" "echo far-left"
split_pane there "$there" "$there_pane" far-right
sleep 2.5
key t
sleep 1
key f1
assert_success "t shows its focused pane" shows far-left
assert_failure "alone" shows far-right
key t
sleep 1
key f1
assert_success "then the other" shows far-right
assert_failure "alone too" shows far-left
key esc
key /
typed "delta there"
key esc
key r
typed 2
key enter
assert_success "one is renamed there" wait_for 3 shows delta2
key x
assert_success "x asks" shows "Kill session 'delta2' on there?"
key y
sleep 1
assert_equals "and kills it there" "gamma" "$(names there)"
close_picker

open_switcher blocks
start_hub
comes_up gamma
key /
typed gamma
key esc
key n
new_tab_there() { [[ "$(tabs there gamma)" == 2 ]]; }
assert_success "n opens a tab there" wait_for 3 new_tab_there
close_picker

new_session there lone
open_switcher blocks
start_hub
comes_up lone
key /
typed "lone there"
key esc
key m
key k
key enter
typed moved
key enter
moved_there() { [[ "$(names there)" == "gamma moved" ]]; }
assert_success "m moves an only tab to a new session there, and ends the old one" wait_for 3 moved_there
close_picker
api there session.destroy "{\"session_id\":\"$(session_id there moved)\"}" >/dev/null

open_switcher sessions
start_hub
comes_up gamma
key /
typed "gamma there"
key esc
key shift+n
sleep 1
key f1
assert_success "N lists that host's project dirs" shows "/code/acme"
key /
typed acme
key enter
acme_there() { grep -qw acme <<<"$(names there)"; }
assert_success "and makes the session there" wait_for 3 acme_there
assert_success "in the dir" wait_for 3 starts_in there acme /code/acme
assert_failure "and not here" grep -qw acme <<<"$(names here)"
close_picker
api there session.destroy "{\"session_id\":\"$(session_id there acme)\"}" >/dev/null

api there session.create '{"label":"lone","initial_windows":[{"layout":{"block":{"flavor":"com.superlogical.terminal.shell","options":{"initial_input":"nvim --clean\r"}}}}]}' >/dev/null
open_switcher nvim
start_hub
comes_up "  there"
key shift+g
key x
assert_success "x on a program in a session's only pane asks about the session" shows "close its session?"
key y
lone_gone() { ! grep -qw lone <<<"$(names there)"; }
assert_success "and ends it" wait_for 3 lone_gone
close_picker
for name in $(names there); do
    [[ "$name" == gamma ]] || api there session.destroy "{\"session_id\":\"$(session_id there "$name")\"}" >/dev/null
done
open_switcher sessions
start_hub
comes_up gamma
sleep 1
key shift+g
key x
key y
none_there() { [[ -z "$(names there)" ]]; }
assert_success "a host's last session can be killed" wait_for 3 none_there
assert_success "which leaves a row for the host" comes_up "no sessions"
before=$(names here)
key shift+g
for unused in r x "[" t; do key "$unused"; done
key f1
assert_success "which the keys for a session skip" shows "no sessions"
assert_failure "without a question" shows "esc cancel"
key enter
key f1
assert_success "enter names a new one there" shows "New session on there"
key esc
key n
typed gamma
key enter
gamma_there() { grep -qw gamma <<<"$(names there)"; }
assert_success "and n makes it" wait_for 3 gamma_there
assert_equals "but none here" "$before" "$(names here)"
comes_up gamma
assert_failure "the row goes once there's one" shows "no sessions"
close_picker
api there session.destroy "{\"session_id\":\"$(session_id there gamma)\"}" >/dev/null
open_switcher sessions
start_hub
comes_up "no sessions"
key shift+g
key shift+n
sleep 1
key f1
assert_success "N lists its project dirs" shows "/code/acme"
key /
typed acme
key enter
assert_success "and starts there" wait_for 3 starts_in there acme /code/acme
close_picker
api there session.destroy "{\"session_id\":\"$(session_id there acme)\"}" >/dev/null
new_session there gamma
new_session there delta

# no hub, so only the rows remembered from the last time
open_switcher sessions
sleep 0.3
key shift+g
key x
assert_success "a remembered row waits for its host" shows "Still connecting to there."
close_picker

over fresh
run_in_pane "nvim -u NONE"
new_session here bare
over bare
run_in_pane "nvim -u NONE"
sleep 1
api here session.new_window "{\"session_id\":\"$session\",\"layout\":{\"block\":$SHELL_BLOCK}}" >/dev/null
pane=$(view here "$session" | jq -r '.windows[1].layers[0].blocks[0].block_id')
window=$(view here "$session" | jq -r '.windows[1].window_id')
open_switcher nvim
key f1
assert_success "a host has its header when only its rows are listed" shows "this mac"
assert_success "over the session's" shows fresh
assert_failure "which the row leaves out" shows "fresh:1"
key n
assert_success "n closes it" wait_for 3 is_closed
assert_equals "with a new tab in this session, which it starts on" "3 2" "$(tabs here bare) $(tabs here fresh)"
over dot-dev

section "processes"

run_in_pane "sleep 97"
sleep 1.5
open_with switch_process
key g
assert_success "a running command is listed" shows "sleep 97"
assert_success "and counted under the tabs" shows "1/1 · 1 running"
assert_failure "by session" shows " Running"
key s
assert_success "s lists them by priority" shows " Running"
key h
key h
assert_success "in this view only" shows "s by priority"
close_picker
open_with switch_process
key g
assert_success "and the next switcher does too" shows " Running"
key s
assert_failure "s again goes back" shows " Running"
key g
key r
key y
sleep 1.5
assert_success "it's running again after r" pgrep -qf "^sleep 97"
key x
key y
sleep 0.8
assert_failure "and stopped after x" pgrep -qf "^sleep 97"
close_picker
rex_on here send -s "$session" -b "$pane" "half typed"
open_with switch_process
key g
key r
assert_success "r runs a finished one again, past what was typed" wait_for 3 pgrep -qf "^sleep 97"
close_picker
open_with switch_process
key g
key x
key y
sleep 0.8
close_picker
run_in_pane vi
sleep 0.5
open_with switch_process
key g
key r
assert_success "but not in a pane that's busy" wait_for 2 shows "Something else is running"
close_picker
run_in_pane ":q!"
run_in_pane "sleep 97"
there=$(session_id there gamma)
there_pane=$(view there "$there" | jq -r '.windows[0].focused_block_id')
# clears what's typed there
rex_on there block send-key -s "$there" -b "$there_pane" ctrl+c
sleep 0.3
rex_on there send -s "$there" -b "$there_pane" "sleep 96"
rex_on there block send-key -s "$there" -b "$there_pane" enter
sleep 1.5
open_switcher processes
start_hub
assert_success "another host's are under its name" comes_up "  there"
assert_success "and counted with this one's" shows " 2 running"
key s
assert_success "by priority they're mixed, and name the host" shows "sleep 96  gamma · there"
assert_failure "with no header for it" shows "  there"
key s
close_picker
rex_on there block send-key -s "$there" -b "$there_pane" ctrl+c
rex_on here block send-key -s "$session" -b "$pane" ctrl+c

section "popups"

seq 20 >"$FAKE_HOME/lines.txt"
run_in_pane "clear; for i in \$(seq 40); do echo https://example.com/\$i; done"
sleep 0.5
open_with open_url
key g
top=$(selected)
key d
half=$(selected)
assert_failure "d goes down half a page" test "$half" = "$top"
key u
assert_equals "and u back" "$top" "$(selected)"
key ctrl+d
assert_equals "ctrl+d is d" "$half" "$(selected)"
key ctrl+u
assert_equals "and ctrl+u is u" "$top" "$(selected)"
key f
key b
assert_equals "f and b do nothing" "$top" "$(selected)"
close_picker
run_in_pane "clear; echo ./lines.txt:7 ./gone.txt"
sleep 0.5
open_with open_path
key /
typed gone
key enter
assert_success "a missing path says so" shows "There's no"
key q
# enter ended the search, so one esc clears it
key esc
key /
typed ":7"
key enter
sleep 1
assert_equals "a path opens in a tab of its own" "lines.txt" "$(view here "$session" | jq -r '.windows[-1].label')"
close_picker
over dot-dev
open_with open_launcher
assert_success "the launchers are listed" comes_up btop
close_picker
mkdir -p "$FAKE_HOME/code/site.nvim"
open_with switch_session
key shift+n
sleep 0.7
key /
typed site
key enter
site_here() { grep -qw 'site\.nvim' <<<"$(names here)"; }
assert_success "N gives a session its dir's name, dot and all" wait_for 3 site_here
over dot-dev
open_with open_launcher
comes_up btop
key /
typed "neovim project"
key enter
comes_up "code/site.nvim"
key shift+g
assert_success "a launcher lists the extra project dirs too" shows "/notes"
key g
assert_equals "and the last picked first" "site.nvim" "$(basename "$(selected)")"
key enter
assert_success "and finds the session N made" comes_up "Already running"
close_picker
api here session.destroy "{\"session_id\":\"$(session_id here site.nvim)\"}" >/dev/null
open_with open_launcher
comes_up btop
key /
typed "neovim project"
key enter
comes_up "code/site.nvim"
key g
key enter
assert_success "and names one the same way" wait_for 5 site_here
close_picker
api here session.destroy "{\"session_id\":\"$(session_id here site.nvim)\"}" >/dev/null
open_with kill_session
key j
assert_success "the kill key asks" shows "Kill session 'dot-dev'?"
close_picker
new_session here halves
over halves
split_pane here "$session" "$pane" right-half
api here session.focus_block "{\"session_id\":\"$session\",\"block_id\":\"$split\"}" >/dev/null
open_with kill_pane
key j
assert_success "the pane's kill key asks about the pane" shows "Kill pane"
key y
wait_for 2 is_closed
assert_equals "and closes the focused one only" "$pane" \
    "$(view here "$session" | jq -r '[.windows[].layers[] | select(.kind == "tiled").blocks[].block_id] | join(" ")')"
over dot-dev

section "a list that doesn't fit"

for name in one two three four; do new_session here "$name"; done
open_switcher blocks
key g
assert_success "it says how many rows are below" shows "↓ "
assert_failure "and none above" shows "↑ "
key shift+g
assert_success "and above" shows "↑ "
assert_failure "with none below" shows "↓ "
close_picker

section "the watcher"

watcher_pid() { pgrep -f "$T/h/.*do --all .*/history/watcher.lua rex="; }
is_replaced() { [[ "$(watcher_pid)" =~ ^[0-9]+$ && "$(watcher_pid)" != "$old_watcher" ]]; }
wait_for 10 watcher_pid
old_watcher=$(watcher_pid)
rex_on here config reload >/dev/null
sleep 1
assert_equals "a config reload keeps the one running" "$old_watcher" "$(watcher_pid)"
session=$(session_id here alpha)
act reload_watcher
assert_success "its action starts one in its place" wait_for 5 is_replaced
pkill -f "$T/h/.*/history/watcher.lua"
no_watcher() { ! watcher_pid; }
wait_for 5 no_watcher
rex_on here config reload >/dev/null
assert_success "and a reload starts one when there's none" wait_for 5 watcher_pid

wait_for 10 pgrep -f "$T/h/.*watcher.lua host=there"
resize here "$session" "$pane" 101 31
there=$(session_id there gamma)
resize there "$there" "$(view there "$there" | jq -r '.windows[0].layers[0].blocks[0].block_id')" 101 31
assert_equals "visits are recorded on both servers" "$session $there" \
    "$(cut -f2 "$T/here/cache/rex/nav/history" 2>/dev/null | tail -2 | paste -sd' ' -)"

section "the last session"

over alpha
for name in $(names here); do
    [[ "$name" == alpha ]] || api here session.destroy "{\"session_id\":\"$(session_id here "$name")\"}" >/dev/null
done
open_with kill_session
key j
assert_success "the kill key asks about it too" shows "Kill session 'alpha'?"
key y
none_here() { [[ -z "$(names here)" ]]; }
assert_success "and kills it" wait_for 3 none_here

section "logs"

assert_equals "no lua errors" "" "$(grep -hE 'level=ERROR|\.lua:[0-9]+:' "$T"/*.log | cut -c1-300 || true)"

print_summary
[[ $FAIL -eq 0 ]]
