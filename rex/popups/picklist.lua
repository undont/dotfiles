-- a searchable list that fills a popup: the rows, moves, search and footer that
-- the blocks in scrollback.lua and themes.lua share

local ansi = require("switcher.ui.ansi")
local frames = require("switcher.ui.frames")
local key_names = require("switcher.ui.keys")
local search = require("switcher.ui.search")

local M = {}

-- the art is left out when the list would get smaller than this
local MIN_LIST_ROWS = 12

---@class picklist.Item
---@field text string what a search matches
---@field name? string what a ranked list puts first when a match starts it, text when nil

---@class picklist.Options
---@field ranked? boolean a search puts its best matches first
---@field typed_paths? boolean a search starting with / or ~ is a path, spaces and all

---@class picklist.Look
---@field columns table[]
---@field cells fun(item: picklist.Item): table one per column
---@field moves { key: string, label: string }[] left out of a narrow footer first
---@field hints { key: string, label: string }[]
---@field art? string[]
---@field heading? table[][] lines of spans above the rows
---@field search_label? string
---@field message? string shown in place of the footer

M.MOVES = {
    { key = "j/k", label = "move" },
    { key = "g/G", label = "top/bottom" },
    { key = "d/u", label = "half page" },
}

---@param self table
---@param options? picklist.Options
function M.create(self, options)
    self.cache.list = {
        items = {},
        shown = {},
        selected = 1,
        rows = 1,
        query = rex.tui.field({}),
        options = options or {},
    }
end

---@param self table
---@return picklist.Item?
function M.selected(self)
    return self.cache.list.shown[self.cache.list.selected]
end

---@param list table
---@param kept? picklist.Item stays selected while it's shown; the first row when nil
local function refilter(list, kept)
    local query = list.query.text
    local is_path = list.options.typed_paths and query:find("^[/~]")
    local terms = is_path and search.literal(query) or search.parse(query)
    list.shown = {}
    list.selected = 1
    for _, item in ipairs(list.items) do
        if search.matches(terms, item.text) then
            table.insert(list.shown, item)
        end
    end
    if list.options.ranked and #terms > 0 then
        list.shown = search.ranked(terms, list.shown)
    end
    for i, item in ipairs(list.shown) do
        if item == kept then
            list.selected = i
        end
    end
end

---@param self table
---@param items picklist.Item[]
---@param is_selected? fun(item: picklist.Item): boolean the first row when nil or none is
function M.set(self, items, is_selected)
    local list = self.cache.list
    list.items = items
    refilter(list)
    for i, item in ipairs(list.shown) do
        if is_selected and is_selected(item) then
            list.selected = i
            return
        end
    end
end

---@param by number
---@return fun(list: table)
local function step(by)
    return function(list)
        list.selected = math.max(1, math.min(#list.shown, list.selected + by))
    end
end

---@param direction 1|-1
---@return fun(list: table)
local function half_page(direction)
    return function(list)
        step(direction * math.ceil(list.rows / 2))(list)
    end
end

-- one row, from the last to the first and back
---@param by 1|-1
---@return fun(list: table)
local function next_row(by)
    return function(list)
        list.selected = frames.wrapped(list.selected + by, #list.shown)
    end
end

local ALWAYS = {
    up = next_row(-1),
    down = next_row(1),
    ["ctrl+k"] = next_row(-1),
    ["ctrl+j"] = next_row(1),
    ["ctrl+p"] = next_row(-1),
    ["ctrl+n"] = next_row(1),
}

local BROWSE = {
    j = next_row(1),
    k = next_row(-1),
    g = step(-math.huge),
    G = step(math.huge),
    d = half_page(1),
    u = half_page(-1),
    ["ctrl+d"] = half_page(1),
    ["ctrl+u"] = half_page(-1),
    ["/"] = function(list)
        list.searching = true
    end,
}

local function search_key(list, ev)
    if ev.key == "esc" then
        list.searching = false
    elseif list.query:key(ev) then
        refilter(list)
    end
end

local function clear_search(list)
    local selected = list.shown[list.selected]
    list.query = rex.tui.field({})
    refilter(list, selected)
end

---@param self table
---@param ev rex.BlockKeyEvent
---@param keys table<string, fun(self: table, item?: picklist.Item)> only enter's works in a search, and ends it
---@param close fun(self: table) for q, and esc without a search
---@param needs_no_row? table<string, boolean> the keys that run without a selected row
function M.key(self, ev, keys, close, needs_no_row)
    local list = self.cache.list
    local key = key_names.name(ev)
    if ALWAYS[key] then
        ALWAYS[key](list)
    elseif list.searching and key ~= "enter" then
        search_key(list, ev)
    elseif keys[key] then
        local item = M.selected(self)
        if item or needs_no_row and needs_no_row[key] then
            list.searching = false
            keys[key](self, item)
        end
    elseif key == "esc" and list.query.text ~= "" then
        clear_search(list)
    elseif key == "q" or key == "esc" then
        close(self)
    elseif BROWSE[key] then
        BROWSE[key](list)
    end
end

-- the symbols the tmux pickers use
local BROWSING, SEARCHING = ":", ">"

local function draw_search(list, frame)
    local symbol, input = frame:cut_left(2)
    symbol:print(1, 1, frames.ACCENT(list.searching and SEARCHING or BROWSING))
    if list.searching then
        input:field(list.query)
    else
        input:print(1, 1, list.query.text)
    end
end

local function draw_count(list, frame)
    local x = frame:print(1, 1, frames.DIM(string.format("%d/%d ", #list.shown, #list.items)))
    frame:print(x, 1, frames.DIM(string.rep("─", math.max(0, frame.width - x + 1))))
end

---@param look picklist.Look
local function draw_footer(frame, look)
    if look.message then
        frames.centred(frame, 1, look.message)
        return
    end
    local hints = {}
    for _, group in ipairs({ look.moves, look.hints }) do
        for _, hint in ipairs(group) do
            table.insert(hints, hint)
        end
    end
    table.insert(hints, { key = "/", label = look.search_label or "search" })
    table.insert(hints, { key = "q/esc", label = "close" })
    frames.centred_hints(frame, frames.fitting(hints, frame.width))
end

---@param self table
---@param look picklist.Look
function M.draw(self, frame, look)
    local list = self.cache.list
    frame = frames.sub(frame, 1, 0, frame.width - 2, frame.height)
    local body, footer = frame:cut_bottom(1)
    local _, header, count, area
    _, body = body:cut_top(1)
    header, body = body:cut_top(1)
    count, area = body:cut_top(1)
    draw_search(list, header)
    draw_count(list, count)
    draw_footer(footer, look)
    area = frames.sub(area, 0, 1, area.width, area.height - 2)
    if look.art and area.height - #look.art - 1 >= MIN_LIST_ROWS then
        local art, rest = area:cut_top(#look.art + 1)
        frames.lines(art, ansi.lines(table.concat(look.art, "\n")))
        area = rest
    end
    if look.heading then
        local heading, rest = area:cut_top(#look.heading + 1)
        frames.lines(heading, look.heading)
        area = rest
    end
    list.rows = math.max(1, area.height)
    local highlight = self.cache.colours.highlight
    local gutter = rex.tui.style({ fg = highlight })
    local rows = {}
    for i, item in ipairs(list.shown) do
        rows[i] = { (i == list.selected and frames.ACCENT or gutter)("▌"), unpack(look.cells(item)) }
    end
    area:list({
        items = rows,
        selected = list.selected,
        selected_style = rex.tui.style({ bg = highlight, bold = true }),
        columns = { { width = 1 }, unpack(look.columns) },
    })
end

return M
