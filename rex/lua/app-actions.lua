-- actions called on the machine running the app

-- copies text to this machine's clipboard, for the url and path lists and for a
-- yank on another host's session (bash/copy-in-app.sh), whose OSC 52 the app ignores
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
