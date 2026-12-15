# KDE PLASMA SETUP

## Configuration

| Source                   | Destination                  |
| ------------------------ | ---------------------------- |
| ./src/kwinrc             | ~/.config/kwinrc             |
| ./src/kdeglobals         | ~/.config/kdeglobals         |
| ./src/kglobalshortcutsrc | ~/.config/kglobalshortcutsrc |
| ./src/plasmarc           | ~/.config/plasmarc           |
| ./src/kcminputrc         | ~/.config/kcminputrc         |

## Plasma widgets

- Show desktop (Win 7)
- Ginti: Workspace indicator
- Modern Clock
- `supergfxctl` plasma applet

## Theming

### Icons

- WhiteSur
- Papirus icons theme
- `papirus-folders`

### Colors

- Nobara
- Sweet-Mars (custom)
- WhiteSur
- Orchis

### Plasma style (Aurorae)

- Nobara
- Materia
- WhiteSur
- Sweet-Mars
- Orchis

### Window decoration

- Sweet-Mars
- WhiteSur
- Orchis

### Cursors

- Vimix Cursors
- WhiteSur Cursors
- Sweet Cursors
- Volantes Cursors

### Splash screen

- Colorful Ring Plasma
- Simple Tux
- WhiteSur

## Login screen (SDDM)

- WhiteSur

## Wallpapers

- Nobususe
- Neon Nordic
- Nobara 41 (4 items)
- Nobara 39-5
- WhiteSur

## Screen locking

Should just pick one from the wallpapers options.

## TODO

- [ ] Fix plasma installer for assets and configs. Hint: check the restore path
- [ ] Provide core packages installation like eza, cargo, etc.
- [ ] Set global icons to use papirus-folders with "yaru" style

## Install (dotfiles-installer)

```sh
deno task install --source ../dotfiles plasma
```

- Configs above are symlinked to `~/.config/` only on **nobara and
  cachyos** (manifest tags); the restore scripts are
  distro-agnostic (pure KDE/SDDM file paths).
- The build step runs `scripts/plasma-tools.sh --restore-all`,
  restoring configs **and** assets (themes/widgets/colors) from
  the backup tarballs under `src/configs/` and `src/assets/`.
  Those tarballs are local backups (gitignored, not in git) —
  back up with `plasma-tools.sh --backup-all` before restoring
  on a new machine. See `scripts/plasma-tools.sh --help`.
- Cleanup removes the five symlinked config files above.
