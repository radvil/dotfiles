# yazi

[Yazi](https://yazi-rs.github.io) terminal file manager install.
No `src/` configs — this component only installs the binary.

## Install

```sh
deno task install --source ../dotfiles yazi
```

## What the installer does

| Kind | Detail |
|---|---|
| Packages | nobara: `curl unzip` (dnf) then the build script · cachyos: `yazi` via paru (package only, no script) |
| Build step | `builds/nobara.sh`: downloads the musl release zip for the **host architecture** (`uname -m` → x86_64/aarch64), extracts to `~/.local/bin`, symlinks `yazi` (skips if already installed) |
| Configs | none |
| Cleanup | `rm -rf $HOME/.local/bin/yazi` |

## Notes

- Shell access is via the `n` / `N` abbreviations (`nnn` is aliased
  in core — yazi itself is invoked as `yazi` directly).
- Version is pinned in the download URL in `builds/nobara.sh`
  (v25.2.26 at time of writing); bump it there to upgrade.
- The binary is installed with `sudo` into `~/.local/bin` — files
  there may be root-owned; `rm` may need `sudo` for cleanup.
