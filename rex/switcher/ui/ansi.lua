-- terminal output as styled rex.tui spans

local M = {}

---@class ansi.Attrs
---@field fg? string|integer
---@field bg? string|integer
---@field [string] boolean|string|integer|nil

local ON = { [1] = "bold", [2] = "dim", [3] = "italic", [4] = "underline", [7] = "reverse", [9] = "strikethrough" }
local OFF = {
    [22] = { "bold", "dim" },
    [23] = { "italic" },
    [24] = { "underline" },
    [27] = { "reverse" },
    [29] = { "strikethrough" },
    [39] = { "fg" },
    [49] = { "bg" },
}

---@param code integer
---@return string? field, integer? colour
local function basic_colour(code)
    if code >= 30 and code <= 37 then
        return "fg", code - 30
    elseif code >= 40 and code <= 47 then
        return "bg", code - 40
    elseif code >= 90 and code <= 97 then
        return "fg", code - 90 + 8
    elseif code >= 100 and code <= 107 then
        return "bg", code - 100 + 8
    end
end

-- the colour after a 38, 48 or 58, and the index of its last code
---@param codes integer[]
---@param i integer
---@return string|integer|nil colour, integer last
local function extended_colour(codes, i)
    if codes[i + 1] == 5 then
        return codes[i + 2], i + 2
    end
    if codes[i + 1] == 2 and codes[i + 4] then
        return string.format("#%02x%02x%02x", codes[i + 2], codes[i + 3], codes[i + 4]), i + 4
    end
    return nil, #codes
end

---@param attrs ansi.Attrs
---@param params string
---@return ansi.Attrs
local function apply_sgr(attrs, params)
    local next_attrs = {}
    for name, value in pairs(attrs) do
        next_attrs[name] = value
    end
    -- 4:3 is an underline shape, and 4:0 is no underline
    params = params:gsub("4:0", "24"):gsub("4:%d", "4"):gsub(":", ";")
    local codes = {}
    for code in (params .. ";"):gmatch("(%d*);") do
        table.insert(codes, tonumber(code) or 0)
    end
    local i = 1
    while i <= #codes do
        local code = codes[i]
        if code == 0 then
            next_attrs = {}
        elseif code == 38 or code == 48 or code == 58 then
            local colour, last = extended_colour(codes, i)
            if code ~= 58 then
                next_attrs[code == 38 and "fg" or "bg"] = colour
            end
            i = last
        elseif ON[code] then
            next_attrs[ON[code]] = true
        elseif OFF[code] then
            for _, name in ipairs(OFF[code]) do
                next_attrs[name] = nil
            end
        else
            local field, colour = basic_colour(code)
            if field then
                next_attrs[field] = colour
            end
        end
        i = i + 1
    end
    return next_attrs
end

-- osc strings and every csi sequence but sgr are dropped; cursor-forward
-- stands for blank cells
---@param text string
---@return string
local function only_sgr(text)
    text = text:gsub("\27%][^\7\27]*\7", ""):gsub("\27%][^\27]*\27\\", "")
    text = text:gsub("\27%[(%d*)C", function(n)
        return string.rep(" ", tonumber(n) or 1)
    end)
    text = text:gsub("\27%[[%d;:?]*[A-Za-ln-z]", "")
    return (text:gsub("\r", ""))
end

-- each line as a list of spans; a style carries over to the next line
---@param text string
---@return table[][]
function M.lines(text)
    local lines = {}
    local attrs = {}
    local style = rex.tui.style(attrs)
    for line in (only_sgr(text) .. "\n"):gmatch("([^\n]*)\n") do
        local spans, at = {}, 1
        while at <= #line do
            local from, to, params = line:find("\27%[([%d;:]*)m", at)
            local chunk = line:sub(at, (from or #line + 1) - 1)
            if chunk ~= "" then
                table.insert(spans, style(chunk))
            end
            if not from then
                break
            end
            attrs = apply_sgr(attrs, params)
            style = rex.tui.style(attrs)
            at = to + 1
        end
        table.insert(lines, spans)
    end
    return lines
end

return M
