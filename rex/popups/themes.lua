-- the theme list: favourites first, then the most recently used. picking one runs
-- theme-switch on the host this is on. init.lua opens it in a floating layer

local PLUGIN = require("popups.plugin")
local commands = require("popups.commands")
local focus = require("switcher.focus")
local frames = require("switcher.ui.frames")
local logo = require("switcher.ui.logo")
local picklist = require("popups.picklist")
local prompt = require("switcher.ui.prompt")

---@class themes.Item: picklist.Item text is the theme's name
---@field current boolean
---@field tags table<string, boolean> custom, bright and favourite

local style = rex.tui.style
local CURRENT, OTHER = style({ fg = 2 })("●"), frames.DIM("○")
-- in the order shown after the name
local TAGS = {
    { name = "custom", span = style({ fg = 3 })(" #custom") },
    { name = "bright", span = style({ fg = 1 })(" #bright") },
    { name = "favourite", span = style({ fg = 6 })(" ★") },
}

---@return themes.Item[]
local function read()
    local result = rex.exec(commands.repo_script("scripts/theme-list"))
    local items = {}
    for line in (result and result.stdout or ""):gmatch("[^\n]+") do
        local name, current, tags = line:match("^([^\t]+)\t(%d)\t(.*)$")
        if name then
            local item = { text = name, current = current == "1", tags = {} }
            for tag in tags:gmatch("[^,]+") do
                item.tags[tag] = true
            end
            table.insert(items, item)
        end
    end
    return items
end

-- a command run here ends with the list, so an action runs the switch
---@param name? string the selected one when nil
local function switch(name)
    return function(self, item)
        local call = { action = "run_theme_switch", args = { name = name or item.text } }
        local _, err = rex.call("client.action", call)
        if err then
            prompt.notice(self, "", tostring(err))
        else
            focus.back(self)
        end
    end
end

-- the star changes at once, and the order once the script has run
local function toggle_favourite(self, item)
    item.tags.favourite = not item.tags.favourite
    self:after(0, function()
        rex.exec(commands.repo_script("scripts/theme-list", "toggle-favourite", item.text))
        picklist.set(self, read(), function(other)
            return other.text == item.text
        end)
        self:redraw()
    end)
end

local KEYS = {
    enter = switch(),
    space = switch(),
    r = switch("random"),
    f = toggle_favourite,
}

rex.block_type({
    name = PLUGIN .. ".themes",
    title = "Themes",
    options = { client = "string", session = "string", window = "string", block = "string", colours = "any" },
    create = function(self)
        self:set_title("Themes")
        self.cache.colours = self.options.colours
        picklist.create(self, { ranked = true })
        self.cache.loading = true
        self:after(0, function()
            picklist.set(self, read(), function(item)
                return item.current
            end)
            self.cache.loading = false
            if #self.cache.list.items == 0 then
                prompt.notice(self, "", "No themes found.")
            end
            self:redraw()
        end)
    end,
    key = function(self, ev)
        if not self.cache.list then
            return
        end
        if self.cache.prompt then
            focus.back(self)
            return
        end
        picklist.key(self, ev, KEYS, focus.back)
        if not self.cache.closed then
            self:redraw()
        end
    end,
    draw = function(self, frame)
        -- rex can draw before create returns
        if not self.cache.list then
            return
        end
        if self.cache.prompt then
            prompt.draw_centred(frame, self.cache.prompt)
            return
        end
        picklist.draw(self, frame, {
            art = logo.rex(self.cache.colours),
            columns = { { width = 1 }, {} },
            cells = function(item)
                local name = { item.text }
                for _, tag in ipairs(TAGS) do
                    if item.tags[tag.name] then
                        table.insert(name, tag.span)
                    end
                end
                return { item.current and CURRENT or OTHER, name }
            end,
            moves = {
                { key = "j/k", label = "move" },
                { key = "g/G", label = "top/bottom" },
                { key = "d/u", label = "half page" },
            },
            hints = {
                { key = "space/enter", label = "switch" },
                { key = "f", label = "favourite" },
                { key = "r", label = "random" },
            },
            message = self.cache.loading and "Loading…" or nil,
        })
    end,
})
