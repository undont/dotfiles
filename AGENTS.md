# AGENTS.md

Personal dotfiles for macOS/Linux development environment. Manages configuration for zsh, tmux, neovim, zed, ghostty, karabiner, and keyd.

## Quick Reference

```bash
make              # Show all available targets
make test         # Run all tests
make lint         # Run all linters (shell, zsh, lua, theme contrast)
```

`scripts/install/install-packages.sh` handles native installs outside the Brewfile. Ollama is `full` only on both platforms. Switching to `core` leaves an existing installation in place.

## Config Ownership Patterns

Three patterns are used for configuration files. Choose based on whether the tool
supports a local override mechanism and how personal the config tends to be.
`scripts/manifest.toml` is the source of truth for which file uses which
pattern: one table per tool (preset, os) listing its entries by kind (source,
dest; a synced entry's local-layer path is derived from dest). The installer,
`dotfiles links`, `health-check`, `uninstall` and the local layer all read it
through `scripts/_lib/manifest.sh` (which needs `yq`), so a new managed file is
one new entry.
Changing preset on install removes the previous preset's links before creating
the new ones, so the saved preset always matches what is on disk.

### 1. Symlinked

Config lives in the repo. The installed path is a symlink. Changes committed to
the repo propagate on next `dotfiles update`.

**Used for:** zprofile, the whole `tmux/` dir (-> `~/.tmux`), the whole `nvim/`
dir (-> `~/.config/nvim`), the whole `rex/` dir (-> `~/.config/rex`), the
`dotfiles` CLI (`scripts/dotfiles` -> `~/.local/bin/dotfiles`) and `secret`
(`scripts/secret` -> `~/.local/bin/secret`), the formatter
configs (`formatters/prettierrc.json` -> `~/.prettierrc`,
`formatters/editorconfig` -> `~/.editorconfig`, `formatters/clang-format` ->
`~/.clang-format`), the `dev` launcher wrapper
(`launchers/bin/dev` -> `~/.local/launchers/dev`; the launcher files in
`launchers/` are data and are not linked), `gh-dash/dash-repo-sync`,
`lazydocker/format-logs.awk`, the statusline theme resolver
(`scripts/_lib/statusline-theme.sh` ->
`~/.config/dotfiles/statusline-theme.sh`), the ImageMagick font map
(`imagemagick/type.xml` -> `~/.config/ImageMagick/type.xml`, macOS only; see the
note below), zed's
`keymap.json` and `tasks.json`.

Because `tmux/`, `nvim/` and `rex/` are linked as whole directories, files
written under the installed paths land inside the repo working tree and are
gitignored there:
`~/.config/nvim/local.lua` is `nvim/local.lua` (likewise `rex/local.lua`), and TPM plugins install into
`tmux/plugins/`.

Zed has no include/override mechanism for its config files (no
`include`/`import` directive in `settings.json` or `keymap.json`, and no
per-machine local file it auto-loads), so it can't use
the layered pattern below. `keymap.json`/`tasks.json` carry no personal or
machine-specific values, so they're plain symlinks. Zed's own writers are safe
to symlink under: the GUI keymap editor writes through the symlink with a
plain `fs::write` (no rename), and the settings editor canonicalises the path
before its atomic tempfile-rename, so it lands on the resolved repo file
rather than replacing the symlink. `settings.json` itself mixes shareable
prefs with per-machine ones (font size, theme) with no way to split them, so
it stays copy-on-install instead (see below).

yazi is symlinked **per file** (`yazi/yazi.toml`, `yazi/keymap.toml` ->
`~/.config/yazi/`), not as a whole directory, so theme-switch can write a
generated `~/.config/yazi/theme.toml` alongside without it landing back in the
repo. The installer replaces an older whole-dir symlink with a real directory. The generated
theme file is described in `.claude/rules/themes.md`.

The ImageMagick font map (`imagemagick/type.xml`) only installs on macOS:
homebrew's imagemagick ships empty `type-*.xml` stubs whose glyph paths resolve
to nothing, so SVGs with text (image.nvim drawing a shields.io badge) fail
`identify` with "unable to read font". The map points real macOS system fonts at
the type cache. Linux imagemagick has a working fontconfig cache, so it is skipped
there. **Never put a backtick anywhere in this file**, even inside a comment:
imagemagick's config parser treats `` ` `` as command interpolation and silently
drops the entire type cache, which leaves imagemagick with zero fonts.

Rex restores sessions after a server restart and resumes the programs that
report themselves over OSC 7577. `rex/lua/resume.lua` holds the trust rules
beyond rex's built-in ones: pi (reported from `~/.ai`) and nvim, which
`nvim/lua/features/rex-resume.lua` keeps a session file for under
`~/.local/state/nvim/rex-sessions/`.

`rex/` is split by what depends on what:

- `rex/switcher/`: the sessions, blocks, agents, nvim and processes switcher, set up
  by `require("switcher").setup`. It loads nothing outside its own folder, so it can
  be extracted; `rex/tests/test-rex-logic.sh` checks that. The others may load from it.
- `rex/history/`: the back/forward keys, and the watcher that records visits.
  `rex/switcher/recent.lua` sorts by its log when there is one.
- `rex/popups/`: the kill prompts, URL, path and theme lists, and the launcher, in a
  block plugin of their own (`popups/plugin.lua` has its name).
- `rex/lua/`: personal config, including the keys for rex's own actions (`keymaps.lua`)
  and the dotfiles theme's colours. `block-plugins.lua` sets up the parts that need
  server 1.1.0 (block plugins and `rex.fs`); `init.lua` skips it on an older server, so
  nothing else there may use those APIs while loading.

In a Rex action, `rex.call` goes to the host of the session the key was pressed
in, not the machine running the config. Use `hosts.call` and
`hosts.show_session` (`rex/switcher/hosts/init.lua`) for anything that can run over
a session on another host, and test it from both sides.

A plugin runs in its own Lua environment: `rex.block_type` and `rex.tui` exist only
there, API calls fail inside `pcall`, and `rex.session`/`rex.block` only reach the
plugin block's own session (use `rex.call` with `session.attach` and `block.method`).
It can't see `setup`'s arguments, so they're passed as block options. A command a
block runs ends when it closes, so the theme switch goes through an action in
`rex/popups/init.lua`.

A plugin block handles one callback at a time, can't reach other hosts and can't
leave a process running, so the switcher's key action, on the machine running
the app, starts `rex/switcher/hosts/hub.lua` once per other host: it reads that host
and calls the block's `sync` method with the result. `rex/popups/copies.lua` does the
same for copying. Over a session on another host the block runs on that host's server,
so every host needs this config, and a change to block options, `sync` or an action's
name has to reach them together. The hub runs `rows/`, `screens.lua`, `server.lua` and
the modules they load too, so those return plain data and never use `rex.tui`.

The process view's records are files on each host, written by
`scripts/hooks/cmd-alert-hook.zsh`, which the hub can't read, so
`rex/switcher/processes/actions.lua` defines actions every host runs for it through
`client.action`. `processes/records.lua` deletes records whose pane is gone: test it
on a throwaway server only with its own `XDG_CACHE_HOME`, or it empties the real ones.

The agents view's unread dots come from the Rex Mac app's own preferences
(`rex/switcher/seen.lua`), an undocumented format: when it can't be read, no dots show.
Only the machine with the app has them, so a switcher on another host sets `wants_seen`
and the hub reading "this mac" sends them through `sync`.

The sessions view has a row for a connected host with no sessions, so `n` and `N` work
there: a row with `is_empty` has no session, and a key that needs one skips it.

A number in the sessions view pins the selected session, and `` ` `` with it goes there.
Pins are kept on the machine running the app (`~/.local/state/rex/switcher-pins.json`), so
a key goes to the same session from any host. A switcher gets them as a block option and
saves them with an action sent there (`rex/switcher/pins/actions.lua`). A pin finds its
session by id, then by name, and holds the host's Rex label.

`N` in the sessions view lists project dirs through actions in the same way
(`rex/switcher/projects/actions.lua`). `project_dirs` comes from the `local.lua` of the
machine running the app, for every host; `PROJECT_DIRS` and the recent picks are each
host's own. Rex's launcher lists its folders through the same action. A project's session
has its folder's own name in Rex, from `dirs.session_name` and `launch.sh`'s
`folder_session_name`: keep the two the same, or one folder ends up with two sessions. In
tmux it has dashes for what tmux doesn't allow.

`rex/lua/fingers.lua` sets up rex-fingers, a third-party plugin that
`scripts/install/install-rex-fingers.sh` puts in the gitignored `rex/plugins/`, on macOS
only; the config skips it where it isn't installed. To update it, change the version and
both checksums in that script. Keep `overlay = "float"` and `window_key = false`: the
other modes send every letter typed in Rex through a Lua function.

`rex/tests/two-servers.sh` drives the pickers with key presses on two throwaway
servers. Run it by hand after changing them; the test suite can't, since it needs the
Rex app's server.

### 2. Layered (repo-owned base + local override)

The base config is owned by the repo and the tool also loads a user-owned local
file on top. The local file is created from a `*.template` on first install and
never overwritten by `dotfiles update`.

The base takes one of two forms:

- **Symlinked base** (nvim, rex, lazygit): the installed base is a
  symlink into the repo (`nvim/`, `rex/`, `lazygit/config.yml`),
  so a repo edit is live immediately.
- **Generated base** (tmux, ghostty, gh-dash): `scripts/theme-switch` renders the
  base from a repo `*.template` into the XDG location
  (`~/.config/tmux/tmux.conf`, `~/.config/ghostty/config`,
  `~/.config/gh-dash/config.yml`). Edit the template, never the generated file;
  a template edit reaches the installed config on the next theme generation
  (`dotfiles theme switch`, or the installer run).

**Used for:** tmux, ghostty, nvim, rex, lazygit, gh-dash.

| Tool        | Local override                | Mechanism                                         |
| ----------- | ----------------------------- | ------------------------------------------------- |
| tmux        | `~/.config/tmux/local.conf`   | `source-file -q` at end of config                 |
| ghostty     | `~/.config/ghostty/local`     | `config-file =` at end of config                  |
| nvim        | `~/.config/nvim/local.lua`    | `dofile(local_config)` in init.lua                |
| rex         | `~/.config/rex/local.lua`     | `dofile` at end of init.lua; returns `font_size`, `project_dirs`, `switcher_views` |
| lazygit     | `~/.config/lazygit/local.yml` | `LG_CONFIG_FILE="base,local"` env var             |
| gh-dash     | `~/.config/gh-dash/local.yml` | `yq` deep-merge after `dotfiles theme` generation |

### 3. Copy-on-install

Config is copied on first install, then becomes fully user-owned. Repo changes do
**not** propagate. If you improve a copy-on-install config, document the change in
`CHANGELOG.md` so users know to apply it manually.

**Used for:** btop, lazydocker's `config.yml`, karabiner, zshrc, zed's
`settings.json`, and the secrets file (`~/.config/dotfiles/secrets`, mode 600,
created empty by `install.sh` unless an older `~/.config/zsh/secrets.zsh` exists;
see `docs/SECRETS.md`).

### Outside the three patterns

- **`.luarc.json`** (lua_ls workspace config) is copied from
  `.luarc.json.template` to the repo root on every install run, overwriting the
  previous copy. Edit the template. See `.claude/rules/neovim.md`.
- **keyd** (Linux, `full` preset): `scripts/install/setup-keyd.sh` copies
  `keyd/default.conf` to `/etc/keyd/default.conf` with `sudo cp` on every run,
  overwriting it. A repo edit propagates on the next install run; a manual edit
  to the installed file does not survive one.

### Local layer sync (optional)

The user-owned local layer (patterns 2 and 3 above, plus `~/.zshrc` and
personal launchers) can be synced across a user's own machines via a private
git repo (`dotfiles local` / `export` / `import`).
The public repo never references it; the link is a machine-local pointer at
`~/.config/dotfiles/local-repo` (env override: `DOTFILES_LOCAL_DIR`). Logic
lives in `scripts/_lib/local-layer.sh`. The synced files are the manifest rows
with a local key; a `sync` row carries a purely-personal file the installer
never touches (e.g. `~/.ai/instructions/local.md`).
Secrets (`~/.config/dotfiles/secrets`, `~/.config/zsh/secrets.zsh`), `.state/`, the saved preset file, and
the `current-theme` pointer are hard-excluded and must stay that way: theme is a
per-machine choice, so it is never synced through the local layer. The `.gitignore` seeded into the
local repo also lists `statusline-theme.sh`. Launcher pruning on `import` is gated behind
`--prune` (not `--force`), so a launcher created on one machine survives an
overwrite import on another.

**For agents:** a private local-layer repo may exist on this machine (default
`~/.dotfiles-local`, or wherever `~/.config/dotfiles/local-repo` /
`DOTFILES_LOCAL_DIR` points). It holds the user's own copies of the local-override
and copy-on-install files and is **not** part of this public repo, so it won't show
up in `git status` here. Don't assume it exists or edit it as part of a change to
this repo; if you need to inspect or open it, `dotfiles local status` reports whether
one is configured and `dotfiles local edit` opens it in `$EDITOR`.

## Session Launchers

A launcher is a TOML file: repo ones in `launchers/*.toml`, user ones in
`~/.config/dotfiles/launchers/*.toml` (a user file shadows a repo one of the same
name). The schema is documented in `launchers/launcher.toml.template`. The
code serves both tmux and Rex, so it lives beside the data rather than under
`tmux/`: scripts in `launchers/bin/`, libraries in `launchers/lib/`, tests in
`launchers/tests/` (they use the tmux test helpers). They share `scripts/_lib/picker.sh`
with the tmux and Rex pickers; only `launchers/lib/tmux.sh` loads from `tmux/`,
and `backend.sh` loads only the active backend.

- `launchers/lib/data.sh` loads, validates, resolves (root,
  worktree instance, focus) and writes launcher files. A file has at most one
  `focus = true`, on a window (opens at its first pane) or on a pane; every
  other window opens on its first pane. Writes update an existing file value
  by value, so hand-written comments survive.
- `tmux.sh` and `rex.sh` build a resolved launcher; `backend.sh` picks one (`LAUNCHER_BACKEND`, else tmux inside tmux,
  else Rex inside Rex).
- `launchers/bin/launch.sh NAME [DIR]` is the runner; the picker and the `dev`
  wrapper go through it. Rex's launcher (`rex/popups/launchers/`) draws its own
  screens and gets its data and launches through `launchers/bin/query.sh`; it edits
  a launcher as TOML in `$EDITOR`, with no wizard.
- `scripts/migrations/0.2.158-launchers-to-toml.sh` converts old bash user
  launchers by running each against a recording tmux stand-in, and moves the
  bash to `~/.local/share/dotfiles/launcher-backups/bash/`. The run's `PATH`
  holds only that stand-in and a few read-only tools, so a launcher that runs
  anything else is left as bash. Each launcher is recorded twice, as its base
  session and as an instance: a command that names the session in capitals
  becomes `{SESSION}`, and any other difference leaves the launcher as bash.

## Change Guidelines

- **Don't change aliases or keybindings without asking.** They reflect personal preference, not bugs. An alias that looks "wrong" (e.g. `gds="git diff --stat"` instead of `--staged`) is intentional.
- **ZLE widgets and tmux keybindings are interactive code.** Don't extract or refactor them mechanically -- they have specific requirements around terminal I/O, fzf integration, and prompt redrawing that can't be verified by reading alone.
