-- key bindings for rex's own actions, migrated from tmux (prefix `) and ghostty.
-- ctrl+s and ctrl+o are zle widgets in ~/.zshrc

local DIRECTIONS = { h = "left", j = "down", k = "up", l = "right" }

---@param key string
---@param data string
local function write(key, data)
    rex.bind(key, "com.superlogical.terminal.write", { data = data })
end

-- terminal input
-- rex encodes modified enter as \e[27;<mod>;13~, which zsh leaks as text
write("shift+enter", "\27\r")
write("ctrl+enter", "\27[13;5u")
write("ctrl+shift+enter", "\27[13;6u")
-- rex's default sends ctrl+u, which scrolls claude code; this is ghostty's ctrl+backspace
write("cmd+backspace", "\27[127;5u")
-- ghostty's ctrl+home/end, which zsh binds to line start/end
write("cmd+up", "\27[1;5H")
write("cmd+down", "\27[1;5F")

rex.bind("`>`", "pane.send_key", { key = "`" })
rex.bind("`>ctrl+b", "pane.send_key", { key = "ctrl+b" })

-- prompts; the marks come from POWERLEVEL9K_TERM_SHELL_INTEGRATION in ~/.p10k.zsh
rex.bind("cmd+shift+up", "client.prompt.previous")
rex.bind("cmd+shift+down", "client.prompt.next")

-- tabs
rex.bind("cmd+[", "client.tab.previous")
rex.bind("cmd+]", "client.tab.next")
for _, mods in ipairs({ "alt+", "alt+shift+" }) do
    rex.bind(mods .. "[", "client.tab.move", { direction = "backward" })
    rex.bind(mods .. "]", "client.tab.move", { direction = "forward" })
end

-- panes
for key, direction in pairs(DIRECTIONS) do
    rex.bind("alt+" .. key, "pane.focus", { direction = direction })
    rex.bind("shift+cmd+" .. key, "pane.focus", { direction = direction })
    rex.bind("alt+shift+" .. key, "pane.resize", { amount = 5, direction = direction })
    rex.bind("alt+shift+cmd+" .. key, "pane.move", { direction = direction })
end
rex.bind("ctrl+,", "pane.focus", { direction = "left" })
rex.bind("ctrl+.", "pane.focus", { direction = "down" })

rex.bind("alt+\\", "pane.split", { direction = "right" })
rex.bind("alt+'", "pane.split", { direction = "left" })
rex.bind("alt+-", "pane.split", { direction = "down" })
rex.bind("alt+=", "pane.split", { direction = "up" })

rex.bind("`>shift+e", "pane.move_to_new_tab")
rex.bind("alt+shift+0", "pane.balance")

-- copy mode, as well as the default cmd+shift+c
rex.bind("`>v", "pane.copy_mode.enter")
rex.bind("copy/m", "pane.copy_mode.move", { to = "line_first_non_blank" })
rex.bind("copy/shift+m", "pane.copy_mode.move", { to = "line_end" })
rex.bind("copy/u", "pane.copy_mode.move", { to = "half_page_up" })
rex.bind("copy/d", "pane.copy_mode.move", { to = "half_page_down" })

-- app
rex.bind("cmd+p", "session.switch")
rex.bind("cmd+j", "session.switch")
rex.bind("cmd+k", "pane.go_to")
rex.bind("cmd+l", "pane.view_activity")
rex.bind("cmd+\\", "client.sidebar.toggle")
rex.bind("cmd+shift+r", "client.config.reload")
