-- this host's processes, for a switcher or history/watcher.lua on any host: their records
-- are files, and an action runs on the host it's sent to

local procs = require("switcher.processes.records")

rex.action({
    name = "switcher_list_processes",
    title = "List Processes (for the switcher)",
    run = function()
        return procs.rows()
    end,
})

-- each takes one of the rows
for name, action in pairs({
    switcher_dismiss_process = { title = "Stop or Clear a Process (for the switcher)", run = procs.dismiss },
    switcher_kill_process = { title = "Kill a Process (for the switcher)", run = procs.kill },
    switcher_restart_process = { title = "Restart a Process (for the switcher)", run = procs.restart },
    switcher_rerun_process = { title = "Type a Finished Process Again (for the switcher)", run = procs.rerun },
}) do
    rex.action({
        name = name,
        title = action.title,
        args = { type = "string", session = "string", block = "string", epoch = "number" },
        run = function(_, args)
            action.run(args)
        end,
    })
end

rex.action({
    name = "switcher_clear_finished_processes",
    title = "Clear a Pane's Finished Processes (for the history watcher)",
    args = { block = "string" },
    run = function(_, args)
        procs.clear_block(args.block)
    end,
})
