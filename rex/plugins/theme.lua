-- colours from the active dotfiles theme, for what the terminal palette lacks

local M = {}

-- ~/.config/rex links to the repo's rex/, so -P resolves to the repo root
local SCRIPT = [[
DOTFILES_ROOT=$(cd -P "$HOME/.config/rex/.." && pwd)
source "$DOTFILES_ROOT/scripts/fzf-theme.sh"
highlight=${FZF_DEFAULT_OPTS#*bg+:}
printf '%s\n' "${highlight%%,*}" "$TMUX_ACCENT_CYAN" "$TMUX_ACCENT_PURPLE" "$TMUX_ACCENT_GREEN"
]]

---@class theme.Colours
---@field highlight string the fzf pickers' selected row
---@field cyan? string nil when the theme can't be read, as are the rest
---@field purple? string
---@field green? string

---@return theme.Colours
function M.read()
    local result = rex.exec({ "/bin/bash", "-c", SCRIPT })
    local values = {}
    for line in (result and result.stdout or ""):gmatch("([^\n]*)\n") do
        table.insert(values, line:match("^#%x%x%x%x%x%x$") or false)
    end
    return {
        highlight = values[1] or "#2e2e2e",
        cyan = values[2] or nil,
        purple = values[3] or nil,
        green = values[4] or nil,
    }
end

return M
