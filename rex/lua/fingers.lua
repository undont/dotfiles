-- letter hints to copy or open what is on a pane, set up like tmux-fingers in
-- tmux/tmux.conf.template. scripts/install/install-rex-fingers.sh installs the plugin

local dir = os.getenv("HOME") .. "/.config/rex/plugins/rex-fingers"
local binary = dir .. "/bin/rex-fingers"

if not rex.fs.exists(binary) then
    return
end

dofile(dir .. "/lua/rex-fingers/init.lua").setup({
    binary = binary,
    key = "`>space",
    -- "pane" and window_key both bind every letter to a lua function, for all typing in rex
    overlay = "float",
    window_key = false,
    shift_action = ":open:",
    keyboard_layout = "qwerty-homerow",
    extra = {
        [[[A-Z][A-Z0-9_]+-[0-9]+]],
        [[[a-zA-Z0-9.-]+(/[a-zA-Z0-9._-]+)+:[a-zA-Z0-9._-]+]],
        [[postgres(?:ql)?://\S+]],
        [[[❯$] (?<match>[a-zA-Z][\w.-]+( +\S+)+)]],
    },
})
