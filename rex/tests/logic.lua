-- the rex config's logic that needs no server. prints "ok" or "FAIL", then the
-- check's name, for test-rex-logic.sh to count
-- run with: luajit rex/tests/logic.lua REX_DIR

local root = arg[1]
package.path = root .. "/?.lua;" .. root .. "/?/init.lua;" .. package.path

local function check(name, ok)
    print((ok and "ok" or "FAIL") .. "\t" .. name)
end

---@param name string
---@param want string
---@param got string
local function same(name, want, got)
    check(want == got and name or string.format("%s: wanted '%s', got '%s'", name, want, got), want == got)
end

---@param items { text: string }[]
---@return string
local function texts(items)
    local out = {}
    for i, item in ipairs(items) do
        out[i] = item.text
    end
    return table.concat(out, " ")
end

local search = require("switcher.ui.search")

for _, case in ipairs({
    { "words in any order", "nvim dot", "dotfiles:2 nvim", true },
    { "every word has to match", "dot emacs", "dotfiles:2 nvim", false },
    { "it isn't fuzzy", "dtfls", "dotfiles", false },
    { "! excludes", "dot !dev", "dot-dev", false },
    { "^ matches the start", "^dev", "dot-dev", false },
    { "$ matches the end", "dev$", "dot-dev", true },
    { "^ and $ match the whole text", "^dot$", "dotfiles", false },
    { "lowercase matches any case", "dot", "DotFiles", true },
    { "a capital counts", "Dot", "dotfiles", false },
    { "an operator alone matches everything", "! ^ $", "dotfiles", true },
    { "lua's pattern characters are literal", "a.b%d", "axb1", false },
}) do
    check("search: " .. case[1], search.matches(search.parse(case[2]), case[3]) == case[4])
end
check("search: a host's name finds its rows", search.matches(search.parse("^home pi"), "homelab", "pi"))
check("search: and excludes them", not search.matches(search.parse("!pi"), "homelab", "pi"))
check("search: a path's spaces are kept", not search.matches(search.literal("~/a b"), "~/a/b"))
same(
    "search: the start of a name ranks first, then of a word, then the rest",
    "ai-config work-ai daily other-daily",
    texts(search.ranked(search.parse("ai"), {
        { text = "daily" },
        { text = "other-daily" },
        { text = "work-ai" },
        { text = "ai-config" },
    }))
)

local keys_ui = require("switcher.ui.keys")

same("keys: a shifted character is what it types", "}", keys_ui.name({ key = "}", text = "}" }))
same("keys: on an older server too", "}", keys_ui.name({ key = "shift+]", text = "}" }))
same("keys: shift+tab keeps its name", "shift+tab", keys_ui.name({ key = "shift+tab" }))

local paths = require("popups.paths")

same(
    "paths: the newest line first, a bare folder last, and no URLs",
    "./x.sh src/a.ts:12 rex/init.lua:42 maps/geo",
    texts(paths.find({ "(rex/init.lua:42)", "maps/geo https://acme.dev/a.lua", './x.sh: "src/a.ts:12:3",' }))
)
local item = paths.find({ "/tmp/file.lua:7:" })[1]
check("paths: the line is apart from the path", item.path == "/tmp/file.lua" and item.line == "7")

same(
    "urls: newest first, once each, without trailing punctuation",
    "https://acme.dev/b https://acme.dev/a_(c)",
    texts(require("popups.urls").find({ "https://acme.dev/b", "https://acme.dev/a_(c).", "(https://acme.dev/b)," }))
)

local jumplist = require("history.jumplist")

local tabs = { "a", "b", "c" }
check("history: the tab you're on is no visit", not jumplist.visit(tabs, 0, "c"))
jumplist.visit(tabs, 0, "a")
same("history: a visited tab moves to the end", "b c a", table.concat(tabs, " "))
jumplist.visit(tabs, 2, "d")
same("history: so does the one it was visited from", "c a b d", table.concat(tabs, " "))

---@param config? table
---@return string actions, string keys, string? err
local function setup(config)
    local actions, keys = {}, {}
    _G.rex = {
        fs = {
            script_dir = function()
                return root .. "/switcher"
            end,
            exists = function()
                return false
            end,
        },
        plugin = function() end,
        action = function(action)
            if action.name:find("^switch_") then
                table.insert(actions, action.name)
            end
        end,
        bind = function(key)
            table.insert(keys, key)
        end,
    }
    for name in pairs(package.loaded) do
        if name:find("^switcher") then
            package.loaded[name] = nil
        end
    end
    local ok, err = pcall(require("switcher").setup, config)
    return table.concat(actions, " "), table.concat(keys, " "), not ok and err or nil
end

local actions, keys = setup()
same("setup: every view by default", "switch_session switch_block switch_agent switch_nvim switch_process", actions)
same("setup: and no keys", "", keys)
actions, keys = setup({ views = { { "nvim", key = "ctrl+g" }, { "blocks" } } })
same("setup: only the listed views, in order", "switch_nvim switch_block", actions)
same("setup: with their keys", "ctrl+g", keys)
local _, pin_keys = setup({ views = { { "sessions" } }, pin_prefix = "`>" })
same("setup: the prefix and a number go to a pin", "`>1 `>2 `>3 `>4 `>5 `>6 `>7 `>8 `>9", pin_keys)
actions, keys = setup({ views = { { "nvim", key = { "ctrl+g", "cmd+g" } } } })
same("setup: a view can have several keys", "ctrl+g cmd+g", keys)
same("setup: and one action for them", "switch_nvim", actions)
local _, _, err = setup({ views = { { "session" } } })
check("setup: an unknown view names the real ones", err ~= nil and err:find("sessions, blocks", 1, true) ~= nil)
_, _, err = setup({ views = { { "blocks" }, { "blocks" } } })
check("setup: a repeated view is refused", err ~= nil and err:find("twice", 1, true) ~= nil)

-- after setup, since it needs the stub
local server = require("switcher.server")

local function terminal(id)
    return { block_id = id, creator_name = "com.superlogical.terminal" }
end
local window = {
    layers = {
        {
            kind = "tiled",
            layout = {
                split = {
                    before = { block_id = "left" },
                    after = {
                        split = { before = { block_id = "page" }, after = { block_id = "right" } },
                    },
                },
            },
            blocks = { terminal("left"), { block_id = "page", creator_name = "acme.page" }, terminal("right") },
        },
    },
}
same("panes: the focused one comes first", "right", server.next_terminal(window, "right"))
same("panes: then the ones after it, wrapping around", "left", server.next_terminal(window, "right", "right"))
check("panes: and nothing once all were shown", server.next_terminal(window, "right", "left") == nil)
same("panes: one that isn't a terminal is skipped", "right", server.next_terminal(window, "page", "left"))

_G.rex.fs.read = function(path)
    return path:find("/recent$") and "old\t\t\nnew\t\t\n" or nil
end
local TITLES = { left = "nvim ~/a", right = "\226\156\179 fix the bug" }
local PROGRAMS = { left = "nvim", right = "claude" }
local REPLIES = {
    ["session.list"] = function()
        return { sessions = { { session_id = "old", label = "one" }, { session_id = "new", label = "two" } } }
    end,
    ["session.attach"] = function()
        return { view = { windows = { window } } }
    end,
    ["block.method"] = function(args)
        if args.method == "title" then
            return { title = TITLES[args.block_id] }
        end
        return { foreground = { argv0 = PROGRAMS[args.block_id] } }
    end,
}
local blocks = require("switcher.rows.blocks").list({
    server = {
        call = function(method, args)
            return REPLIES[method](args)
        end,
    },
})
same(
    "blocks: the last viewed session first, its panes in layout order, titles without the program",
    "two:1.1 nvim ~/a two:1.3 claude fix the bug one:1.1 nvim ~/a one:1.3 claude fix the bug",
    texts(blocks)
)

local dirs = require("switcher.projects.dirs")
local TREE = {
    ["/h/code"] = { "acme", "acme-worktrees" },
    ["/h/code/acme-worktrees"] = { "fix" },
    ["/h/playground"] = { "toy" },
}
local lister = {
    home = "/h",
    children = function(dir)
        return TREE[dir] or {}
    end,
}
local extra = dirs.expand({ "~/notes/", "/srv/a b", "~/code/acme" }, "/h")
local found, owner = dirs.list(lister, nil, extra)
same(
    "dirs: the extra ones, then each root's, with worktrees, once each",
    "/h/notes,/srv/a b,/h/code/acme,/h/code/acme-worktrees,/h/code/acme-worktrees/fix,/h/playground/toy",
    table.concat(found, ",")
)
same("dirs: a worktree has its project", "acme", tostring(owner["/h/code/acme-worktrees/fix"]))
found = dirs.list(lister, "/h/playground", {})
same("dirs: PROJECT_DIRS replaces the usual roots", "/h/playground/toy", table.concat(found, ","))
local names = {}
for i, dir in ipairs({ "/h/code/jiru.nvim", "/h/.ai", "/h/mind palace/", "/h/code/acme_2" }) do
    names[i] = dirs.session_name(dir)
end
same("dirs: a session has its dir's name", "jiru.nvim .ai mind palace acme_2", table.concat(names, " "))
same("dirs: ~ only stands in for home itself", "~/code /home2/code", dirs.short("/h/code", "/h") .. " " .. dirs.short("/home2/code", "/h"))
_G.rex.fs.read = function()
    return "pi:/b\n/c\n"
end
same("dirs: the last picked first, then by name", "/c /a /b", table.concat(dirs.by_recency({ "/b", "/a", "/c" }), " "))
same("dirs: by its own host's picks", "/b /a /c", table.concat(dirs.by_recency({ "/a", "/c", "/b" }, "pi:"), " "))

local NAV_FILES = {
    history = "\tours\tours-tab\nunknown\tx\tx-tab\noff\ta\ta-tab\noff\tb\tb-tab\npi\tclosed\tc-tab\npi\tpi\tpi-tab\n\there\there-tab\n",
    position = "0",
}
local asked, shown, waits = {}, {}, 0
local lock = { release = function() end }
local function attach(label)
    return function(method, args)
        if method ~= "session.attach" then
            return {}
        end
        table.insert(asked, args.session_id)
        if label == "off" then
            return nil, "connection refused"
        elseif args.session_id == "closed" then
            return nil, "not found (status=404 code=session_not_found)"
        end
        -- the pi's tab closed, but its session didn't
        local window_id = label == "pi" and "another-tab" or args.session_id .. "-tab"
        return { view = { active_window_id = window_id, windows = { { window_id = window_id } } } }
    end
end
_G.rex = {
    fs = {
        read = function(path)
            return NAV_FILES[path:match("[^/]*$")]
        end,
        write = function(path, text)
            NAV_FILES[path:match("[^/]*$")] = text
            return true
        end,
        mkdir = function() end,
    },
    lock = function()
        waits = waits + 1
        return waits > 2 and lock or nil
    end,
    sleep = function() end,
    servers = function()
        return { "off", "pi" }
    end,
    server = function(label)
        return { call = attach(label) }
    end,
    call = attach(),
    client = {
        perform = function(request)
            table.insert(shown, request.args.session_id)
            return {}
        end,
    },
}
require("history.nav").step(1)({ session_id = "here", client_id = "app" })
same("nav: a host that doesn't answer is asked once", "here pi closed b ours", table.concat(asked, " "))
same("nav: and the first tab still open is shown", "ours 6", table.concat(shown, " ") .. " " .. NAV_FILES.position)
check("nav: after an earlier press has finished", waits == 3)

_G.rex = {
    tui = {
        style = function(attrs)
            return function(text)
                return { text = text, dim = attrs.dim, fg = attrs.fg }
            end
        end,
    },
    text = {
        -- zero for the combining marks used below
        width = function(char)
            return char:find("^\204") and 0 or 1
        end,
    },
}
local ansi = require("switcher.ui.ansi")

local IMAGE_CELL = "\244\142\187\174"
local spans = ansi.lines("│\27[32m" .. IMAGE_CELL .. "\204\133\204\141" .. IMAGE_CELL .. "\27[39m│")[1]
same("preview: an image's cells are blocks, without their marks", "│ ░ ░ │", texts(spans))
check("preview: dim, and not in the image's own colour", spans[2].dim and spans[2].fg == nil)
same("preview: text after an image is kept", "░ é", texts(ansi.lines(IMAGE_CELL .. "\204\133é")[1]))

local seen = require("switcher.seen")

---@param block string
---@param date string
---@param record? string
---@return string
local function dict(block, date, record)
    local fields = "<key>block</key>\n<string>" .. block .. "</string>\n<key>date</key>\n<date>" .. date .. "</date>\n"
    return "<dict>\n" .. fields .. "<key>record</key>\n<string>" .. (record or "") .. "</string>\n</dict>\n"
end

local statuses = seen.parse(
    "<key>alerted</key>\n<array>\n"
        .. dict("new", "2026-01-01T10:00:09Z")
        .. "</array>\n<key>receipts</key>\n<array>\n"
        .. dict("old", "2026-01-01T10:00:05Z")
        .. dict("old", "2026-01-01T09:00:00Z")
        .. dict("new", "2026-01-01T10:00:00Z")
        .. dict("child", "2026-01-01T10:00:09Z", "build")
        .. "</array>\n<key>Workspace.unreadMarks</key>\n<array>\n"
        .. dict("marked", "2026-01-01T10:00:00Z")
        .. "</array>"
)
for _, case in ipairs({
    { "a status you've seen", { block = "old", state = "done" }, false },
    { "one newer than the last you saw", { block = "new", state = "done" }, true },
    { "one on a pane you haven't seen", { block = "other", state = "blocked" }, true },
    { "a seen child record says nothing of the root", { block = "child", state = "done" }, true },
    { "working is never unread", { block = "new", state = "working" }, false },
    { "nor idle", { block = "new", state = "idle" }, false },
    { "unless you marked it", { block = "marked", state = "idle" }, true },
}) do
    case[2].updated_at = "2026-01-01T10:00:05.646921Z"
    check("unread: " .. case[1], seen.is_unread(statuses, case[2]) == case[3])
end
check("unread: nothing is, without the app's statuses", seen.parse("<dict></dict>") == nil)
check("unread: no marks is fine", next(seen.parse("<key>receipts</key>\n<array/>").marked) == nil)

local grouping = require("switcher.grouping")
local PRIORITIES = { { states = { "failed" } }, { states = { "running" } }, { states = { "done", "idle" } } }
same(
    "grouping: by priority, newest first, and otherwise as they were",
    "new-fail old-fail run done idle unknown",
    texts(grouping.sorted({
        { text = "idle", state = "idle", since = 10 },
        { text = "done", state = "done", since = 20 },
        { text = "unknown", state = "" },
        { text = "old-fail", state = "failed", since = 5 },
        { text = "run", state = "running" },
        { text = "new-fail", state = "failed", since = 90 },
    }, PRIORITIES))
)
for _, case in ipairs({
    { "the app's machine has no name", nil, "this mac", "dot-dev" },
    { "from another host too", "this mac", "pi", "dot-dev" },
    { "another host has one", "pi", "this mac", "dot-dev · pi" },
    { "from there too", nil, "pi", "dot-dev · pi" },
}) do
    same("places: " .. case[1], case[4], grouping.place({ place = "dot-dev:2.1", host = case[2] }, case[3]))
end

local pins = require("switcher.pins.saved")
local function pinned(session, host)
    return { host = host or "this mac", session = session, label = "name-" .. session }
end
---@param by_slot pins.Pins
---@return string
local function slots(by_slot)
    local out = {}
    for slot = 1, pins.SLOTS do
        local pin = by_slot[tostring(slot)]
        table.insert(out, pin and slot .. "=" .. pin.host .. ":" .. pin.session or nil)
    end
    return table.concat(out, " ")
end
local one = pins.toggle({}, "1", pinned("a"))
same("pins: a session goes in its slot", "1=this mac:a", slots(one))
same("pins: its own number unpins it", "", slots(pins.toggle(one, "1", pinned("a"))))
same("pins: another number moves it", "2=this mac:a", slots(pins.toggle(one, "2", pinned("a"))))
same("pins: a taken slot goes to the new one", "1=this mac:b", slots(pins.toggle(one, "1", pinned("b"))))
same("pins: hosts are apart", "1=this mac:a 2=pi:a", slots(pins.toggle(one, "2", pinned("a", "pi"))))
local listed = { { session_id = "new", label = "name-a" }, { session_id = "a", label = "renamed" } }
same("pins: a session is found by id first", "a", pins.find(listed, pinned("a")).session_id)
same("pins: then by name", "new", pins.find({ listed[1] }, pinned("a")).session_id)
check("pins: a closed one isn't found", pins.find({}, pinned("a")) == nil)
