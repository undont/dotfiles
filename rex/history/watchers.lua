-- the running watcher.lua processes: one for this machine's server, which starts
-- one for each other host

local constants = require("switcher.constants")

local M = {}

local SCRIPT = constants.ROOT .. "/history/watcher.lua"

-- pgrep -f's match for a watcher with these arguments. rex's own path has a space
-- in it, so this starts after it
---@param args string an extended regex
---@return string
local function pattern(args)
    return "do --all " .. SCRIPT:gsub("[%.%[%]%*%^%$%+%?%(%)%{%}%|\\]", "\\%0") .. " " .. args
end

---@param args string
---@return boolean
local function is_running(args)
    local found = rex.exec({ "/usr/bin/pgrep", "-f", pattern(args) })
    return found ~= nil and found.ok
end

---@param command string[]
local function start(command)
    rex.exec.start(command, { detach = true, stdout = false, stderr = false })
end

local function run_home()
    start({ constants.REX_BIN, "do", "--all", SCRIPT, "rex=" .. constants.REX_BIN })
end

-- unless one is running, so a config reload doesn't start a second
function M.start_home()
    if not is_running("rex=") then
        run_home()
    end
end

---@param label string a rex.servers() one
function M.start_host(label)
    if not is_running("host=" .. label .. "$") then
        start({ constants.REX_BIN, "-S", label, "do", "--all", SCRIPT, "host=" .. label })
    end
end

function M.stop_all()
    rex.exec({ "/usr/bin/pkill", "-f", pattern("(rex|host)=") })
end

-- the ones it stops can still be exiting, so this doesn't check for them
function M.restart()
    M.stop_all()
    run_home()
end

return M
