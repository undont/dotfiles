-- the process view's rows and actions: commands running in rex panes, and
-- the last hour's finished ones, from what cmd-alert-hook.zsh records under
-- _CMD_REX_DIR (running/, finished, stopped/)

local constants = require("switcher.constants")
local files = require("switcher.files")
local server = require("switcher.server")

local M = {}

local DIR = constants.CACHE .. "/procs"
local RUNNING = DIR .. "/running"
local FINISHED = DIR .. "/finished"
local STOPPED = DIR .. "/stopped"
local FINISHED_MAX_AGE = 3600
local RESTART_SECONDS = 5
local FINISHED_MAX_SHOW = 20
local FINISHED_MAX_KEEP = 200

-- a shell reports a signal death as 128+N, an interruption rather than a failure
local function exit_state(code)
    if code > 128 then
        return "stopped"
    end
    return code == 0 and "done" or "failed"
end

local function fields(line)
    local out = {}
    for field in (line .. "\t"):gmatch("([^\t]*)\t") do
        table.insert(out, field)
    end
    return out
end

local function block_key(block)
    return (block:gsub("^block:", ""))
end

---@class procs.Place where a tiled block is now
---@field session string
---@field window rex.Window
---@field position string "session:tab.pane", by number

---@return table<string, procs.Place> where by block id
---@return boolean complete false when a session couldn't be read
local function places()
    local found, complete = {}, true
    for _, session in ipairs(server.sessions(rex)) do
        local view = server.attach(rex, session.session_id)
        complete = complete and view ~= nil
        for tab, window in ipairs(view and view.windows or {}) do
            for pane, block in ipairs(server.tiled_blocks(window)) do
                found[block] = {
                    session = session.session_id,
                    window = window,
                    position = string.format("%s:%d.%d", session.label, tab, pane),
                }
            end
        end
    end
    return found, complete and next(found) ~= nil
end

---@param pids string[]
---@return table<string, boolean>
local function living(pids)
    local alive = {}
    if #pids == 0 then
        return alive
    end
    local script = 'for pid; do kill -0 "$pid" 2>/dev/null && echo "$pid"; done; true'
    local result = rex.exec({ "/bin/sh", "-c", script, "sh", unpack(pids) })
    for pid in (result and result.stdout or ""):gmatch("%d+") do
        alive[pid] = true
    end
    return alive
end

---@class procs.Entry
---@field type "run"|"done"
---@field block string
---@field label string
---@field place procs.Place
---@field seconds? integer how long it has run, or since it finished
---@field epoch integer when it finished, 0 for a running one
---@field exit? integer

-- most recently started first. an entry is dropped when its pane is gone or
-- its shell died before precmd could
---@return procs.Entry[]
local function running_entries(where, complete, now)
    local records, shells = {}, {}
    for _, file in ipairs(rex.fs.list(RUNNING) or {}) do
        local path = RUNNING .. "/" .. file.name
        local f = fields((rex.fs.read(path) or ""):gsub("\n$", ""))
        table.insert(records, { path = path, block = f[1], start = f[2], shell = f[3], label = f[4] })
        table.insert(shells, f[3] or "")
    end
    local alive = living(shells)
    local entries = {}
    for _, record in ipairs(records) do
        local place = where[record.block]
        if place and alive[record.shell] then
            local start = tonumber(record.start) or 0
            table.insert(entries, {
                type = "run",
                block = record.block,
                label = record.label or "",
                place = place,
                seconds = start > 0 and math.max(0, now - start) or nil,
                epoch = 0,
            })
        elseif complete then
            os.remove(record.path)
        end
    end
    table.sort(entries, function(a, b)
        return (a.seconds or 0) < (b.seconds or 0)
    end)
    return entries
end

-- the finished file's rows within FINISHED_MAX_AGE, newest first
local function finished_records(now)
    local entries = {}
    for _, line in ipairs(files.read_lines(FINISHED)) do
        local f = fields(line)
        local epoch = tonumber(f[1])
        if epoch and now - epoch <= FINISHED_MAX_AGE then
            table.insert(entries, {
                epoch = epoch,
                exit = tonumber(f[2]) or 0,
                block = f[3] or "",
                label = f[4] or "",
                command = f[5] or "",
                line = line,
            })
        end
    end
    table.sort(entries, function(a, b)
        return a.epoch > b.epoch
    end)
    return entries
end

local function write_finished(entries)
    local kept = {}
    for _, entry in ipairs(entries) do
        table.insert(kept, entry.line .. "\n")
    end
    files.write(FINISHED, table.concat(kept))
end

-- the finished history; the file is trimmed to the newest FINISHED_MAX_KEEP
-- rows within the age limit whose pane is still open
---@return procs.Entry[]
local function finished_entries(where, complete, now)
    local records = {}
    for _, record in ipairs(finished_records(now)) do
        if where[record.block] and #records < FINISHED_MAX_KEEP then
            table.insert(records, record)
        end
    end
    if complete and #records ~= #files.read_lines(FINISHED) then
        write_finished(records)
    end
    local entries = {}
    for i = 1, math.min(#records, FINISHED_MAX_SHOW) do
        local record = records[i]
        table.insert(entries, {
            type = "done",
            block = record.block,
            label = record.label,
            place = where[record.block],
            seconds = math.max(0, now - record.epoch),
            epoch = record.epoch,
            exit = record.exit,
        })
    end
    return entries
end

-- running, then finished
---@return procs.Entry[]
local function entries()
    local now = os.time()
    local where, complete = places()
    local all = running_entries(where, complete, now)
    for _, entry in ipairs(finished_entries(where, complete, now)) do
        table.insert(all, entry)
    end
    return all
end

---@param entry procs.Entry
---@return "running"|"done"|"failed"|"stopped"
local function state(entry)
    return entry.type == "run" and "running" or exit_state(entry.exit)
end

-- as plain data
---@return table[]
function M.rows()
    local rows = {}
    for _, entry in ipairs(entries()) do
        table.insert(rows, {
            type = entry.type,
            state = state(entry),
            block = entry.block,
            session = entry.place.session,
            window = entry.place.window,
            place = entry.place.position,
            label = entry.label,
            epoch = entry.epoch,
            seconds = entry.seconds,
            exit = entry.exit,
        })
    end
    return rows
end

local function write_to(session_id, block_id, data)
    server.attach(rex, session_id)
    server.terminal(rex, session_id, block_id, "write", { data = data })
end

---@param key string
---@return string? shell its pid
---@return string? command nil from a shell older than the field
local function running_record(key)
    local text = rex.fs.read(RUNNING .. "/" .. key)
    local f = fields((text or ""):gsub("\n$", ""))
    return f[3], f[5]
end

-- the marker has precmd record the command as stopped
local function mark_stopped(key)
    files.write(STOPPED .. "/" .. key, "")
end

-- x: interrupt a running command, or drop a finished row
function M.dismiss(args)
    if args.type == "run" then
        if args.session == "" then
            return
        end
        mark_stopped(block_key(args.block))
        write_to(args.session, args.block, "\3")
        return
    end
    local epoch, kept = tonumber(args.epoch), {}
    for _, entry in ipairs(finished_records(os.time())) do
        if not (entry.epoch == epoch and entry.block == args.block) then
            table.insert(kept, entry)
        end
    end
    write_finished(kept)
end

-- the shell's terminal says which process group is in the foreground: the whole
-- command, or the shell itself at its prompt
local FOREGROUND_GROUP = [[
group=$(ps -o tpgid= -p "$1" | tr -d ' ')
own=$(ps -o pgid= -p "$1" | tr -d ' ')
[ "${group:-0}" -gt 1 ] && [ "$group" != "$own" ] && echo "$group"
]]

---@param shell string its pid
---@return string?
local function foreground_group(shell)
    local result = rex.exec({ "/bin/sh", "-c", FOREGROUND_GROUP, "sh", shell })
    return result and result.stdout:match("%d+")
end

---@param group? string
---@return boolean
local function group_alive(group)
    local result = group and rex.exec({ "/bin/sh", "-c", 'kill -s 0 -- "-$1"', "sh", group })
    return result and result.ok or false
end

-- zsh turns bracketed paste on when it starts reading a line, and so do some programs
local function at_prompt(session_id, block_id)
    local fg = server.foreground(rex, session_id, block_id)
    if not fg or not server.is_shell(fg) then
        return false
    end
    local reply = server.terminal(rex, session_id, block_id, "modes")
    for _, mode in ipairs(reply and reply.modes or {}) do
        if mode.name == "bracketed_paste" then
            return mode.set
        end
    end
    return false
end

---@param deadline number
local function wait_for_prompt(session_id, block_id, deadline)
    while not at_prompt(session_id, block_id) and rex.time.monotonic() <= deadline do
        rex.sleep(0.05)
    end
end

-- SIGKILL if it outlives SIGTERM. dash only takes a group after -s
local KILL_GROUP = [[
kill -s TERM -- "-$1" || exit 0
for _ in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20; do
    kill -s 0 -- "-$1" 2>/dev/null || exit 0
    sleep 0.1
done
kill -s KILL -- "-$1"
]]

-- X: kill a running command. in the background, since it can take a while
function M.kill(args)
    local key = block_key(args.block)
    local shell = running_record(key)
    local group = shell and foreground_group(shell)
    if not group then
        return
    end
    mark_stopped(key)
    rex.exec.start({ "/bin/sh", "-c", KILL_GROUP, "sh", group }, { detach = true, stdout = false, stderr = false })
end

-- drop a pane's finished rows once it's focused; history/watcher.lua asks for it
function M.clear_block(block)
    local text = rex.fs.read(FINISHED)
    if not text or not text:find(block, 1, true) then
        return
    end
    local kept = {}
    for _, entry in ipairs(finished_records(os.time())) do
        if entry.block ~= block then
            table.insert(kept, entry)
        end
    end
    write_finished(kept)
end

-- r on a running command: interrupt it, then run it again. a dev server can
-- outlive the command that started it and reset the terminal as it exits, which
-- loses what was typed, so its whole group has to be gone and the shell reading.
-- errors are shown in the switcher
function M.restart(args)
    local key = block_key(args.block)
    local shell, command = running_record(key)
    if not shell then
        error("It's no longer running.", 0)
    end
    if not command or command == "" then
        error("Its shell is too old to restart it. Run exec zsh there once it's stopped.", 0)
    end
    local group = foreground_group(shell)
    M.dismiss(args)
    local deadline = rex.time.monotonic() + RESTART_SECONDS
    while running_record(key) or group_alive(group) do
        if rex.time.monotonic() > deadline then
            error("It's still running. X kills it.", 0)
        end
        rex.sleep(0.05)
    end
    wait_for_prompt(args.session, args.block, deadline)
    write_to(args.session, args.block, command .. "\r")
    M.clear_block(args.block)
end

-- ctrl+c drops what's typed at the prompt, in either of zsh's vi modes, but a new prompt
-- takes a moment to start
local PROMPT_SECONDS = 0.2

-- r on a finished command: run it again in its pane. errors are shown in the switcher
function M.rerun(args)
    if args.type ~= "done" or args.session == "" then
        return
    end
    local epoch = tonumber(args.epoch)
    for _, entry in ipairs(finished_records(os.time())) do
        if entry.epoch == epoch and entry.block == args.block then
            if entry.command == "" then
                return
            end
            server.attach(rex, args.session)
            if not at_prompt(args.session, args.block) then
                error("Something else is running in its pane.", 0)
            end
            write_to(args.session, args.block, "\3")
            rex.sleep(PROMPT_SECONDS)
            wait_for_prompt(args.session, args.block, rex.time.monotonic() + RESTART_SECONDS)
            write_to(args.session, args.block, entry.command .. "\r")
            return
        end
    end
end

return M
