---@meta
-- LuaCATS stubs for the rex global, from https://www.superlogical.com/rex/docs/reference/lua
-- and reference/events. view shapes from `rex api describe session.view`
-- the docs leave out block plugins, `rex.fs`, `rex.text`, `rex.time` and `rex.lock`: those come
-- from the server/1.1.0 changelogs and from calling them on 1.1.0-snapshot.3749
-- `rex api list` and `rex api describe METHOD` have every method's own arguments
--
-- where a function exists: "config" is init.lua, "script" is `rex do`, "plugin" is a file
-- `rex.plugin` names. without a note it's in all three

---@class rex.Context
---@field session_id string
---@field block_id? string
---@field client_id? string
---@field origin? string "key", "palette", "api", "cli", or "timer" for rex.after/rex.every
---@field server? string

---@class rex.KeyEvent
---@field keybinding string
---@field prefix? string[] keys before it, for a sequence

---@class rex.Binding
---@field key string
---@field mode? string
---@field action? string
---@field fn? fun(ctx: rex.Context, ev: rex.KeyEvent): boolean?
---@field args? table
---@field source string e.g. `keys.lua:3`

---@class rex.Mode
---@field name string
---@field exclusive boolean
---@field source string

---@alias rex.ArgType "string"|"number"|"integer"|"boolean"|"object"|"array"|"any"|"string?"|"number?"|"integer?"|"boolean?"|"object?"|"array?"|"any?"

---@class rex.ActionSpec
---@field name string lowercase letters, digits and underscores
---@field title string shown in the command palette
---@field run fun(ctx: rex.Context, args: table): any
---@field description? string
---@field category? string defaults to `Actions`
---@field keywords? string
---@field args? table<string, rex.ArgType>|table JSON Schema or a name → type map
---@field repeats? boolean run again while the key is held

---@class rex.HostSpec
---@field label string
---@field endpoints? string[] tried in order
---@field endpoint? string
---@field id? string
---@field icon? string

---@alias rex.Rect number[] { x, y, w, h } fractions of the window

---@class rex.ViewBlock
---@field block_id string
---@field creator_name string
---@field flavor string
---@field host_id string
---@field label string
---@field owner? string

---@class rex.Split
---@field split_id string
---@field direction "horizontal"|"vertical"
---@field ratio number share `before` gets
---@field before rex.LayoutNode left or top
---@field after rex.LayoutNode right or bottom

---@class rex.LayoutNode
---@field rect rex.Rect
---@field block_id? string set only when split isn't
---@field split? rex.Split

---@class rex.Layer
---@field layer_id string
---@field kind "tiled"|"floating"
---@field bounds rex.Rect
---@field blocks rex.ViewBlock[]
---@field layout? rex.LayoutNode nil when the layer is empty
---@field state? "minimized"

---@class rex.Window
---@field window_id string
---@field label string
---@field focused_block_id? string
---@field zoomed_block_id? string
---@field layers rex.Layer[] back to front; the first is the tiled layer

---@class rex.View
---@field session_id string
---@field label string
---@field revision integer
---@field active_window_id? string
---@field windows rex.Window[]

---@class rex.LayoutSpec

---@alias rex.SessionMethod fun(args?: table): table?, string?

---@class rex.Session
---@field view fun(args?: { session_id?: string }): rex.View?, string?
---@field list_blocks rex.SessionMethod
---@field list_clients rex.SessionMethod
---@field describe_block rex.SessionMethod
---@field new_window rex.SessionMethod
---@field new_split rex.SessionMethod
---@field new_block rex.SessionMethod
---@field new_layer rex.SessionMethod
---@field close_window rex.SessionMethod
---@field close_layer rex.SessionMethod
---@field move_block rex.SessionMethod
---@field swap_blocks rex.SessionMethod
---@field detach_block rex.SessionMethod
---@field float_block rex.SessionMethod
---@field zoom_block rex.SessionMethod
---@field resize_pane rex.SessionMethod
---@field resize_layer rex.SessionMethod
---@field raise_layer rex.SessionMethod
---@field lower_layer rex.SessionMethod
---@field move_window rex.SessionMethod
---@field focus_block rex.SessionMethod
---@field focus_window rex.SessionMethod
---@field focus_direction rex.SessionMethod
---@field focus_next_pane rex.SessionMethod
---@field focus_previous_pane rex.SessionMethod
---@field focus_next_window rex.SessionMethod
---@field focus_previous_window rex.SessionMethod
---@field set_label rex.SessionMethod
---@field set_window_label rex.SessionMethod
---@field set_block_label rex.SessionMethod
---@field attach rex.SessionMethod
---@field detach rex.SessionMethod
---@field help rex.SessionMethod
---@field set_layer_state rex.SessionMethod
---@field own_block rex.SessionMethod
---@field disown_block rex.SessionMethod
---@field [string] rex.SessionMethod

---@alias rex.TerminalMethod
---| "format" | "process" | "pwd" | "title" | "size" | "write" | "input" | "reset" | "clear" | "resize"
---| "set_theme" | "program_status" | "program_resume_records" | "list_dir" | "ports" | "modes"
---| "input_mode" | "clipboard_read" | "blob_read" | "upload_begin" | "download_begin"

-- a block's own methods are called on it too, as in `b:write{ data = "ls\r" }`
---@class rex.BlockHandle
---@field id string
---@field session_id string
---@field [string] fun(self: rex.BlockHandle, args?: table): table?, string?
local BlockHandle = {}

---@param args? table
---@return table?, string?
function BlockHandle:close(args) end

---@param ev { type: string, [string]: any }
---@return true?, string?
function BlockHandle:event(ev) end

---@param name string
---@param args? table
---@return table?, string?
function BlockHandle:call(name, args) end

-- calling it makes a handle, on the current block without a target. raises without either
---@class rex.Block
---@overload fun(target?: string, creator?: string): rex.BlockHandle?, string?
local Block = {}

-- `block_id` defaults to the current block
---@param creator string|"com.superlogical.terminal"
---@param method rex.TerminalMethod|string
---@param args? table
---@return table?, string?
function Block.call(creator, method, args) end

---@class rex.Server
---@field session rex.Session
---@field block rex.Block
local Server = {}

---@param method string
---@param args? table
---@return table?, string?
function Server.call(method, args) end

---@class rex.ExecOpts
---@field cwd? string
---@field env? table<string, string|false> false removes a variable
---@field clear_env? boolean
---@field stdin? string
---@field timeout? number seconds until SIGTERM, then SIGKILL 2s later
---@field stdout? false
---@field stderr? false
---@field text? boolean

---@class rex.ExecStartOpts: rex.ExecOpts
---@field stdin? string|boolean true keeps stdin open for h:write
---@field stdout? false|fun(chunk: string)
---@field stderr? false|fun(chunk: string)
---@field detach? boolean outlive the action, handler or script that started it

---@class rex.ExecResult
---@field code integer -1 when a signal ended it
---@field signal? string
---@field stdout string
---@field stderr string
---@field timed_out boolean
---@field ok boolean

---@class rex.Process
---@field pid integer
local Process = {}

---@param seconds? number
---@return rex.ExecResult?, string?
function Process:wait(seconds) end

---@param data string
---@return true?, string?
function Process:write(data) end

function Process:close_stdin() end

---@param signal? string|integer defaults to SIGTERM
function Process:kill(signal) end

---@return boolean
function Process:running() end

---@class rex.Timer
local Timer = {}

function Timer:cancel() end

---@return boolean
function Timer:active() end

---@class rex.Exec
---@overload fun(argv: string[], opts?: rex.ExecOpts): rex.ExecResult?, string?
local Exec = {}

---@param argv string[]
---@param opts? rex.ExecStartOpts
---@return rex.Process?, string?
function Exec.start(argv, opts) end

---@class rex.ExecSessionOpts
---@field cwd? string
---@field block? string start where the program in this terminal is; cwd wins over it
---@field env? table<string, string|false> false removes a variable
---@field interactive? boolean read the shell's interactive startup files too
---@field timeout? number seconds, 10 when nil
---@field max_bytes? integer

---@class rex.ExecSessionResult
---@field code integer -1 when a signal or the timeout ended it
---@field output string
---@field timed_out boolean
---@field truncated boolean
---@field ok boolean

-- config and script. runs on the session's host, in a terminal that isn't shown
---@param argv string[]
---@param opts? rex.ExecSessionOpts
---@return rex.ExecSessionResult?, string?
function Exec.session(argv, opts) end

-- the login shell's PATH. nil and "not ready" until the shell has reported it
---@return string?, string?
function Exec.login_path() end

---@class rex.Event
---@field type string `block_event` for every terminal event
---@field session_id? string
---@field payload table
---@field block_id? string block events only
---@field creator_name? string block events only
---@field name? string block events only, without the creator
---@field [string] any

---@alias rex.EventName
---| "window_created" | "window_closed" | "window_label_changed" | "active_window_changed"
---| "block_created" | "block_closed" | "block_owner_changed" | "block_event"
---| "session_label_changed" | "session_view_changed"
---| "client_connected" | "client_disconnected" | "client_connection_changed" | "creator_changed"
---| "terminal.child_exited" | "terminal.pwd_changed" | "terminal.title_changed" | "terminal.bell"
---| "terminal.process_changed" | "terminal.ports_changed" | "terminal.size_changed"
---| "terminal.selection_copied" | "terminal.url_clicked" | "terminal.program_resume_changed"
---| "terminal.desktop_notification" | "terminal.progress_report"
---| "terminal.clipboard_written" | "terminal.program_status_changed" | "terminal.program_status_removed"
---| "session_created" | "session_destroyed" | "client_joined" | "client_left" | "client_changed"
---| "keymap_changed" | "hosts_changed" | "tailscale_status_changed"

---@class rex
---@field session rex.Session
---@field block rex.Block
---@field exec rex.Exec
---@field args table scripts only
---@field session_id string scripts only
---@field block_id? string scripts only
---@field client_id? string scripts only, the client `-C` names
---@field settings table plugins only, what `rex.plugin` was given
rex = {}

-- key bindings

---@param key string a key, a `>` sequence, or either prefixed with `mode/`
---@param action string
---@param args? table
---@overload fun(key: string, fn: fun(ctx: rex.Context, ev: rex.KeyEvent): boolean?)
function rex.bind(key, action, args) end

---@param key string
---@param target? string|function
---@return integer removed
---@overload fun(spec: { mode: string })
---@overload fun(binding: rex.Binding): integer
function rex.unbind(key, target) end

---@param name string
---@param options? { exclusive?: boolean }
function rex.mode(name, options) end

---@param filter? { key?: string, mode?: string, action?: string }
---@return rex.Binding[]
function rex.bindings(filter) end

---@return rex.Mode[]
function rex.modes() end

-- actions

---@param spec rex.ActionSpec
function rex.action(spec) end

---@param name string
---@param args? table
---@return any, string?
function rex.invoke(name, args) end

-- methods act on ctx.client_id when client_id is left out, and always go to the server running
-- the lua. a `rex do` script can't call the ones that act on the caller: set_label, undo_close
---@class rex.Client
---@field list fun(args?: table): { clients: table[] }?, string?
---@field inspect fun(args?: { client_id?: string }): table?, string?
---@field perform fun(args: { client_id?: string, action: string, args?: table }): table?, string?
---@field action fun(args: { action: string, args?: table }): any, string?
---@field key fun(args: table): table?, string?
---@field keymap fun(args?: table): table?, string?
---@field set_label fun(args: { label?: string }): table?, string?
---@field undo_close fun(args?: table): table?, string?
---@field [string] fun(args?: table): table?, string?
rex.client = {}

-- a client action such as `pane.zoom`. raises when there is no client
---@param name string
---@param args? table
function rex.client.queue(name, args) end

-- calling rex

---@param method string full name, e.g. `session.list`
---@param args? table
---@return table?, string?
function rex.call(method, args) end

rex.ui = {}

---@alias rex.NoAnswer "cancelled"|"timeout"|"no_client"|"unsupported"|"busy"|"failed"

-- asks in the command palette; config actions only. nil, a reason and a detail on no answer
---@param spec { title: string, placeholder?: string, value?: string, confirm?: string, timeout?: number }
---@return string?, rex.NoAnswer?, string?
function rex.ui.input(spec) end

---@param spec { title: string, placeholder?: string, value?: string, confirm?: string, timeout?: number, items: (string|{ id: string, title?: string, subtitle?: string, icon?: string, detail?: string, selected?: boolean })[], multiple?: boolean, allow_other?: boolean }
---@return string|string[]|{ text: string }|nil, rex.NoAnswer?, string?
function rex.ui.pick(spec) end

rex.layout = {}

---@param spec { flavor: string|"com.superlogical.terminal.shell", label?: string, options?: { command?: string[], shell?: string, cwd?: string, initial_input?: string, exit?: { on_completion?: boolean } } }
---@return rex.LayoutSpec
function rex.layout.block(spec) end

---@param ratio number share given to a
---@param a rex.LayoutSpec
---@param b rex.LayoutSpec
---@return rex.LayoutSpec
function rex.layout.horizontal(ratio, a, b) end

---@param ratio number share given to a
---@param a rex.LayoutSpec
---@param b rex.LayoutSpec
---@return rex.LayoutSpec
function rex.layout.vertical(ratio, a, b) end

-- events (script, and `rex.on` in a plugin too). in the config, `rex.on` does nothing

---@param event rex.EventName|string
---@param fn fun(ctx: rex.Context, ev: rex.Event)
function rex.on(event, fn) end

-- script only
---@param event rex.EventName|string
---@param filter? table|fun(ev: rex.Event, ctx: rex.Context): boolean
---@param timeout? number seconds
---@return rex.Event|nil ev, rex.Context|"timeout" ctx
---@overload fun(event: rex.EventName|string, timeout: number): rex.Event|nil, rex.Context|"timeout"
function rex.wait(event, filter, timeout) end

-- in the config, only pauses the action that calls it
---@param seconds number
function rex.sleep(seconds) end

-- seconds the action or callback has left before its time limit; math.huge without one
---@return number
function rex.time_left() end

-- script only
---@param code? integer
function rex.stop(code) end

-- in the config, 0 also runs it once after the server starts and after each reload. a timer there
-- has no client, so `client.perform` fails in it
---@param seconds number
---@param fn fun(ctx: rex.Context)
---@return rex.Timer
function rex.after(seconds, fn) end

-- script and plugin
---@param seconds number must be more than zero
---@param fn fun(ctx: rex.Context)
---@return rex.Timer
function rex.every(seconds, fn) end

-- hosts and other servers

---@param spec rex.HostSpec
function rex.host(spec) end

---@return string[]
function rex.servers() end

-- calls through it don't fill in session_id or block_id. raises for an unknown label
---@param label string
---@return rex.Server
function rex.server(label) end

-- settings (config, while the file loads)

---@param key string a dotted name, e.g. `resume.trust.claude.dir`
---@param value boolean|number|string|table false removes a named item
function rex.set(key, value) end

---@class rex.Matcher
---@overload fun(opts?: { prefix?: string }): rex.Matcher

-- what a resume rule's argument may be
rex.match = {}

---@type rex.Matcher
rex.match.uuid = nil

---@type rex.Matcher 1 to 128 letters, digits and underscores
rex.match.id = nil

---@type rex.Matcher never a flag or a path
rex.match.name = nil

---@type rex.Matcher any argument that isn't a flag; only with `detect = true`
rex.match.any = nil

---@param dir string absolute, or starting with `~`
---@return rex.Matcher
function rex.match.under(dir) end

-- files and text. a plugin's `rex.fs` calls are limited to 250 ms each, and fail in `draw`

rex.fs = {}

---@class rex.FileInfo
---@field kind "file"|"directory"|string
---@field size integer
---@field mtime number
---@field executable boolean

---@param path string
---@return string?, string?
function rex.fs.read(path) end

-- swaps the file whole, so a reader never sees half of it
---@param path string
---@param data string
---@return true?, string?
function rex.fs.write(path, data) end

---@param path string
---@return boolean
function rex.fs.exists(path) end

---@param path string
---@param opts? { follow?: boolean } follow = false describes a link itself
---@return rex.FileInfo?, string?
function rex.fs.stat(path, opts) end

---@param path string
---@return { name: string, kind: string, link?: boolean }[]?, string? a link has its target's kind
function rex.fs.list(path) end

---@param path string
---@param opts? { exclusive?: boolean } exclusive fails when it already exists
---@return true?, string?
function rex.fs.mkdir(path, opts) end

---@param target string
---@param path string the link's
---@return true?, string?
function rex.fs.symlink(target, path) end

---@param path string
---@return true?, string?
function rex.fs.remove(path) end

---@param path string
---@return string?, string?
function rex.fs.realpath(path) end

---@return string
function rex.fs.home_dir() end

-- the folder of the file that calls it
---@return string
function rex.fs.script_dir() end

-- widths are in terminal cells
rex.text = {}

---@param text string
---@return integer
function rex.text.width(text) end

-- adds spaces on the right
---@param text string
---@param width integer
---@return string
function rex.text.pad(text, width) end

---@param text string
---@param width integer
---@param tail? string ends a cut text, within width
---@return string
function rex.text.truncate(text, width, tail) end

-- keeps the end of the text
---@param text string
---@param width integer
---@param head? string starts a cut text, within width
---@return string
function rex.text.truncate_left(text, width, head) end

---@param text string
---@param width integer
---@return string[]
function rex.text.wrap(text, width) end

rex.time = {}

---@return number seconds since 1970
function rex.time.now() end

-- only for measuring how long something takes
---@return number seconds
function rex.time.monotonic() end

---@param time number
---@return string? rfc 3339, in utc
---@return string? err
function rex.time.format(time) end

---@param text string rfc 3339
---@return number?, string?
function rex.time.parse(text) end

---@class rex.Lock
local Lock = {}

function Lock:release() end

-- doesn't wait: nil and "busy" when it's already held. only seen by the same lua environment: two
-- scripts, or a script and the config, can both hold one name
---@param name string
---@return rex.Lock?, string?
function rex.lock(name) end

-- block plugins

---@class rex.PluginSpec
---@field name string e.g. `com.example.notes`, which its block types' names start with
---@field module? string a lua module found on package.path; this or command
---@field command? string[]
---@field settings? table `rex.settings` in the plugin
---@field env? table<string, string>

-- config, while the file loads
---@class rex.PluginApi
---@overload fun(spec: rex.PluginSpec)
rex.plugin = {}

---@param name string
---@return any, string?
function rex.plugin.restart(name) end

---@class rex.BlockKeyEvent
---@field key string e.g. "a", "?", "enter", "esc", "ctrl+d"
---@field text? string what it types

---@class rex.BlockMethod
---@field run fun(self: rex.PluginBlock, args: table): table?
---@field title? string also lists it as an action
---@field description? string
---@field category? string
---@field keywords? string
---@field repeats? boolean
---@field args? table<string, rex.ArgType>|table
---@field keys? string|table default keys, from server 1.1.0-preview.4

---@class rex.BlockTypeSpec
---@field name string the plugin's name and a flavor, e.g. `com.example.notes.list`
---@field title string
---@field draw fun(self: rex.PluginBlock, frame: rex.Frame) can't emit, wait or use the disk
---@field description? string
---@field options? table<string, rex.ArgType>|table
---@field create? fun(self: rex.PluginBlock)
---@field close? fun(self: rex.PluginBlock)
---@field key? fun(self: rex.PluginBlock, ev: rex.BlockKeyEvent)
---@field keys? table<string, fun(self: rex.PluginBlock)> by key, tried before `key`
---@field methods? table<string, rex.BlockMethod> callable with `block.method`
---@field events? table<string, table<string, rex.ArgType>> the fields of each event `self:emit` sends
---@field on? table<string, function> events the block receives

-- plugin, while the file loads
---@param spec rex.BlockTypeSpec
function rex.block_type(spec) end

-- a block handles one callback at a time
---@class rex.PluginBlock
---@field id string
---@field options table
---@field state table saved, and restored with the block
---@field cache table not saved
local PluginBlock = {}

function PluginBlock:redraw() end

-- the callback that calls it stops at its next wait, such as an api call
function PluginBlock:close() end

---@param title string
function PluginBlock:set_title(title) end

-- to the clipboard of the client using the block
---@param text string
function PluginBlock:copy(text) end

---@param name string one of the block type's events
---@param fields? table
function PluginBlock:emit(name, fields) end

-- asks for a line of text
---@param spec { title: string }
---@return string?, string?
function PluginBlock:input(spec) end

---@param seconds number
---@param fn function
---@return rex.Timer
function PluginBlock:after(seconds, fn) end

---@param seconds number must be more than zero
---@param fn function
---@return rex.Timer
function PluginBlock:every(seconds, fn) end

-- plugin only
rex.tui = {}

---@alias rex.Colour string|integer|{ light: string|integer, dark: string|integer } a name, "#rrggbb", or 0 to 255

---@class rex.StyleSpec
---@field fg? rex.Colour
---@field bg? rex.Colour
---@field bold? boolean
---@field dim? boolean
---@field italic? boolean
---@field underline? boolean
---@field reverse? boolean
---@field strikethrough? boolean
---@field link? string a url

---@class rex.Span styled text
---@alias rex.Text string|number|rex.Span

-- calling it styles text
---@class rex.Style
---@overload fun(...: rex.Text): rex.Span

---@param spec rex.StyleSpec
---@return rex.Style
function rex.tui.style(spec) end

-- a line of text being edited
---@class rex.Field
---@field text string
local Field = {}

---@param ev rex.BlockKeyEvent
---@return boolean handled
function Field:key(ev) end

---@param text string
function Field:insert(text) end

---@param spec? { text?: string }
---@return rex.Field
function rex.tui.field(spec) end

-- scrolling text
---@class rex.TextView
---@field text string
---@field wrap boolean
---@field line_numbers boolean
---@field line_count integer
local TextView = {}

---@param ev rex.BlockKeyEvent
---@return boolean handled
function TextView:key(ev) end

---@param lines integer
function TextView:scroll(lines) end

---@param spec? { text?: string, wrap?: boolean, line_numbers?: boolean }
---@return rex.TextView
function rex.tui.text_view(spec) end

---@class rex.ListColumn
---@field width? integer|"auto"
---@field min_width? integer
---@field max_width? integer
---@field align? "left"|"right"

---@class rex.ListSpec
---@field items (rex.Text|rex.Text[])[] a row with several columns is a table
---@field columns? (integer|"auto"|rex.ListColumn)[] required for rows with several
---@field selected? integer
---@field selected_style? rex.Style

---@class rex.ListView
---@field top integer the first item shown
---@field height integer

-- an area to draw in. columns and rows count from 1, and what's outside is cut
---@class rex.Frame
---@field width integer
---@field height integer
local Frame = {}

---@param x integer
---@param y integer
---@param ... rex.Text
---@return integer x the column after the text
function Frame:print(x, y, ...) end

-- ends at the right edge
---@param y integer
---@param ... rex.Text
---@return integer x the column it starts at
function Frame:print_right(y, ...) end

---@param style? rex.Style
function Frame:fill(style) end

---@param spec rex.ListSpec
---@return rex.ListView
function Frame:list(spec) end

---@param hints { key: string, label: string }[]
function Frame:hints(hints) end

---@param field rex.Field
function Frame:field(field) end

---@param view rex.TextView
function Frame:text_view(view) end

---@param i integer
---@return rex.Frame one row high
function Frame:row(i) end

---@param n integer
---@return rex.Frame cut, rex.Frame rest
function Frame:cut_top(n) end

---@param n integer
---@return rex.Frame cut, rex.Frame rest
function Frame:cut_bottom(n) end

---@param n integer
---@return rex.Frame cut, rex.Frame rest
function Frame:cut_left(n) end

---@param n integer
---@return rex.Frame cut, rex.Frame rest
function Frame:cut_right(n) end

-- profiling

---@class rex.Profile tostring() has its slowest lines
---@field duration number
---@field interval number seconds each sample stands for
---@field samples integer
---@field dropped integer
---@field lines { source: string, line: integer, samples: integer }[]
---@field functions { name: string, source: string, line: integer, self: integer, total: integer }[]

rex.profile = {}

---@param opts? { interval?: number }
function rex.profile.start(opts) end

---@return rex.Profile?
function rex.profile.stop() end

-- how often each of a plugin's callbacks ran, and for how long
---@return table
function rex.profile.callbacks() end

-- other

rex.json = {}

-- decoded in place of null with keep_null
---@type userdata
rex.json.null = nil

-- keeps an empty list a list when encoded
---@param list? table
---@return table
function rex.json.array(list) end

---@param value any
---@param opts? { indent?: boolean }
---@return string?, string?
function rex.json.encode(value, opts) end

---@param text string
---@param opts? { keep_null?: boolean }
---@return any, string?
function rex.json.decode(text, opts) end

---@param level "debug"|"info"|"warn"|"error"
---@param message string
---@overload fun(message: string)
function rex.log(level, message) end
