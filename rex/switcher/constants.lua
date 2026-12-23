-- names and paths shared by the config, the blocks and the scripts

local M = {}

M.PLUGIN = "com.dotfiles.switcher"
M.TERMINAL = "com.superlogical.terminal"
M.SHELL = "com.superlogical.terminal.shell"
-- the machine running the app, where other hosts go by their label
M.THIS_MACHINE = "this mac"
-- the label of every block that opens over a pane
M.PICKER_LABEL = "picker"

-- the folder switcher/ is in
M.ROOT = rex.fs.script_dir():match("^(.*)/")
M.CACHE = (os.getenv("XDG_CACHE_HOME") or (os.getenv("HOME") .. "/.cache")) .. "/rex"
-- the visits history/watcher.lua logs, for the most recent order
M.RECENT = M.CACHE .. "/recent"

-- the server's PATH has rex on linux but not on macOS, where it's in the app's
-- own directory
local APP_REX = os.getenv("HOME")
    .. "/Library/Application Support/com.superlogical.rex/RexServer/Versions/Current/Rex Server.app/Contents/MacOS/rex"
-- only on the machine running the app
M.HAS_APP = rex.fs.exists(APP_REX)
M.REX_BIN = M.HAS_APP and APP_REX or "rex"

return M
