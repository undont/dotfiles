-- the art above the switcher's lists

local colour = require("switcher.ui.colour")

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
    return colour.gradient(HEAD, colours.cyan, colours.purple)
end

-- pi's own header logo, at twice its size
local SALMON, BLUE, YELLOW = "\27[38;2;228;138;122m", "\27[38;2;79;142;179m", "\27[38;2;234;182;93m"
local PI = {
    SALMON .. "██████" .. colour.RESET,
    BLUE .. "██  " .. SALMON .. "██" .. colour.RESET,
    BLUE .. "████  " .. YELLOW .. "██" .. colour.RESET,
    BLUE .. "██    " .. YELLOW .. "██" .. colour.RESET,
}

-- the openai knot, in the terminal's text colour
local CODEX = {
    "⠀⣠⢊⡩⠗⡒⢦⡀",
    "⡞⢹⢸⠖⠻⣍⡓⢇",
    "⢹⢬⣙⣦⠴⡇⣇⡼",
    "⠈⠳⠬⢴⣊⡡⠋",
}

---@param program string
---@param cyan? string hex
---@param green? string hex
---@return string[]
local function art(program, cyan, green)
    cyan = cyan or "#8be9fd"
    local light_cyan, dark_cyan = colour.hex_fg(cyan), colour.hex_fg(colour.hex_dim(cyan, 65))
    green = colour.hex_fg(green or "#50fa7b")
    local clay = "\27[38;2;215;119;87m"
    local logos = {
        claude = {
            clay .. " ▐▛███▛█" .. colour.RESET,
            clay .. "▝▜██████▀" .. colour.RESET,
            clay .. " ▝▝   ▝▝" .. colour.RESET,
        },
        opencode = {
            "                                " .. light_cyan .. "▄" .. colour.RESET,
            dark_cyan
                .. "█▀▀█ █▀▀█ █▀▀█ █▀▀▄"
                .. colour.RESET
                .. " "
                .. light_cyan
                .. "█▀▀ █▀▀█ █▀▀█ █▀▀█"
                .. colour.RESET,
            dark_cyan
                .. "█  █ █  █ █▀▀▀ █  █"
                .. colour.RESET
                .. " "
                .. light_cyan
                .. "█   █  █ █  █ █▀▀▀"
                .. colour.RESET,
            dark_cyan
                .. "▀▀▀▀ █▀▀▀ ▀▀▀▀ ▀  ▀"
                .. colour.RESET
                .. " "
                .. light_cyan
                .. "▀▀▀ ▀▀▀▀ ▀▀▀▀ ▀▀▀▀"
                .. colour.RESET,
        },
        nvim = {
            green .. "            ▗" .. colour.RESET,
            green .. "▛▀▖▞▀▖▞▀▖▌ ▌▄ ▛▚▀▖" .. colour.RESET,
            green .. "▌ ▌▛▀ ▌ ▌▐▐ ▐ ▌▐ ▌" .. colour.RESET,
            green .. "▘ ▘▝▀▘▝▀  ▘ ▀▘▘▝ ▘" .. colour.RESET,
        },
    }
    return logos[program] or {}
end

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
    return art(program, colours.cyan, colours.green)
end

return M
