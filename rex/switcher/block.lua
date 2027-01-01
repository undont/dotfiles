-- a block listing sessions, blocks, agents, nvims or processes beside a live preview of the
-- selected one. init.lua opens it in a floating layer.
-- rex refuses api calls made inside pcall here

local ansi = require("switcher.ui.ansi")
local constants = require("switcher.constants")
local focus = require("switcher.focus")
local frames = require("switcher.ui.frames")
local grouping = require("switcher.grouping")
local keys = require("switcher.ui.keys")
local logo = require("switcher.ui.logo")
local preview = require("switcher.ui.preview")
local prompt = require("switcher.ui.prompt")
local remotes = require("switcher.hosts.remotes")
local screens = require("switcher.screens")
local search = require("switcher.ui.search")
local seen = require("switcher.seen")
local server = require("switcher.server")

local PREVIEW_SECONDS = 0.5
local LIST_SECONDS = 2
local ANIMATION_SECONDS = 0.3
-- narrower than this, the preview goes below the list
local SIDE_BY_SIDE_COLUMNS = 80
-- the art is left out when the list would get smaller than this
local MIN_LIST_COLUMNS, MIN_LIST_ROWS = 40, 12
---@class switcher.Key
---@field key string
---@field hint? string shown in the footer in place of key
---@field label? string left out of the footer when nil
---@field needs_row? boolean
---@field run fun(self: table, row: switcher.Row?)

---@class switcher.Count
---@field text string what follows the number
---@field style? rex.Style dim when nil
---@field matches fun(row: switcher.Row, self: table): boolean

---@class switcher.View
---@field name "sessions"|"blocks"|"agents"|"nvim"|"processes"
---@field list fun(ctx: rows.Context): switcher.Row[]
---@field starts_on "session"|"window"|"block" what a row shares with the pane the switcher opened over
---@field by_session? boolean its rows are grouped by session, each under its name
---@field priorities? switcher.Priority[] the groups s switches to, first to last; needs status
---@field shows_unread? boolean its cells use cache.seen
---@field art fun(colours: switcher.Colours, row: switcher.Row?): string[]
---@field columns? table[] nil in a view with status, whose rows are icon, title, status and the current pane's mark
---@field cells? fun(row: switcher.Row): table one per column
---@field icon? fun(row: switcher.Row, self: table): rex.Span[] two columns wide
---@field title? fun(row: switcher.Row): string
---@field status? fun(row: switcher.Row, by_priority: boolean): string, rex.Style by_priority: under a header with its state
---@field counts? switcher.Count[] rows counted in the line under the tabs, most important first
---@field new? fun(self: table, row: switcher.Row) starts a session on the row's host; a view with it lists hosts without one
---@field animates? fun(row: switcher.Row): boolean whether its status starts with moving dots
---@field keys switcher.Key[]

-- a dark grey of the terminal's extended palette
local HIGHLIGHT = 236

local DIM = frames.DIM
local GROUP = rex.tui.style({ bold = true })
local HOST = rex.tui.style({ fg = 4, bold = true })
local ACTIVE_VIEW = HOST

---@param self table
---@return switcher.Row?
local function selected_row(self)
    return self.cache.shown[self.cache.selected]
end

---@param self table
---@return switcher.Priority[]? priorities nil when the shown view isn't by priority
local function shown_priorities(self)
    local view = self.cache.views[self.cache.view]
    return self.cache.by_priority[view.name] and view.priorities or nil
end

-- the header of the group a row is in
---@param self table
---@param row switcher.Row
---@return string? title nil in a view without groups
local function group_title(self, row)
    local priorities = shown_priorities(self)
    if priorities then
        return priorities[grouping.rank(priorities, row)].title
    end
    return self.cache.views[self.cache.view].by_session and grouping.session_name(row) or nil
end

-- another host's rows, or one to start a session from when it has none
---@param self table
---@param host string
---@return switcher.Row[]
local function host_rows(self, host)
    local rows = remotes.rows(self, host)
    local view = self.cache.views[self.cache.view]
    if view.new and remotes.is_empty(self, host, view.name) then
        return { { id = "empty " .. host, host = host, is_empty = true, view = { layers = {} }, text = "" } }
    end
    return rows
end

-- every host's rows: the machine running the app first, as in rex's own switcher,
-- then this server's, then the rest. a list by priority mixes them
local function merge_rows(self)
    local cache = self.cache
    cache.rows = {}
    local function add(rows)
        for _, row in ipairs(rows) do
            table.insert(cache.rows, row)
        end
    end
    local hosts = self.options.hosts or {}
    if hosts[1] == constants.THIS_MACHINE then
        add(host_rows(self, constants.THIS_MACHINE))
    end
    add(cache.home_rows)
    for _, host in ipairs(hosts) do
        if host ~= constants.THIS_MACHINE then
            add(host_rows(self, host))
        end
    end
    local priorities = shown_priorities(self)
    if priorities then
        cache.rows = grouping.sorted(cache.rows, priorities)
    end
end

-- the shown rows, keeping the selected one selected while it's still listed
local function refilter(self)
    local cache = self.cache
    local current = selected_row(self)
    local terms = search.parse(cache.query.text)
    local previous = cache.selected
    cache.shown = {}
    cache.selected = nil
    for _, row in ipairs(cache.rows) do
        if search.matches(terms, row.text, row.host) then
            table.insert(cache.shown, row)
            if current and row.id == current.id then
                cache.selected = #cache.shown
            end
        end
    end
    cache.selected = cache.selected or math.max(1, math.min(previous, #cache.shown))
end

---@param row switcher.Row
---@return boolean
local function is_split(row)
    return #server.tiled_blocks(row.view) > 1
end

-- the pane previewed alone, or nil for the whole tab
---@param row switcher.Row
---@return string?
local function shown_pane(self, row)
    if not self.cache.pane_only or not is_split(row) then
        return nil
    end
    if row.block then
        return row.block
    end
    for _, pane in ipairs(server.terminals(row.view)) do
        if pane.block == self.cache.stepped_pane then
            return pane.block
        end
    end
    return server.next_terminal(row.view, row.shown_block)
end

-- what t previews next: a pane, or nil for the whole tab
---@param row switcher.Row
---@return string?
local function next_pane(self, row)
    local shown = shown_pane(self, row)
    if row.block then
        return not shown and row.block or nil
    end
    return server.next_terminal(row.view, row.shown_block, shown)
end

-- what the preview shows, to tell a screen read for something else
---@param row switcher.Row
---@return string
local function preview_key(self, row)
    return table.concat({ row.id, row.window or "", shown_pane(self, row) or "" }, " ")
end

local function refresh_preview(self)
    local cache = self.cache
    local row = selected_row(self)
    local key = row and preview_key(self, row)
    if not row or row.host then
        -- a hub reads another host's screens, so the last row's would stay up
        if cache.previewed ~= key then
            cache.preview, cache.previewed = {}, key
        end
        return
    end
    local pane = shown_pane(self, row)
    local boxes = pane and screens.pane(rex, row.session, pane) or screens.tab(rex, row.session, row.view)
    preview.parse(boxes)
    -- the selection and the pane can change while the calls are in flight
    local now = selected_row(self)
    if now and preview_key(self, now) == key then
        cache.preview, cache.previewed = boxes, key
    end
end

---@param view switcher.View
---@return switcher.Row[]
local function home_rows(self, view)
    local cache, options = self.cache, self.options
    if view.shows_unread and constants.HAS_APP then
        cache.seen = seen.read()
    end
    return view.list({
        server = rex,
        switcher = self.id,
        origin_session = options.session,
        origin_block = options.block,
        stepped_tabs = cache.stepped_tabs,
    })
end

local function refresh_list(self)
    local cache = self.cache
    local revision = cache.revision
    local rows = home_rows(self, cache.views[cache.view])
    if cache.revision == revision then
        cache.home_rows = rows
        remotes.drop_silent(self)
        merge_rows(self)
        refilter(self)
    end
end

---@param self table
local function animate(self)
    local cache = self.cache
    local animates = cache.views[cache.view].animates
    for _, row in ipairs(cache.shown) do
        if animates and animates(row) then
            cache.tick = cache.tick + 1
            self:redraw()
            return
        end
    end
end

local function refresh(self)
    refresh_list(self)
    refresh_preview(self)
end

---@param index integer
local function select_index(self, index)
    self.cache.selected = frames.wrapped(index, #self.cache.shown)
    self.cache.stepped_pane = nil
    refresh_preview(self)
end

-- whether a row is the first of its group, or of its host in a list with them apart
---@param self table
---@param index integer
---@return boolean
local function starts_group(self, index)
    local cache = self.cache
    local row, previous = cache.shown[index], cache.shown[index - 1]
    if not previous then
        return true
    end
    if shown_priorities(self) then
        return group_title(self, previous) ~= group_title(self, row)
    end
    if previous.host ~= row.host then
        return true
    end
    return cache.views[cache.view].by_session == true and previous.session ~= row.session
end

-- to the first row of the previous or next group
---@param step integer
local function step_group(self, step)
    local cache = self.cache
    local starts, current = {}, 0
    for i = 1, #cache.shown do
        if starts_group(self, i) then
            table.insert(starts, i)
        end
        if i == cache.selected then
            current = #starts
        end
    end
    if #starts > 1 then
        select_index(self, starts[frames.wrapped(current + step, #starts)])
    end
end

-- the row for where the switcher was opened, else its session's first, else its host's
---@param self table
---@return integer
local function starting_row(self)
    local cache = self.cache
    local field = cache.views[cache.view].starts_on
    local first, in_session
    for i, row in ipairs(cache.shown) do
        if not row.host then
            if row[field] == self.options[field] then
                return i
            end
            first = first or i
            if row.session == self.options.session then
                in_session = in_session or i
            end
        end
    end
    return in_session or first or 1
end

-- the row the shown view was left on, if it's still listed, and the pane t had stepped to
---@param self table
---@return integer? index
---@return string? pane
local function left_row(self)
    local cache = self.cache
    local left = cache.left_on[cache.view]
    if not left then
        return
    end
    for i, row in ipairs(cache.shown) do
        if row.id == left.row then
            return i, left.pane
        end
    end
end

---@param index integer
local function show_view(self, index)
    local cache = self.cache
    index = (index - 1) % #cache.views + 1
    -- rex draws while this waits, so the old view stays until the new one's rows are here
    local rows = home_rows(self, cache.views[index])
    local row = cache.view and selected_row(self)
    if row then
        cache.left_on[cache.view] = { row = row.id, pane = cache.stepped_pane }
    end
    cache.view = index
    cache.revision = cache.revision + 1
    cache.home_rows, cache.shown = rows, {}
    remotes.recall(self, cache.views[index].name)
    cache.selected = 1
    cache.searching = false
    cache.query = rex.tui.field({})
    merge_rows(self)
    refilter(self)
    local left, pane = left_row(self)
    cache.selected = left or starting_row(self)
    cache.stepped_pane = pane
    refresh_preview(self)
end

local function jump(self)
    local row = selected_row(self)
    if row and row.is_empty then
        self.cache.views[self.cache.view].new(self, row)
    elseif row then
        focus.jump_to(self, {
            host = row.host,
            session = row.session,
            window = row.window,
            block = row.block or shown_pane(self, row),
        })
    end
end

local MOVES = {
    up = -1,
    down = 1,
    ["ctrl+k"] = -1,
    ["ctrl+j"] = 1,
    ["ctrl+p"] = -1,
    ["ctrl+n"] = 1,
}

local function search_key(self, ev)
    if ev.key == "esc" then
        self.cache.searching = false
    elseif self.cache.query:key(ev) then
        refilter(self)
        refresh_preview(self)
    end
end

---@param self table
local function clear_or_close(self)
    if self.cache.query.text == "" then
        focus.back(self)
        return
    end
    self.cache.query = rex.tui.field({})
    refilter(self)
    refresh_preview(self)
end

local BROWSE = {
    j = function(self)
        select_index(self, self.cache.selected + 1)
    end,
    k = function(self)
        select_index(self, self.cache.selected - 1)
    end,
    g = function(self)
        select_index(self, 1)
    end,
    G = function(self)
        select_index(self, #self.cache.shown)
    end,
    ["/"] = function(self)
        self.cache.searching = true
    end,
    t = function(self)
        local row = selected_row(self)
        if not row or not is_split(row) then
            return
        end
        local pane = next_pane(self, row)
        self.cache.pane_only = pane ~= nil
        self.cache.stepped_pane = pane
        refresh_preview(self)
    end,
    tab = function(self)
        show_view(self, self.cache.view + 1)
    end,
    ["shift+tab"] = function(self)
        show_view(self, self.cache.view - 1)
    end,
    ["{"] = function(self)
        step_group(self, -1)
    end,
    ["}"] = function(self)
        step_group(self, 1)
    end,
    s = function(self)
        local cache = self.cache
        local view = cache.views[cache.view]
        if not view.priorities then
            return
        end
        cache.by_priority[view.name] = not cache.by_priority[view.name]
        grouping.save(view.name, cache.by_priority[view.name])
        merge_rows(self)
        refilter(self)
    end,
    space = jump,
    q = focus.back,
    esc = clear_or_close,
}
BROWSE.l, BROWSE.right = BROWSE.tab, BROWSE.tab
BROWSE.h, BROWSE.left = BROWSE["shift+tab"], BROWSE["shift+tab"]

local function browse_key(self, ev)
    local key = keys.name(ev)
    if BROWSE[key] then
        BROWSE[key](self)
        return
    end
    for _, binding in ipairs(self.cache.views[self.cache.view].keys) do
        local row = selected_row(self)
        if binding.key == key and (row and not row.is_empty or not binding.needs_row) then
            binding.run(self, row)
            self.cache.revision = self.cache.revision + 1
            if not self.cache.closed then
                refresh(self)
            end
            return
        end
    end
end

local function handle_key(self, ev)
    if self.cache.prompt then
        prompt.key(self, ev)
        if not self.cache.closed and not self.cache.prompt then
            refresh(self)
        end
    elseif ev.key == "enter" then
        jump(self)
    elseif MOVES[ev.key] then
        select_index(self, self.cache.selected + MOVES[ev.key])
    elseif self.cache.searching then
        search_key(self, ev)
    else
        browse_key(self, ev)
    end
    if not self.cache.closed then
        self:redraw()
    end
end

local function draw_header(self, frame)
    local cache = self.cache
    if cache.searching then
        local slash, input = frame:cut_left(2)
        slash:print(1, 1, "/")
        input:field(cache.query)
        return
    end
    if cache.query.text ~= "" then
        frame:print(1, 1, "/ " .. cache.query.text)
        return
    end
    local x = 1
    for i, view in ipairs(cache.views) do
        local style = i == cache.view and ACTIVE_VIEW or DIM
        x = frame:print(x, 1, style(view.name)) + 2
    end
end

---@param self table
---@param count switcher.Count
---@return integer
local function matching(self, count)
    local total = 0
    for _, row in ipairs(self.cache.shown) do
        if count.matches(row, self) then
            total = total + 1
        end
    end
    return total
end

---@param rows switcher.Row[]
---@return integer
local function count_rows(rows)
    local total = 0
    for _, row in ipairs(rows) do
        if not row.is_empty then
            total = total + 1
        end
    end
    return total
end

-- "5/5 · 1 blocked · 2 working ───", with the counts that aren't zero and fit
local function draw_count(self, frame)
    local cache = self.cache
    local x = frame:print(1, 1, DIM(string.format("%d/%d", count_rows(cache.shown), count_rows(cache.rows))))
    for _, count in ipairs(cache.views[cache.view].counts or {}) do
        local total = matching(self, count)
        local text = string.format("%d %s", total, count.text)
        if total > 0 and x + rex.text.width(" · " .. text) <= frame.width then
            x = frame:print(x, 1, DIM(" · "), (count.style or DIM)(text))
        end
    end
    frame:print(x + 1, 1, DIM(string.rep("─", math.max(0, frame.width - x))))
end

-- the view's art, at the bottom of the same rows in every view so lists start at the same one;
-- returns the frame below, whose first row is the list's gap
local function draw_art(self, frame)
    local lines = self.cache.views[self.cache.view].art(self.cache.colours, selected_row(self))
    if frame.width < MIN_LIST_COLUMNS or frame.height - logo.HEIGHT < MIN_LIST_ROWS then
        return frame
    end
    local top, rest = frame:cut_top(logo.HEIGHT + 1)
    local above = 1 + logo.HEIGHT - #lines
    frames.lines(frames.sub(top, 0, above, top.width, #lines), ansi.lines(table.concat(lines, "\n")))
    return rest
end

local function highlight_style(self)
    return rex.tui.style({ bg = self.cache.colours.highlight, bold = true })
end

---@param rows switcher.Row[]
---@return boolean
local function has_other_hosts(rows)
    for _, row in ipairs(rows) do
        if row.host then
            return true
        end
    end
    return false
end

-- nerd font laptop and server
local LAPTOP, SERVER = "\243\176\140\162", "\243\176\146\139"

---@param host string
---@return string
local function host_header(host)
    return (host == constants.THIS_MACHINE and LAPTOP or SERVER) .. "  " .. host
end

-- draws "↑ 2 more" or "↓ 3 more" for the part of the list scrolled out of view
---@param arrow string
---@param rows integer 0 when only headers are out of view
local function draw_more(frame, arrow, rows)
    frame:print(1, 1, DIM(rows > 0 and string.format("%s %d more", arrow, rows) or arrow .. " more"))
end

-- each title padded or cut so the places after them line up
---@param titles string[]
---@param places string[]
---@param width integer
---@return rex.Text[][]
local function titles_and_places(titles, places, width)
    local widest_title, widest_place = 0, 0
    for i, title in ipairs(titles) do
        widest_title = math.max(widest_title, rex.text.width(title))
        widest_place = math.max(widest_place, rex.text.width(places[i]))
    end
    local place_width = math.min(widest_place, math.floor(width / 2))
    local title_width = math.min(widest_title, math.max(1, width - place_width - 2))
    local cells = {}
    for i, title in ipairs(titles) do
        title = rex.text.truncate(title, title_width, "…")
        local gap = string.rep(" ", title_width - rex.text.width(title) + 2)
        cells[i] = { title, gap, DIM(rex.text.truncate(places[i], place_width, "…")) }
    end
    return cells
end

-- a view with status: icon, title, status as wide as the widest, and the current pane's mark
---@param self table
---@param width integer the list's
---@return table[] columns, table[] cells
local function status_columns(self, width)
    local cache = self.cache
    local view = cache.views[cache.view]
    local by_priority = shown_priorities(self) ~= nil
    local statuses, widest = {}, 1
    for i, row in ipairs(cache.shown) do
        local text, style = view.status(row, by_priority)
        local spans = view.animates(row) and frames.working(cache.tick) or {}
        if #spans > 0 and text ~= "" then
            text = " " .. text
        end
        widest = math.max(widest, #spans + rex.text.width(text))
        table.insert(spans, style(text))
        statuses[i] = spans
    end
    -- the marker, the mark and the spaces between columns take 5
    local title_width = math.max(1, width - widest - 5 - (view.icon and 3 or 0))
    local columns = { { width = 1 }, { width = title_width }, { width = widest, align = "right" }, { width = 1 } }
    if view.icon then
        table.insert(columns, 2, { width = 2 })
    end
    local titles, places = {}, {}
    for i, row in ipairs(cache.shown) do
        titles[i] = view.title(row)
        places[i] = grouping.place(row, self.options.host)
    end
    if by_priority then
        titles = titles_and_places(titles, places, title_width)
    end
    local cells = {}
    for i, row in ipairs(cache.shown) do
        local current = row.block == self.options.block and "✓" or ""
        cells[i] = { titles[i], statuses[i], current }
        if view.icon then
            table.insert(cells[i], 1, view.icon(row, self))
        end
    end
    return columns, cells
end

-- the list's columns, the selection marker's first, and each shown row's cells after it
---@param self table
---@param width integer the list's
---@return table[] columns, table[] cells
local function list_columns(self, width)
    local cache = self.cache
    local view = cache.views[cache.view]
    if view.status then
        return status_columns(self, width)
    end
    local cells = {}
    for i, row in ipairs(cache.shown) do
        cells[i] = view.cells(row, self)
    end
    return { { width = 1 }, unpack(view.columns) }, cells
end

-- the list, under a header per host when others are connected and it isn't by priority,
-- and per group in a view with them
local function draw_list(self, frame)
    local cache = self.cache
    local columns, cells = list_columns(self, frame.width)
    local gutter = rex.tui.style({ fg = cache.colours.highlight })
    local blank = {}
    for i = 1, #columns do
        blank[i] = ""
    end
    local by_host = #(self.options.hosts or {}) > 0 and not shown_priorities(self)
    local items, headers, positions = {}, {}, {}
    for i, row in ipairs(cache.shown) do
        local previous = cache.shown[i - 1]
        local starts_host = by_host and (not previous or previous.host ~= row.host)
        if starts_host then
            if previous then
                table.insert(items, blank)
            end
            table.insert(items, blank)
            headers[#items] = HOST(host_header(row.host or self.options.host or constants.THIS_MACHINE))
        end
        local title = group_title(self, row)
        if title and starts_group(self, i) then
            if previous and not starts_host then
                table.insert(items, blank)
            end
            table.insert(items, blank)
            headers[#items] = GROUP(title)
        end
        local marker = i == cache.selected and frames.ACCENT or gutter
        table.insert(items, { marker("▌"), unpack(cells[i]) })
        positions[i] = #items
    end
    local above, below
    above, frame = frame:cut_top(1)
    if #items > frame.height then
        frame, below = frame:cut_bottom(1)
    end
    local list = frame:list({
        items = items,
        selected = positions[cache.selected] or 1,
        selected_style = highlight_style(self),
        columns = columns,
    })
    -- a header is wider than the first column, so it's printed over its blank row
    for i, header in pairs(headers) do
        local y = i - list.top + 1
        if y >= 1 and y <= frame.height then
            frame:print(1, y, header)
        end
    end
    local bottom = list.top + frame.height - 1
    local rows_above, rows_below = 0, 0
    for _, position in ipairs(positions) do
        if position < list.top then
            rows_above = rows_above + 1
        elseif position > bottom then
            rows_below = rows_below + 1
        end
    end
    if list.top > 1 then
        draw_more(above, "↑", rows_above)
    end
    if below and bottom < #items then
        draw_more(below, "↓", rows_below)
    end
end

---@param row switcher.Row
---@return string
local function pane_label(self, row)
    if not next_pane(self, row) then
        return "show whole tab"
    end
    return shown_pane(self, row) and "next pane" or "show pane"
end

-- what each pane's border says: its number, as in a row's "session:tab.pane"
---@param row switcher.Row
---@return table<string, string> by block id, empty for a tab with one pane
local function pane_titles(self, row)
    local blocks = server.tiled_blocks(row.view)
    local titles = {}
    if #blocks < 2 then
        return titles
    end
    for i, block_id in ipairs(blocks) do
        titles[block_id] = tostring(i)
    end
    local pane = shown_pane(self, row)
    if pane and titles[pane] then
        titles[pane] = string.format("pane %s/%d", titles[pane], #blocks)
    end
    return titles
end

local function draw_footer(self, frame)
    local hints = {
        { key = "j/k", label = "move" },
        { key = "g/G", label = "top/bottom" },
        { key = "space/enter", label = "jump" },
        { key = "/", label = "search" },
        { key = "h/l", label = "view" },
    }
    local view = self.cache.views[self.cache.view]
    local by_priority = shown_priorities(self) ~= nil
    if by_priority then
        table.insert(hints, { key = "{/}", label = "group" })
    elseif view.by_session or has_other_hosts(self.cache.rows) then
        table.insert(hints, { key = "{/}", label = view.by_session and "session" or "host" })
    end
    if view.priorities then
        table.insert(hints, { key = "s", label = by_priority and "by session" or "by priority" })
    end
    for _, binding in ipairs(view.keys) do
        if binding.label then
            table.insert(hints, { key = binding.hint or binding.key, label = binding.label })
        end
    end
    local row = selected_row(self)
    if row and is_split(row) then
        table.insert(hints, { key = "t", label = pane_label(self, row) })
    end
    table.insert(hints, { key = "q/esc", label = "close" })
    frames.centred_hints(frame, frames.fitting(hints, frame.width))
end

local function draw(self, frame)
    -- rex can draw before create returns
    if not self.cache.shown then
        return
    end
    frame = frames.sub(frame, 1, 0, frame.width - 2, frame.height)
    local body, footer = frame:cut_bottom(1)
    draw_footer(self, footer)
    body = frames.sub(body, 0, 1, body.width, body.height - 1)
    local list, right
    if frame.width < SIDE_BY_SIDE_COLUMNS then
        list, right = body:cut_top(math.floor(body.height * 0.6))
    else
        list, right = body:cut_left(math.floor(body.width * 0.35))
        list = list:cut_right(2)
    end
    local header, count
    header, list = list:cut_top(1)
    count, list = list:cut_top(1)
    draw_header(self, header)
    draw_count(self, count)
    draw_list(self, draw_art(self, list))
    local row = selected_row(self)
    if row then
        preview.draw(right, self.cache.preview, shown_pane(self, row) or row.shown_block, pane_titles(self, row))
    end
    if self.cache.prompt then
        prompt.draw(body, self.cache.prompt, highlight_style(self))
    end
end

---@param views switcher.View[]
---@param name string
---@return integer
local function view_index(views, name)
    for i, view in ipairs(views) do
        if view.name == name then
            return i
        end
    end
    return 1
end

-- a view key pressed over the open switcher. the key's action waits for this, and
-- rex runs one action at a time, so a view listed by an action is shown after it returns
local function show_or_close(self, args)
    self:after(0, function()
        local cache = self.cache
        if cache.views[cache.view].name == args.view then
            focus.back(self)
            return
        end
        cache.prompt = nil
        show_view(self, view_index(cache.views, args.view))
        self:redraw()
    end)
    return {}
end

-- hub.lua's call: takes what it read, returns what to read or do next
local function sync(self, report)
    local cache = self.cache
    local remote = remotes.get(self, report.host)
    local received = remotes.receive(self, remote, report, cache.views[cache.view].name)
    if received == "close" then
        self:after(0, function()
            focus.back(self)
        end)
    elseif received == "list" then
        if cache.prompt and cache.prompt.waiting_on == report.host and #remote.calls == 0 then
            cache.prompt = nil
        end
        merge_rows(self)
        refilter(self)
    end
    cache.seen = report.seen or cache.seen
    local row = selected_row(self)
    local key = row and not row.is_empty and row.host == report.host and preview_key(self, row)
    if received == "preview" and report.preview.key == key then
        cache.preview, cache.previewed = preview.parse(report.preview.boxes), key
    end
    if received or report.error then
        self:redraw()
    end
    local pane = key and shown_pane(self, row)
    local calls, jump_target = remote.calls, remote.jump
    remote.calls = {}
    if #calls == 0 then
        remote.jump = nil
    end
    return {
        view = cache.views[cache.view].name,
        revision = cache.revision,
        wants_seen = cache.views[cache.view].shows_unread and not constants.HAS_APP or nil,
        stepped_tabs = cache.stepped_tabs,
        calls = #calls > 0 and calls or nil,
        -- after the calls, which may move the tab it goes to
        jump = #calls == 0 and jump_target or nil,
        preview = key and {
            key = key,
            session = row.session,
            view = row.view,
            shown_block = pane or row.shown_block,
            whole_tab = not pane,
        } or nil,
    }
end

rex.block_type({
    name = constants.PLUGIN .. ".switcher",
    title = "Switcher",
    options = {
        client = "string",
        session = "string",
        window = "string?",
        block = "string?",
        view = "string",
        views = "any",
        colours = "any?",
        pins = "any?",
        host = "string?",
        hosts = "any?",
        project_dirs = "any?",
    },
    create = function(self)
        self:set_title("Switcher")
        self.cache.pane_only = false
        self.cache.preview = {}
        self.cache.revision = 0
        self.cache.tick = 0
        self.cache.stepped_tabs = {}
        -- by view index, the row and pane ids it was left on
        self.cache.left_on = {}
        self.cache.remotes = {}
        self.cache.pins = self.options.pins or {}
        local colours = self.options.colours or {}
        self.cache.colours = {
            highlight = colours.highlight or HIGHLIGHT,
            cyan = colours.cyan,
            purple = colours.purple,
            green = colours.green,
        }
        self.cache.views = {}
        self.cache.by_priority = {}
        for i, name in ipairs(self.options.views) do
            self.cache.views[i] = require("switcher.views." .. name)
            self.cache.by_priority[name] = self.cache.views[i].priorities and grouping.is_by_priority(name)
        end
        show_view(self, view_index(self.cache.views, self.options.view))
        self:every(PREVIEW_SECONDS, function()
            refresh_preview(self)
            self:redraw()
        end)
        self:every(LIST_SECONDS, function()
            refresh_list(self)
            self:redraw()
        end)
        self:every(ANIMATION_SECONDS, function()
            animate(self)
        end)
    end,
    methods = {
        show_or_close = {
            description = "Shows a view, or closes the switcher when it's already on it.",
            args = { view = "string" },
            run = show_or_close,
        },
        close = {
            description = "Closes the switcher.",
            args = {},
            run = function(self)
                self:after(0, function()
                    focus.back(self)
                end)
                return {}
            end,
        },
        sync = {
            description = "Takes what hosts/hub.lua read on another host, and returns what to read or do there next.",
            args = {
                host = "string",
                revision = "number?",
                rows = "any?",
                sessions = "any?",
                seen = "any?",
                preview = "any?",
                error = "string?",
                jumped = "boolean?",
                answer = "any?",
            },
            run = sync,
        },
    },
    key = handle_key,
    draw = draw,
})
