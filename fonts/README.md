# fonts

Nerd Font installs. No `src/` and no symlinked configs — this
component only runs download/install scripts.

## Install

```sh
deno task install --source ../dotfiles fonts
```

## What the installer does

| Kind | Detail |
|---|---|
| Build step | `builds/<distro>.sh` (all delegate) → `builds/install-fonts.sh`: downloads Nerd Font release archives from GitHub and extracts to `~/.local/share/fonts` (skips fonts already present) |
| Configs | none |
| Cleanup | none |

## Fonts installed

- JetBrainsMono (the terminal/editor font used everywhere)
- Hack

## Notes

- Downloads track the **latest** upstream Nerd Fonts release
  (unpinned by design — re-running picks up new versions; delete a
  font dir under `~/.local/share/fonts/` to force reinstall).
- The manifest intentionally has no inline `builds`: the scripts
  are the single build channel (an inline dnf install here used
  to double-install alongside the script).
- TODO in script: also install Adwaita font and set as system default.
