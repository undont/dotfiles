-- a copy of the tab holding a block beside it: same layout, directories and
-- scrollback, and the copy becomes the active tab
-- run with: rex do duplicate-tab.lua session=ID block=ID client=ID

package.path = os.getenv("HOME") .. "/.config/rex/?.lua;" .. package.path

local common = require("switcher.common")

local session, block = tostring(rex.args.session), tostring(rex.args.block)

---@return rex.Window?
local function tab()
    local view = common.view(session)
    for _, window in ipairs(view and view.windows or {}) do
        for _, layer in ipairs(window.layers) do
            for _, candidate in ipairs(layer.blocks) do
                if candidate.block_id == block then
                    return window
                end
            end
        end
    end
end

local window = tab()
if not window then
    return
end
local new = common.snapshot_windows(session, { window })[1]
new.session_id = session
new.focus = true
local created = rex.session.new_window(new)
common.show_in_client(tostring(rex.args.client), session, created.window_id)
