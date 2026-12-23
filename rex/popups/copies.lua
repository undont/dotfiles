-- copies what a scrollback list on another host asks for to this machine's
-- clipboard: the block can't reach the machine running the app, which runs one of
-- these per list. it ends when the list closes
-- run with: rex do copies.lua host=LABEL session=ID block=ID

package.path = rex.fs.script_dir():gsub("/popups$", "") .. "/?.lua;" .. package.path

local constants = require("switcher.constants")

local POLL_SECONDS = 0.1

local host = rex.server(tostring(rex.args.host))
local session, block = tostring(rex.args.session), tostring(rex.args.block)

host.call("session.attach", { session_id = session })
while true do
    local reply = host.call("block.method", {
        session_id = session,
        block_id = block,
        creator = constants.PLUGIN,
        method = "take_copy",
        args = {},
    })
    if not reply then
        return
    end
    if reply.text then
        rex.call("client.action", { action = "copy_text", args = { text = reply.text } })
    end
    rex.sleep(POLL_SECONDS)
end
