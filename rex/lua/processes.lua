-- this host's processes, for a switcher or recent.lua on any host: their records
-- are files, and an action runs on the host it's sent to

local procs = require("procs")

rex.action({
    name = "list_processes",
    title = "List Processes (for the switcher)",
    run = function()
        return procs.rows()
    end,
})

rex.action({
    name = "dismiss_process",
    title = "Stop or Clear a Process (for the switcher)",
    args = { type = "string", session = "string", block = "string", epoch = "number", mode = "string?" },
    run = function(_, args)
        procs.dismiss(args)
    end,
})

rex.action({
    name = "rerun_process",
    title = "Rerun a Finished Process (for the switcher)",
    args = { type = "string", session = "string", block = "string", epoch = "number", mode = "string?" },
    run = function(_, args)
        procs.rerun(args)
    end,
})

rex.action({
    name = "clear_finished_processes",
    title = "Clear a Pane's Finished Processes (for recent.lua)",
    args = { block = "string" },
    run = function(_, args)
        procs.clear_block(args.block)
    end,
})
