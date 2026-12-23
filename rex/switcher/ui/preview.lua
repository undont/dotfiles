-- draws the screens of one pane, or of a whole tab laid out as the app shows it.
-- cells can't be scaled, so a pane larger than its box is cropped

local ansi = require("switcher.ui.ansi")
local frames = require("switcher.ui.frames")

local M = {}

local DIM, ACCENT = frames.DIM, frames.ACCENT
local PILL_HEIGHT = 3
local PILL_MAX_WIDTH = 30

-- parses each box's screen once, so a redraw doesn't
---@param boxes screens.Box[]
---@return screens.Box[]
function M.parse(boxes)
    for _, box in ipairs(boxes) do
        box.lines = ansi.lines(box.text or "")
    end
    return boxes
end

---@param fraction number
---@param cells integer
---@return integer
local function to_cells(fraction, cells)
    return math.floor(fraction * cells + 0.5)
end

-- the middle of area, sized for a terminal and its border
---@param columns integer
---@param rows integer
local function centred(area, columns, rows)
    local width, height = math.min(columns + 2, area.width), math.min(rows + 2, area.height)
    local x, y = math.floor((area.width - width) / 2), math.floor((area.height - height) / 2)
    return frames.sub(area, x, y, width, height)
end

---@param title? string
local function draw_box(frame, box, style, title)
    local x, y = to_cells(box.rect[1], frame.width), to_cells(box.rect[2], frame.height)
    local right = to_cells(box.rect[1] + box.rect[3], frame.width)
    local bottom = to_cells(box.rect[2] + box.rect[4], frame.height)
    local area = frames.sub(frame, x, y, right - x, bottom - y)
    if box.columns then
        area = centred(area, box.columns, box.rows)
    end
    area:fill()
    -- the bottom of the pane's screen is where its newest output is
    local inner = frames.border(area, style)
    if title and area.width >= rex.text.width(title) + 6 then
        area:print(3, 1, style(" " .. title .. " "))
    end
    frames.lines(inner, box.lines, math.max(0, #box.lines - inner.height))
end

-- minimised panes, stacked in the top right corner
local function draw_pills(frame, boxes)
    local y = 1
    for _, box in ipairs(boxes) do
        if box.minimized and y + PILL_HEIGHT <= frame.height then
            local text = rex.text.truncate("› " .. box.title, PILL_MAX_WIDTH)
            local width = math.min(rex.text.width(text) + 4, frame.width - 2)
            local area = frames.sub(frame, frame.width - width - 1, y, width, PILL_HEIGHT)
            area:fill()
            frames.border(area, DIM):print(2, 1, text)
            y = y + PILL_HEIGHT
        end
    end
end

---@param boxes screens.Box[]
---@param selected? string the block whose border takes the accent
---@param titles table<string, string> by block id
function M.draw(frame, boxes, selected, titles)
    for _, box in ipairs(boxes) do
        if not box.minimized then
            draw_box(frame, box, box.block == selected and ACCENT or DIM, titles[box.block])
        end
    end
    draw_pills(frame, boxes)
end

return M
