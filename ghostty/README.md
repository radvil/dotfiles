# ghostty

Ghostty terminal configuration. Alternate terminal — **kitty is
the primary** (see `../kitty/README.md`).

## Install

```sh
deno task install --source ../dotfiles ghostty
```

## What the installer does

| Kind | Detail |
|---|---|
| Packages | ghostty via dnf COPR `scottames/ghostty` (fedora, nobara) / pacman (cachyos) |
| Config | `src/ghostty/` → `~/.config/ghostty` (symlink, forced) |
| Cleanup | `rm -rf ~/.config/ghostty` |

## Layout

- `src/ghostty/config` — main config: Atom theme, 86% opacity +
  blur, JetBrainsMono Nerd Font 13pt, fish via `initial-command`.
  Note: `shell-integration = fish` is currently commented out;
  enabling it is the known follow-up (needs a ghostty binary to
  validate against).
- `src/ghostty/auto/theme.ghostty` — auto light/dark theme helper.

## Notes

- Path quirk: the config lives at `src/ghostty/config` (nested) so
  the symlink target `~/.config/ghostty` is a directory containing
  `config` — matching ghostty's own layout.
