# yazi

file manager TUI. no src/ configs in here — this component just installs the binary

```sh
deno task install --source ../dotfiles yazi
```

## how

- nobara: script downloads the musl zip for whatever `uname -m` says (x86_64/aarch64) into `~/.local/bin`, symlinks it as `yazi`, skips if already installed. version is pinned in the URL in `builds/nobara.sh`, bump it there
- cachyos: just `paru -S yazi`, no script

it *used* to hardcode the aarch64 zip. on an x86_64 machine. yeah.

## notes

- installed with sudo into `~/.local/bin` so those files are root-owned, cleanup `rm` might need sudo too
- my shell `n`/`N` abbreviations actually point at nnn, yazi i just call by name when i feel like it lol
