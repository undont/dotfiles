-- a list of the URLs or file paths in the scrollback of the pane it was opened
-- over, newest first. init.lua opens it in a floating layer

local PLUGIN = require("popups.plugin")
local constants = require("switcher.constants")
local focus = require("switcher.focus")
local picklist = require("popups.picklist")
local prompt = require("switcher.ui.prompt")
local server = require("switcher.server")

local COPIED_SECONDS = 0.6

-- runs on the pane's host and opens the url on the app's, forwarding a localhost one
local function open(self, url)
    local result, err = rex.exec({ constants.REX_BIN, "-C", self.options.client, "open", url })
    if result and result.ok then
        focus.back(self)
    else
        prompt.notice(self, "Open URL", tostring(err or result.stderr))
    end
end

-- the clipboard is on the machine running the app. on another host,
-- copies.lua takes the text from there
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

---@param run fun(self: table, text: string)
---@return fun(self: table, item: picklist.Item)
local function with_text(run)
    return function(self, item)
        run(self, item.text)
    end
end

local OPEN, COPY = with_text(open), with_text(copy)

---@class scrollback.Kind
---@field find fun(lines: string[]): string[] newest first
---@field title string
---@field none string
---@field keys table<string, fun(self: table, item: picklist.Item)>
---@field hints { key: string, label: string }[]

---@type table<string, scrollback.Kind>
local KINDS = {
    urls = {
        find = require("popups.urls").find,
        title = "URLs",
        none = "No URLs in this pane's scrollback.",
        keys = { enter = OPEN, space = OPEN, o = OPEN, y = COPY },
        hints = { { key = "o/space/enter", label = "open" }, { key = "y", label = "copy" } },
    },
    paths = {
        find = require("popups.paths").find,
        title = "Paths",
        none = "No paths in this pane's scrollback.",
        keys = { enter = COPY, space = COPY, y = COPY },
        hints = { { key = "y/space/enter", label = "copy" } },
    },
}

-- the pane's screen and scrollback, unwrapped
---@param pane { session: string, block: string }
---@return string[]
local function scrollback(pane)
    server.attach(rex, pane.session)
    local result = server.terminal(rex, pane.session, pane.block, "format", { format = "text", unwrap = true })
    local lines = {}
    for line in ((result and result.content or "") .. "\n"):gmatch("([^\n]*)\n") do
        table.insert(lines, line)
    end
    return lines
end

local function handle_key(self, ev)
    local cache = self.cache
    if not cache.list or cache.copied then
        return
    end
    if cache.prompt then
        prompt.key(self, ev)
        if not cache.prompt and #cache.list.items == 0 then
            focus.back(self)
        end
    else
        picklist.key(self, ev, KINDS[self.options.kind].keys, focus.back)
    end
    if not cache.closed then
        self:redraw()
    end
end

local function draw(self, frame)
    -- rex can draw before create returns
    if not self.cache.list then
        return
    end
    if self.cache.prompt then
        prompt.draw_centred(frame, self.cache.prompt)
        return
    end
    picklist.draw(self, frame, {
        columns = { {} },
        cells = function(item)
            return { item.text }
        end,
        moves = picklist.MOVES,
        hints = KINDS[self.options.kind].hints,
        message = self.cache.copied and "Copied" or nil,
    })
end

rex.block_type({
    name = PLUGIN .. ".scrollback",
    title = "Scrollback",
    options = {
        client = "string",
        session = "string",
        window = "string",
        block = "string",
        kind = "string",
        remote = "boolean",
        colours = "any",
    },
    create = function(self)
        local kind = KINDS[self.options.kind]
        self:set_title(kind.title)
        self.cache.colours = self.options.colours
        picklist.create(self)
        local items = {}
        for _, text in ipairs(kind.find(scrollback(self.options))) do
            table.insert(items, { text = text })
        end
        picklist.set(self, items)
        if #items == 0 then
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
