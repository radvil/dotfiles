# fonts

nerd fonts. no src/, no configs — just a download script

## install

```sh
deno task install --source ../dotfiles fonts
```

every distro script delegates to `builds/install-fonts.sh`, which pulls the fonts below from the nerd-fonts github releases into `~/.local/share/fonts` and skips ones already there

- JetBrainsMono — the one true font, terminals + editor
- Hack

## notes

- tracks *latest* upstream on purpose. delete a font dir in `~/.local/share/fonts` if you ever want one re-fetched
- manifest has no inline builds on purpose too — it used to double-install next to the script. never again lol
- TODO from the script: adwaita font as system default someday
