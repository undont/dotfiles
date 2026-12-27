-- drawing shared by the plugins: styles, sub-frames, borders

local M = {}

M.DIM = rex.tui.style({ dim = true })
-- the palette blue, which rex's accent matches
M.ACCENT = rex.tui.style({ fg = 4 })
M.ERROR = rex.tui.style({ fg = "#c07878" })
M.BRIGHT = rex.tui.style({ bold = true })

-- three dots for something running, lit one after another
---@param tick integer
---@return rex.Span[]
function M.working(tick)
    local dots = {}
    for i = 1, 3 do
        dots[i] = (i == tick % 3 + 1 and M.BRIGHT or M.DIM)("•")
    end
    return dots
end

-- the part of a frame at a 0-based offset
---@param x integer
---@param y integer
---@param width integer
---@param height integer
function M.sub(frame, x, y, width, height)
    local _, rest = frame:cut_top(y)
    rest = rest:cut_top(height)
    _, rest = rest:cut_left(x)
    return (rest:cut_left(width))
end

-- a list's row after the last is the first, and the one before the first the last
---@param index integer
---@param count integer
---@return integer 1 in an empty list
function M.wrapped(index, count)
    return count == 0 and 1 or (index - 1) % count + 1
end

-- a rounded border on the frame's edge, and the frame inside it
function M.border(frame, style)
    local width, height = frame.width, frame.height
    if width < 3 or height < 3 then
        return frame
    end
    local line = string.rep("─", width - 2)
    frame:print(1, 1, style("╭" .. line .. "╮"))
    for y = 2, height - 1 do
        frame:print(1, y, style("│"))
        frame:print(width, y, style("│"))
    end
    frame:print(1, height, style("╰" .. line .. "╯"))
    return M.sub(frame, 1, 1, width - 2, height - 2)
end

---@param y integer
---@param text string
function M.centred(frame, y, text)
    frame:print(math.max(0, math.floor((frame.width - rex.text.width(text)) / 2)) + 1, y, text)
end

-- what frame:hints draws: "key label", joined by " · "
---@param hints { key: string, label: string }[]
---@return integer
function M.hints_width(hints)
    local width = 3 * (#hints - 1)
    for _, hint in ipairs(hints) do
        width = width + rex.text.width(hint.key .. " " .. hint.label)
    end
    return width
end

-- the hints that fit, leaving out the first ones first
---@param hints { key: string, label: string }[]
---@param width integer
---@return { key: string, label: string }[]
function M.fitting(hints, width)
    while M.hints_width(hints) > width and #hints > 1 do
        table.remove(hints, 1)
    end
    return hints
end

---@param hints { key: string, label: string }[]
function M.centred_hints(frame, hints)
    local left = math.max(0, math.floor((frame.width - M.hints_width(hints)) / 2))
    M.sub(frame, left, 0, frame.width - left, 1):hints(hints)
end

-- lines of spans, from the one after skip
---@param lines table[][]
---@param skip? integer
function M.lines(frame, lines, skip)
    skip = skip or 0
    for y = 1, math.min(frame.height, #lines - skip) do
        local x = 1
        for _, span in ipairs(lines[skip + y]) do
            x = frame:print(x, y, span)
        end
    end
end

return M
