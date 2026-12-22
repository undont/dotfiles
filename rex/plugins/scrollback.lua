-- a list of the URLs or file paths in the scrollback of the pane it was opened
-- over, newest first. lua/scrollback.lua opens it in a floating layer

-- the fzf pickers' modules
package.path = os.getenv("HOME") .. "/.config/rex/do/?.lua;" .. package.path

local common = require("common")
local focus = require("plugins.focus")
local frames = require("plugins.frames")
local prompt = require("plugins.prompt")
local theme = require("plugins.theme")

local COPIED_SECONDS = 0.6

-- runs on the pane's host and opens the url on the app's, forwarding a localhost one
local function open(self, url)
    local result, err = rex.exec({ common.REX_BIN, "-C", self.options.client, "open", url })
    if result and result.ok then
        focus.back(self)
    else
        prompt.notice(self, "Open URL", tostring(err or result.stderr))
    end
end

-- the clipboard is on the machine running the app. on another host,
-- plugins/copies.lua takes the text from there
local function copy(self, text)
    if self.options.remote then
        self.cache.copy = text
    else
        local _, err = rex.call("client.action", { action = "copy_text", args = { text = text } })
        if err then
            prompt.notice(self, "Copy", tostring(err))
            return
        end
    end
    self.cache.copied = true
    self:after(COPIED_SECONDS, function()
        focus.back(self)
    end)
end

---@class scrollback.Kind
---@field find fun(session_id: string, block_id: string): string[]
---@field none string
---@field keys table<string, fun(self: table, text: string)>
---@field hints { key: string, label: string }[]

---@type table<string, scrollback.Kind>
local KINDS = {
    urls = {
        find = require("urls").find,
        none = "No URLs in this pane's scrollback.",
        keys = { enter = open, space = open, o = open, y = copy },
        hints = { { key = "o/space/enter", label = "open" }, { key = "y", label = "copy" } },
    },
    paths = {
        find = require("paths").find,
        none = "No paths in this pane's scrollback.",
        keys = { enter = copy, space = copy, y = copy },
        hints = { { key = "y/space/enter", label = "copy" } },
    },
}

local function selected(self)
    return self.cache.shown[self.cache.selected]
end

---@param by integer
local function move(self, by)
    self.cache.selected = math.max(1, math.min(#self.cache.shown, self.cache.selected + by))
end

local function refilter(self)
    local cache = self.cache
    local query = cache.query.text:lower()
    cache.shown = {}
    for _, text in ipairs(cache.found) do
        if text:lower():find(query, 1, true) then
            table.insert(cache.shown, text)
        end
    end
    cache.selected = 1
end

local function clear_search(self)
    self.cache.searching = false
    self.cache.query = rex.tui.field({})
    refilter(self)
end

---@param pages number
---@return fun(self: table)
local function page(pages)
    return function(self)
        move(self, math.floor(pages * self.cache.rows))
    end
end

---@param by integer
---@return fun(self: table)
local function step(by)
    return function(self)
        move(self, by)
    end
end

local MOVES = {
    up = step(-1),
    down = step(1),
    ["ctrl+k"] = step(-1),
    ["ctrl+j"] = step(1),
    ["ctrl+p"] = step(-1),
    ["ctrl+n"] = step(1),
}

local BROWSE = {
    j = step(1),
    k = step(-1),
    g = step(-math.huge),
    ["shift+g"] = step(math.huge),
    f = page(1),
    b = page(-1),
    d = page(0.5),
    u = page(-0.5),
    ["/"] = function(self)
        self.cache.searching = true
    end,
    q = focus.back,
    esc = focus.back,
}

local function search_key(self, ev)
    if ev.key == "esc" then
        clear_search(self)
    elseif self.cache.query:key(ev) then
        refilter(self)
    end
end

local function handle_key(self, ev)
    local cache = self.cache
    if not cache.shown or cache.copied then
        return
    end
    local act = KINDS[self.options.kind].keys[ev.key]
    if cache.prompt then
        prompt.key(self, ev)
        if not cache.prompt and #cache.found == 0 then
            focus.back(self)
        end
    elseif MOVES[ev.key] then
        MOVES[ev.key](self)
    elseif cache.searching and ev.key ~= "enter" then
        search_key(self, ev)
    elseif act then
        if selected(self) then
            act(self, selected(self))
        end
    elseif BROWSE[ev.key] then
        BROWSE[ev.key](self)
    end
    if not cache.closed then
        self:redraw()
    end
end

local MOVE_HINTS = {
    { key = "j/k", label = "move" },
    { key = "g/G", label = "top/bottom" },
    { key = "f/b", label = "page" },
    { key = "d/u", label = "half page" },
}

local function draw_header(self, frame)
    local cache = self.cache
    if cache.searching then
        local slash, input = frame:cut_left(2)
        slash:print(1, 1, "/")
        input:field(cache.query)
        return
    end
    local x = frame:print(1, 1, frames.DIM(string.format("%d/%d ", #cache.shown, #cache.found)))
    frame:print(x, 1, frames.DIM(string.rep("─", math.max(0, frame.width - x + 1))))
end

local function draw_footer(self, frame)
    if self.cache.copied then
        frames.centred(frame, 1, "Copied")
        return
    end
    local hints = {}
    for _, group in ipairs({ MOVE_HINTS, KINDS[self.options.kind].hints }) do
        for _, hint in ipairs(group) do
            table.insert(hints, hint)
        end
    end
    table.insert(hints, { key = "/", label = "search" })
    table.insert(hints, { key = "q/esc", label = "close" })
    -- the moves are left out first
    while frames.hints_width(hints) > frame.width and #hints > 1 do
        table.remove(hints, 1)
    end
    frames.centred_hints(frame, hints)
end

local function draw(self, frame)
    local cache = self.cache
    -- rex can draw before create returns
    if not cache.shown then
        return
    end
    if cache.prompt then
        prompt.draw_centred(frame, cache.prompt)
        return
    end
    frame = frames.sub(frame, 1, 0, frame.width - 2, frame.height)
    local body, footer = frame:cut_bottom(1)
    local header, list = body:cut_top(1)
    list = frames.sub(list, 0, 1, list.width, list.height - 2)
    cache.rows = math.max(1, list.height)
    draw_header(self, header)
    draw_footer(self, footer)
    local gutter = rex.tui.style({ fg = cache.colours.highlight })
    local items = {}
    for i, text in ipairs(cache.shown) do
        items[i] = { (i == cache.selected and frames.ACCENT or gutter)("▌"), text }
    end
    list:list({
        items = items,
        selected = cache.selected,
        selected_style = rex.tui.style({ bg = cache.colours.highlight, bold = true }),
        columns = { { width = 1 }, {} },
    })
end

rex.block_type({
    name = "com.dotfiles.switcher.scrollback",
    title = "Scrollback",
    options = {
        client = "string",
        session = "string",
        window = "string",
        block = "string",
        kind = "string",
        remote = "boolean",
    },
    create = function(self)
        local kind = KINDS[self.options.kind]
        self.cache.colours = theme.read()
        self.cache.rows = 1
        self.cache.found = kind.find(self.options.session, self.options.block)
        clear_search(self)
        if #self.cache.found == 0 then
            prompt.notice(self, "", kind.none)
        end
    end,
    methods = {
        take_copy = {
            description = "Returns the text to copy on the machine running the app, once.",
            args = {},
            run = function(self)
                local text = self.cache.copy
                self.cache.copy = nil
                return { text = text }
            end,
        },
    },
    key = handle_key,
    draw = draw,
})
