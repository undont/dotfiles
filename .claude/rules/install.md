---
paths:
  - "install.sh"
  - "scripts/install/**"
  - "scripts/_lib/**"
  - "scripts/migrations/**"
  - "Brewfile"
---

# Installation System

## Install Presets

The installer uses presets to filter `Brewfile` packages and symlinks:

- **minimal**: zsh, tmux (marked with `# @preset: minimal`)
- **core**: + nvim, ghostty, AI tools, launchers (marked with `# @preset: core`)
- **full**: + Ollama (both platforms); Karabiner on macOS; keyd keyboard remapping on Linux (marked with `# @preset: full`)

Preset is saved to `~/.config/dotfiles/preset` and used by `dotfiles update`. Updates are incremental by default -- only installer steps relevant to changed files are re-run. Use `--force` to re-run all steps, which also works with nothing to pull. Updates pull the current branch's upstream and fail on a branch without one. See [docs/INSTALLATION-GUIDE.md](docs/INSTALLATION-GUIDE.md) for detailed walkthrough of each installation step.

## Versioning

The version is read at runtime from `CHANGELOG.md` -- there is **no hardcoded version string** anywhere in the codebase. When bumping the version, only update `CHANGELOG.md`. Do not search for or try to update a version constant in scripts.

## Migrations

Version-gated scripts in `scripts/migrations/` run automatically during `dotfiles update`. They handle one-off changes that can't be done by the normal installer (e.g. converting a symlink to a user-owned copy, moving files to new locations).

**Naming convention:** `<version>-<description>.sh` -- the version prefix determines when the migration runs. It executes for users upgrading through that version (range: `(old_version, new_version]`).

**How to create a migration:**

1. Create `scripts/migrations/<version>-<description>.sh` (use the CHANGELOG version being released)
2. Use `set -euo pipefail`, keep it idempotent (safe to run twice)
3. Use `echo` for status messages (indented with 4 spaces to align with the migration runner output)
4. Make it executable (`chmod +x`)

**Example:** `<version>-unlink-<file>.sh`, converting a file from a symlink pointing into the repo to a standalone user-owned copy.

**Tracking:** Applied migrations are recorded in `~/.config/dotfiles/.state/migrations` so they only run once.
