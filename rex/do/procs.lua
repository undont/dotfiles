-- the process pickers' rows and actions: commands running in rex panes, and
-- the last hour's finished ones, from what cmd-alert-hook.zsh records under
-- _CMD_REX_DIR (running/, finished, suppress/)

local common = require("common")

local M = {}

local DIR = common.CACHE .. "/procs"
local RUNNING = DIR .. "/running"
local FINISHED = DIR .. "/finished"
local SUPPRESS = DIR .. "/suppress"
local FINISHED_MAX_AGE = 3600
local FINISHED_MAX_SHOW = 20
local FINISHED_MAX_KEEP = 200

-- glyphs and colours match tmux/scripts/_lib/alerts.sh
M.GLYPHS = {
    running = { "●", "#d8a657" },
    done = { "✓", "#7aab88" },
    failed = { "✗", "#c07878" },
    stopped = { "⊘", "#8a8f98" },
}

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

local function lines(text)
    local out = {}
    for line in (text or ""):gmatch("[^\n]+") do
        table.insert(out, line)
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
---@field name fun(): string "session:tab", by name; looked up on first use, since it can cost a process call

---@return table<string, procs.Place> where by block id
---@return boolean complete false when a session couldn't be read
local function places()
    local found, complete = {}, true
    for _, session in ipairs(common.sessions()) do
        local view = common.view(session.session_id)
        complete = complete and view ~= nil
        for tab, window in ipairs(view and view.windows or {}) do
            local name
            local function tab_name()
                name = name or (session.label .. ":" .. common.tab_name(session.session_id, window))
                return name
            end
            for pane, block in ipairs(common.layout_blocks(common.tiled_layout(window))) do
                found[block] = {
                    session = session.session_id,
                    window = window,
                    position = string.format("%s:%d.%d", session.label, tab, pane),
                    name = tab_name,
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
    for _, pid in ipairs(lines(result and result.stdout)) do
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
    local listing = rex.exec({ "ls", RUNNING })
    local records, shells = {}, {}
    for _, name in ipairs(lines(listing and listing.ok and listing.stdout or "")) do
        local f = fields((common.read_file(RUNNING .. "/" .. name) or ""):gsub("\n$", ""))
        table.insert(records, { path = RUNNING .. "/" .. name, block = f[1], start = f[2], shell = f[3], label = f[4] })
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
    for _, line in ipairs(lines(common.read_file(FINISHED))) do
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
    local tmp = FINISHED .. ".tmp"
    common.write_file(tmp, table.concat(kept))
    os.rename(tmp, FINISHED)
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
    if complete and #records ~= #lines(common.read_file(FINISHED)) then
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

-- rows starting with a tab are the header
local function header()
    local legend = string.format(
        "  %s running  %s done  %s failed  %s stopped",
        common.paint(M.GLYPHS.running),
        common.paint(M.GLYPHS.done),
        common.paint(M.GLYPHS.failed),
        common.paint(M.GLYPHS.stopped)
    )
    for _, line in ipairs({ "", legend, "" }) do
        common.out("\t\t\t\t\t" .. line)
    end
end

-- rows are block_id, session_id, window_id, type (run or done), finish epoch
-- (0 for a running row) and display
function M.list()
    header()
    for _, entry in ipairs(entries()) do
        local age = entry.seconds and common.elapsed(entry.seconds) or "·"
        local display = table.concat({
            common.paint(M.GLYPHS[state(entry)]),
            entry.place.name(),
            entry.label,
            entry.type == "run" and age or "(" .. age .. " ago)",
        }, "  ")
        local place = entry.place
        local row = { entry.block, place.session, place.window.window_id, entry.type, entry.epoch, display }
        common.out(table.concat(row, "\t"))
    end
end

-- the same as plain data, for the switcher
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
            age = entry.seconds and common.elapsed(entry.seconds) or "",
        })
    end
    return rows
end

function M.select(args)
    if args.session == "" then
        return
    end
    common.jump(args.session, args.window, args.block)
end

local function write_to(session_id, block_id, data)
    common.view(session_id)
    local args = common.block_args(session_id, block_id)
    args.data = data
    rex.block.call(common.TERMINAL, "write", args)
end

-- x: interrupt a running command, or drop a finished row. the suppress marker
-- stops precmd recording the interrupted command as finished
function M.dismiss(args)
    local key = block_key(args.block)
    if args.type == "run" then
        if args.session == "" then
            return
        end
        rex.exec({ "mkdir", "-p", SUPPRESS })
        common.write_file(SUPPRESS .. "/" .. key, "")
        write_to(args.session, args.block, "\3")
        os.remove(RUNNING .. "/" .. key)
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

-- drop a pane's finished rows once it's focused; recent.lua asks for it
function M.clear_block(block)
    local text = common.read_file(FINISHED)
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

-- r/R: type a finished command into its pane, and with mode=exec run it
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
            write_to(args.session, args.block, entry.command)
            if args.mode == "exec" then
                write_to(args.session, args.block, "\r")
            end
            return
        end
    end
end

return M
