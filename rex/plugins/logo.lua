-- the art above the switcher's lists

local agents = require("panes")
local common = require("common")

local M = {}

M.HEIGHT = 5

local HEAD = {
    "⠀⠀⢠⣄⣼⣷⣶⣶⣶⣤⣄",
    "⠀⢶⣾⣿⣿⣿⣿⣿⣿⣿⣿⣷",
    "⠀⣼⣿⣿⡋⢙⣿⣿⣿⣿⡿⠋",
    "⢷⣴⣿⣿⣿⣿⣛⣛⠋⠉",
    "⠀⠙⠻⣿⣿⡿⠟⠋",
}

-- the head from rex's app icon
---@param colours theme.Colours
---@return string[]
function M.rex(colours)
    return common.gradient(HEAD, colours.cyan, colours.purple)
end

-- pi's own header logo, at twice its size
local SALMON, BLUE, YELLOW = "\27[38;2;228;138;122m", "\27[38;2;79;142;179m", "\27[38;2;234;182;93m"
local PI = {
    SALMON .. "██████" .. common.RESET,
    BLUE .. "██  " .. SALMON .. "██" .. common.RESET,
    BLUE .. "████  " .. YELLOW .. "██" .. common.RESET,
    BLUE .. "██    " .. YELLOW .. "██" .. common.RESET,
}

-- the openai knot, in the terminal's text colour
local CODEX = {
    "⠀⣠⢊⡩⠗⡒⢦⡀",
    "⡞⢹⢸⠖⠻⣍⡓⢇",
    "⢹⢬⣙⣦⠴⡇⣇⡼",
    "⠈⠳⠬⢴⣊⡡⠋",
}

---@param program string
---@param colours theme.Colours
---@return string[]
function M.program(program, colours)
    if program == "pi" then
        return PI
    end
    if program == "codex" then
        return CODEX
    end
    return agents.logo(program, colours.cyan, colours.green)
end

return M
