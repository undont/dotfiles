-- a box over the switcher that asks one question: yes or no, a name, or one of
-- a list. the callback runs once the box is gone

local frames = require("switcher.ui.frames")
local keys = require("switcher.ui.keys")

local M = {}

local WIDTH = 64
local LIST_ROWS = 10
local HINTS = {
    confirm = { { key = "y/space/enter", label = "yes" }, { key = "n/q/esc", label = "no" } },
    input = { { key = "enter", label = "ok" }, { key = "esc", label = "cancel" } },
    choose = {
        { key = "j/k", label = "move" },
        { key = "g/G", label = "top/bottom" },
        { key = "space/enter", label = "pick" },
        { key = "q/esc", label = "cancel" },
    },
    notice = { { key = "any key", label = "close" } },
}

---@param self table
---@param message string
---@param on_yes fun()
---@param on_cancel? fun()
function M.confirm(self, message, on_yes, on_cancel)
    self.cache.prompt = { kind = "confirm", message = message, done = on_yes, cancelled = on_cancel }
end

---@param self table
---@param title string
---@param message string an error from an action is shown without rex's wrapping
---@param on_close? fun()
function M.notice(self, title, message, on_close)
    message = message:match('^stream response ".-" failed: (.*) %(status=%d+ code=[%w_]+%)$') or message
    self.cache.prompt = { kind = "notice", title = title, message = message, cancelled = on_close }
end

---@param self table
---@param title string
---@param value string
---@param on_submit fun(text: string)
---@param on_cancel? fun()
function M.input(self, title, value, on_submit, on_cancel)
    local field = rex.tui.field({})
    field:insert(value)
    self.cache.prompt = { kind = "input", title = title, field = field, done = on_submit, cancelled = on_cancel }
end

---@param self table
---@param title string
---@param items { id: string, text: string }[]
---@param on_pick fun(id: string)
function M.choose(self, title, items, on_pick)
    self.cache.prompt = { kind = "choose", title = title, items = items, selected = 1, done = on_pick }
end

local MOVES = { j = 1, down = 1, ["ctrl+j"] = 1, k = -1, up = -1, ["ctrl+k"] = -1 }

local KEYS = {}

-- back to the switcher or list, or to the prompt before this one
local function cancel(self, prompt)
    self.cache.prompt = nil
    if prompt.cancelled then
        prompt.cancelled()
    end
end

function KEYS.confirm(self, prompt, ev)
    if ev.key == "y" or ev.key == "space" or ev.key == "enter" then
        self.cache.prompt = nil
        prompt.done()
    elseif ev.key == "n" or ev.key == "q" or ev.key == "esc" then
        cancel(self, prompt)
    end
end

function KEYS.notice(self, prompt)
    cancel(self, prompt)
end

function KEYS.input(self, prompt, ev)
    if ev.key == "enter" then
        self.cache.prompt = nil
        prompt.done(prompt.field.text)
    elseif ev.key == "esc" then
        cancel(self, prompt)
    else
        prompt.field:key(ev)
    end
end

function KEYS.choose(self, prompt, ev)
    if MOVES[ev.key] then
        prompt.selected = frames.wrapped(prompt.selected + MOVES[ev.key], #prompt.items)
    elseif keys.name(ev) == "g" then
        prompt.selected = 1
    elseif keys.name(ev) == "G" then
        prompt.selected = #prompt.items
    elseif ev.key == "enter" or ev.key == "space" then
        self.cache.prompt = nil
        prompt.done(prompt.items[prompt.selected].id)
    elseif ev.key == "q" or ev.key == "esc" then
        cancel(self, prompt)
    end
end

---@param self table
---@param ev rex.BlockKeyEvent
function M.key(self, ev)
    local prompt = self.cache.prompt
    KEYS[prompt.kind](self, prompt, ev)
end

local function draw_content(frame, prompt, highlight)
    if prompt.kind == "input" then
        frame:field(prompt.field)
        return
    end
    if prompt.kind == "choose" then
        local rows = {}
        for i, item in ipairs(prompt.items) do
            rows[i] = item.text
        end
        frame:list({ items = rows, selected = prompt.selected, selected_style = highlight })
        return
    end
    for y, line in ipairs(rex.text.wrap(prompt.message, frame.width)) do
        if y <= frame.height then
            frame:print(1, y, line)
        end
    end
end

local function content_height(prompt, width)
    if prompt.kind == "input" then
        return 1
    end
    if prompt.kind == "choose" then
        return math.min(#prompt.items, LIST_ROWS)
    end
    return #rex.text.wrap(prompt.message, width)
end

---@param highlight table the selected row's style
function M.draw(frame, prompt, highlight)
    local width = math.min(WIDTH, frame.width - 2)
    -- the border, and a blank row above the hints
    local height = math.min(content_height(prompt, width - 4) + 4, frame.height)
    local x, y = math.floor((frame.width - width) / 2), math.floor((frame.height - height) / 2)
    local box = frames.sub(frame, x, y, width, height)
    box:fill()
    local inner = frames.border(box, frames.ACCENT)
    if prompt.title then
        box:print(3, 1, frames.ACCENT(" " .. rex.text.truncate(prompt.title, width - 6) .. " "))
    end
    inner = frames.sub(inner, 1, 0, inner.width - 2, inner.height)
    local content, footer = inner:cut_bottom(1)
    draw_content(content, prompt, highlight)
    footer:hints(frames.fitting({ unpack(HINTS[prompt.kind]) }, footer.width))
end

-- a question or notice that has the whole frame, in a popup rex has framed itself
function M.draw_centred(frame, prompt)
    local lines = rex.text.wrap(prompt.message, frame.width - 2)
    -- a blank row above the hints
    local top = math.max(0, math.floor((frame.height - #lines - 2) / 2))
    for i, line in ipairs(lines) do
        if top + i < frame.height then
            frames.centred(frame, top + i, line)
        end
    end
    local hints = math.min(top + #lines + 1, frame.height - 1)
    frames.centred_hints(frames.sub(frame, 0, hints, frame.width, 1), HINTS[prompt.kind])
end

return M
