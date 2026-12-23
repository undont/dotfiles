-- the nvim view: every pane running nvim, with its directory

local logo = require("switcher.ui.logo")
local programs = require("switcher.programs")
local rows = require("switcher.rows.nvim")

local PROGRAM = "nvim"

return {
    name = PROGRAM,
    starts_on = "block",
    list = rows.list,
    art = function(colours)
        return logo.program(PROGRAM, colours)
    end,
    art_height = 3,
    columns = { { max_width = 24 }, {} },
    cells = function(row)
        return { row.place, row.cwd }
    end,
    keys = {
        {
            key = "n",
            label = "new",
            run = function(self, row)
                programs.create(self, PROGRAM, row)
            end,
        },
        { key = "x", label = "kill", needs_row = true, run = programs.kill },
    },
}
