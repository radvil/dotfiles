# starship

[Starship](https://starship.rs) prompt for fish (primary) and bash
(fallback). Priority **3** — installs after `fish`, because it
owns the fish integration file inside the fish config dir.

## Install

```sh
deno task install --source ../dotfiles starship   # install fish first
```

## What the installer does

| Kind | Detail |
|---|---|
| Packages | `starship` via pacman (arch, cachyos) / dnf (fedora, nobara) |
| Configs | `src/` → `~/.config/starship`, and `src/starship.fish` → `~/.config/fish/conf.d/01-starship.fish` (symlinks, forced) |
| Cleanup | `rm -rf ~/.config/starship`, remove the fish conf.d link |

## Layout

- `src/starship.toml` — prompt format: powerline-style segments
  (username → directory → git → languages → docker → time),
  `add_newline = false`, directory substitutions for common folders.
- `src/starship.fish` — sets `STARSHIP_CONFIG` to the repo file and
  runs `starship init fish` in interactive sessions (plus the
  distrobox `fastfetch` greeting, mirroring bash behavior).

## Notes

- **Single ownership:** the fish-side integration file belongs to
  this component, not `fish/` — `fish/src/conf.d/01-starship.fish`
  is an install-time symlink (gitignored). If starship is not
  installed, fish simply has no custom prompt init from this repo.
- Bash equivalent: `../bash/src/bashrc.d/01-starship.sh` (skips
  starship inside distrobox — intentional divergence).
