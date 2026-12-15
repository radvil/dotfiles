# wezterm

WezTerm terminal configuration. Alternate terminal — **kitty is
the primary** (see `../kitty/README.md`).

## Install

```sh
deno task install --source ../dotfiles wezterm
```

## What the installer does

| Kind | Detail |
|---|---|
| Packages | `wezterm` via pacman (arch, cachyos) / dnf (fedora, nobara) |
| Config | `src/` → `~/.config/wezterm` (symlink, forced) |
| Cleanup | `rm -rf ~/.config/wezterm` |

## Layout

- `src/wezterm.lua` — main config (via `config_builder()`):
  JetBrainsMono Nerd Font, custom keybindings, default bindings
  disabled in favor of the explicit set.
- `src/appearance.lua` — appearance options required by the main config.

## Notes

- This component previously had no manifest and was silently
  skipped by the installer; the manifest above makes it a normal
  installable component like the other terminals.
