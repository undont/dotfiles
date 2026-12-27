-- the art above the switcher's lists

local colour = require("switcher.ui.colour")

local M = {}

-- rows an art gets; rex's own is one taller and goes in the blank row above too
M.HEIGHT = 4

local HEAD = {
    "⠀⠀⢠⣄⣼⣷⣶⣶⣶⣤⣄",
    "⠀⢶⣾⣿⣿⣿⣿⣿⣿⣿⣿⣷",
    "⠀⣼⣿⣿⡋⢙⣿⣿⣿⣿⡿⠋",
    "⢷⣴⣿⣿⣿⣿⣛⣛⠋⠉",
    "⠀⠙⠻⣿⣿⡿⠟⠋",
}

-- palette slots for the head's lines: cyan, blue, magenta
local BANDS = { 6, 6, 4, 5, 5 }

-- the head from rex's app icon
---@param colours switcher.Colours
---@return string[]
function M.rex(colours)
    if colours.cyan and colours.purple then
        return colour.gradient(HEAD, colours.cyan, colours.purple)
    end
    local lines = {}
    for i, line in ipairs(HEAD) do
        lines[i] = colour.fg(BANDS[i]) .. line .. colour.RESET
    end
    return lines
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
    local light_cyan = colour.fg(cyan or 6)
    local dark_cyan = cyan and colour.fg(colour.hex_dim(cyan, 65)) or "\27[2m" .. light_cyan
    green = colour.fg(green or 2)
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
---@param colours switcher.Colours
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
