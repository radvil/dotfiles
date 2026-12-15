# kitty

Kitty terminal configuration — **the primary terminal**.

## Install

```sh
deno task install --source ../dotfiles kitty
```

## What the installer does

| Kind | Detail |
|---|---|
| Packages | `kitty` via pacman (arch) / paru (cachyos) / dnf (fedora, nobara) |
| Config | `src/` → `~/.config/kitty` (symlink, forced) |
| Cleanup | `rm -rf ~/.config/kitty` |

## Layout

- `src/kitty.conf` — main config: `shell fish`, shell integration
  (no-cursor), 640×400 initial window, active theme include.
- `src/themes/dark/*.conf`, `src/themes/light/*.conf` — 39 vendored
  themes for offline theme switching: change the single active
  `include` line in `kitty.conf` (currently
  `themes/dark/hahaha-dark.conf`; a `solarized-patched` include is
  kept commented as the alternate example).

## Notes

- Themes are vendored deliberately (small, 188K total) so switching
  works offline by editing the include line — no `kitten themes`
  download step at install.
- Other terminals (ghostty/alacritty/wezterm) are kept as alternates;
  see the root `README.md` component table.
