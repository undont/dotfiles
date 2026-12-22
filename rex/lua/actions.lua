-- custom actions and their keys: pickers, y/n kills, duplicate tab

local layers = require("layers")
local hosts = require("hosts")
local action, picker, run_pick = layers.action, layers.picker, hosts.run_pick

---@param allowed fun(ctx: table): boolean
---@param run fun(ctx: table)
local function only_if(allowed, run)
    return function(ctx)
        if allowed(ctx) then
            run(ctx)
        end
    end
end

-- pickers that list this server's sessions only, so they do nothing over a
-- session on another host (ctx.server set)
---@param run fun(ctx: table)
local function home_only(run)
    return only_if(function(ctx)
        return not ctx.server
    end, run)
end

-- run from the command palette; the switcher (lua/switcher.lua) has their keys
---@param name string
---@param title string
---@param run fun(ctx: table)
local function unbound(name, title, run)
    rex.action({ name = name, title = title, run = run })
end

unbound("pick_session", "Pick Session (fzf)", home_only(picker("pick-session.sh", 0.9)))
unbound("pick_window", "Pick Tab (fzf)", home_only(picker("pick-window.sh", 0.9)))
action("`>p", "pick_launcher", "Pick Launcher (fzf)", picker("pick-launcher.sh", 0.6))
action("`>u", "pick_url", "Open URL from Scrollback (fzf)", picker("pick-url.sh", 0.9))
action("`>e", "pick_path", "Yank Path from Scrollback (fzf)", picker("pick-path.sh", 0.9))

unbound("pick_nvim", "Pick Nvim (fzf)", home_only(picker("pick-agents.sh", 0.9, { "nvim" })))
unbound("pick_claude", "Pick Claude (fzf)", home_only(picker("pick-agents.sh", 0.9, { "claude" })))
unbound("pick_codex", "Pick Codex (fzf)", home_only(picker("pick-agents.sh", 0.9, { "codex" })))
unbound("pick_opencode", "Pick OpenCode (fzf)", home_only(picker("pick-agents.sh", 0.9, { "opencode" })))
unbound("pick_pi", "Pick Pi (fzf)", home_only(picker("pick-agents.sh", 0.9, { "pi" })))
action("`>t", "pick_theme", "Pick Theme (fzf)", picker("pick-theme.sh", { 0.5, 0.6 }))
action("`>shift+p", "pick_procs", "Process List (fzf)", home_only(picker("pick-procs.sh", 0.9)))

-- a copy of the current tab: layout, directories and scrollback
action("alt+shift+d", "duplicate_tab", "Duplicate Tab", function(ctx)
    if not ctx.block_id or layers.is_picker(ctx.block_id) then
        return
    end
    run_pick({
        "cmd=tabs.duplicate",
        "client=" .. ctx.client_id,
        "session=" .. ctx.session_id,
        "block=" .. ctx.block_id,
    }, ctx.server)
end)

-- kills ask y/n first, like the tmux binds. the last session and a session's
-- last tab can't be killed, so those keys do nothing rather than open a popup
local confirm = { 0.35, 0.20 }

-- the session's own host: rex.call alone lists this server's sessions
local function several_sessions(ctx)
    local server = rex
    if ctx.server then
        server = rex.server(ctx.server)
    end
    return #server.call("session.list", {}).sessions > 1
end

local function several_tabs()
    return #rex.session.view({}).windows > 1
end

action(
    "alt+q",
    "kill_session",
    "Kill Session…",
    only_if(several_sessions, picker("confirm-kill.sh", confirm, { "session" }))
)
action("alt+x", "kill_tab", "Kill Tab…", only_if(several_tabs, picker("confirm-kill.sh", confirm, { "tab" })))
action("alt+s", "kill_pane", "Kill Pane…", picker("confirm-kill.sh", confirm, { "pane" }))
