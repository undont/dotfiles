-- the active dotfiles theme's colours, for the switcher and the popups

local M = {}

-- ~/.config/rex links to the repo's rex/, so -P resolves to the repo root
local SCRIPT = [[
DOTFILES_ROOT=$(cd -P "$HOME/.config/rex/.." && pwd)
source "$DOTFILES_ROOT/scripts/fzf-theme.sh"
highlight=${FZF_DEFAULT_OPTS#*bg+:}
printf '%s\n' "${highlight%%,*}" "$TMUX_ACCENT_CYAN" "$TMUX_ACCENT_PURPLE" "$TMUX_ACCENT_GREEN"
]]

local CURRENT = (os.getenv("XDG_CONFIG_HOME") or (os.getenv("HOME") .. "/.config")) .. "/dotfiles/current-theme"

-- the last colours read, and when the theme had last been switched
local cached, cached_at

-- highlight is fzf's selected row. the others are nil when the theme can't be read
---@return switcher.Colours
function M.read()
    local current = rex.fs.stat(CURRENT)
    local switched_at = current and current.mtime
    if cached and cached_at == switched_at then
        return cached
    end
    local result = rex.exec({ "/bin/bash", "-c", SCRIPT })
    local values = {}
    for line in (result and result.stdout or ""):gmatch("([^\n]*)\n") do
        table.insert(values, line:match("^#%x%x%x%x%x%x$") or false)
    end
    local colours = {
        highlight = values[1] or "#2e2e2e",
        cyan = values[2] or nil,
        purple = values[3] or nil,
        green = values[4] or nil,
    }
    if values[1] then
        cached, cached_at = colours, switched_at
    end
    return colours
end

return M
