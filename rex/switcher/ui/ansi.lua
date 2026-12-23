-- terminal output as styled rex.tui spans

local M = {}

-- where a program puts a cell of a kitty image, followed by up to three zero-width
-- marks. the image isn't in the terminal's output, so a dim block stands for it
local IMAGE_CELL = "\244\142\187\174"
local MAX_MARKS = 3
local IMAGE_BLOCK = rex.tui.style({ dim = true })("░")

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

---@param text string
---@param at integer
---@return integer the first byte after the marks
local function skip_marks(text, at)
    for _ = 1, MAX_MARKS do
        local mark = text:match("^[\194-\244][\128-\191]+", at)
        if not mark or rex.text.width(mark) > 0 then
            break
        end
        at = at + #mark
    end
    return at
end

---@param spans table[]
---@param text string
---@param style fun(text: string): table
local function add_spans(spans, text, style)
    local at = 1
    while at <= #text do
        local image = text:find(IMAGE_CELL, at, true)
        local before = text:sub(at, (image or #text + 1) - 1)
        if before ~= "" then
            table.insert(spans, style(before))
        end
        if not image then
            return
        end
        table.insert(spans, IMAGE_BLOCK)
        at = skip_marks(text, image + #IMAGE_CELL)
    end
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
            add_spans(spans, line:sub(at, (from or #line + 1) - 1), style)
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
