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

local function draw_box(frame, box, style)
    local x, y = to_cells(box.rect[1], frame.width), to_cells(box.rect[2], frame.height)
    local right = to_cells(box.rect[1] + box.rect[3], frame.width)
    local bottom = to_cells(box.rect[2] + box.rect[4], frame.height)
    local area = frames.sub(frame, x, y, right - x, bottom - y)
    area:fill()
    -- the bottom of the pane's screen is where its newest output is
    local inner = frames.border(area, style)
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
function M.draw(frame, boxes, selected)
    for _, box in ipairs(boxes) do
        if not box.minimized then
            draw_box(frame, box, box.block == selected and ACCENT or DIM)
        end
    end
    draw_pills(frame, boxes)
end

return M
