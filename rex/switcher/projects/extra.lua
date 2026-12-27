-- the project_dirs in local.lua that apply to a host. list entries are every host's,
-- a table under a rex label is that host's. this machine's label is the app's

local hosts = require("switcher.hosts")

local M = {}

---@param ctx rex.Context
---@param host? string a rex.servers() label, or nil for the machine running the app
---@param listed table
---@return string[] dirs `~` allowed
function M.on(ctx, host, listed)
    local label = host or hosts.client_label(ctx.client_id)
    local extra = {}
    for _, dirs in ipairs({ listed, listed[label] or {} }) do
        for _, dir in ipairs(dirs) do
            table.insert(extra, dir)
        end
    end
    return extra
end

return M
