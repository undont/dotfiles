-- actions the other hosts call on the machine running the app: copy text,
-- remember a popup's size

local layers = require("layers")

-- copies text to this machine's clipboard, for a yank on another host's
-- session (bash/copy-in-app.sh), whose OSC 52 the app ignores
rex.action({
    name = "copy_text",
    title = "Copy Text",
    args = { text = "string" },
    run = function(_, args)
        -- pbcopy reads stdin in the locale's encoding, and the server's
        -- environment has none, which reads UTF-8 as Mac Roman
        rex.exec({ "pbcopy" }, { stdin = args.text, env = { LANG = "en_US.UTF-8" } })
    end,
})

rex.action({
    name = "save_popup_size",
    title = "Save Popup Size",
    args = { key = "string", columns = "number", rows = "number" },
    run = function(_, args)
        local lines = {}
        local f = io.open(layers.POPUP_SIZES, "r")
        if f then
            for line in f:lines() do
                if line:match("^(%S+)") ~= args.key then
                    table.insert(lines, line)
                end
            end
            f:close()
        end
        table.insert(lines, string.format("%s %d %d", args.key, args.columns, args.rows))
        local tmp = layers.POPUP_SIZES .. ".tmp"
        local out = io.open(tmp, "w")
        if not out then
            return
        end
        out:write(table.concat(lines, "\n"), "\n")
        out:close()
        os.rename(tmp, layers.POPUP_SIZES)
    end,
})
