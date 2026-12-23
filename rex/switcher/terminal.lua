-- calls a method of any terminal on a server. rex.block.call only reaches the
-- session the calling block is in

local common = require("switcher.common")

---@class servers.Server
---@field call fun(method: string, args: table): table?, string?

---@param server servers.Server
---@param session_id string attached first with session.attach
---@param block_id string
---@param method rex.TerminalMethod
---@param args? table
---@return table?, string?
return function(server, session_id, block_id, method, args)
    return server.call("block.method", {
        session_id = session_id,
        block_id = block_id,
        creator = common.TERMINAL,
        method = method,
        args = args or {},
    })
end
