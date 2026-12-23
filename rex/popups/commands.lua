-- commands run through the user's shell, for the PATH and EDITOR it sets

local constants = require("switcher.constants")

local M = {}

-- the server's PATH has no homebrew (no jq, and /usr/bin/env bash finds bash
-- 3.2), so the user's login shell loads it, as popup shells do. the server's
-- environment may not set SHELL, and on linux the shell can live outside /bin
-- (linuxbrew's zsh)
local LOGIN_SHELL = 's=${SHELL:-$(getent passwd "$(id -un)" 2>/dev/null | cut -d: -f7)}; '
    .. 'exec "${s:-/bin/zsh}" -lc \'exec "$@"\' sh "$@"'

---@param argv string[]
---@return string[]
local function login_command(argv)
    local command = { "/bin/sh", "-c", LOGIN_SHELL, "sh" }
    for _, arg in ipairs(argv) do
        table.insert(command, arg)
    end
    return command
end

-- $EDITOR comes from ~/.zshrc, which only an interactive shell reads. it can
-- have arguments
local EDIT = 's=${SHELL:-$(getent passwd "$(id -un)" 2>/dev/null | cut -d: -f7)}; '
    .. 'exec "${s:-/bin/zsh}" -ic \'eval "exec ${EDITOR:-nvim} $1 \\"\\$0\\""\' "$1" "$2"'

---@param path string
---@param line? string
---@return string[]
function M.edit_command(path, line)
    return { "/bin/sh", "-c", EDIT, "sh", path, line and "+" .. line or "" }
end

-- ~/.config/rex links to the repo's rex/
local REPO = rex.fs.realpath(constants.ROOT):match("^(.*)/")

---@param script string its path in the repo
---@param ... string
---@return string[]
function M.repo_script(script, ...)
    return login_command({ REPO .. "/" .. script, ... })
end

return M
