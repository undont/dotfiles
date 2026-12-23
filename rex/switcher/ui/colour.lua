-- colours as terminal escapes

local M = {}

M.RESET = "\27[0m"

---@param value string|integer hex, or a slot of the terminal's palette
---@return string
function M.fg(value)
    if type(value) == "number" then
        return string.format("\27[38;5;%dm", value)
    end
    return string.format(
        "\27[38;2;%d;%d;%dm",
        tonumber(value:sub(2, 3), 16),
        tonumber(value:sub(4, 5), 16),
        tonumber(value:sub(6, 7), 16)
    )
end

-- a hex colour at pct percent brightness
---@param hex string
---@param pct integer
---@return string
function M.hex_dim(hex, pct)
    local function channel(i)
        return math.floor(tonumber(hex:sub(i, i + 1), 16) * pct / 100)
    end
    return string.format("#%02x%02x%02x", channel(2), channel(4), channel(6))
end

---@param lines string[]
---@param from string hex, the first line's colour
---@param to string hex, the last line's
---@return string[]
function M.gradient(lines, from, to)
    local painted = {}
    for i, line in ipairs(lines) do
        local function mix(at)
            local a, b = tonumber(from:sub(at, at + 1), 16), tonumber(to:sub(at, at + 1), 16)
            return math.floor(a + (b - a) * (i - 1) / (#lines - 1))
        end
        local colour = string.format("#%02x%02x%02x", mix(2), mix(4), mix(6))
        painted[i] = M.fg(colour) .. line .. M.RESET
    end
    return painted
end

return M
