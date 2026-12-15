# flatpak

why open 5 terminals when i am 5 app installs — anyway, flatpak apps

no configs here, just scripts. nobara delegates to fedora, cachyos goes through `install-apps.sh` too (+ paru obs-vkcapture)

## install

```sh
deno task install --source ../dotfiles flatpak
```

## how it works

`builds/install-apps.sh` is the whole thing: adds Flathub + Flathub Beta, then installs the `userApps` list. want an app added? edit that array, nowhere else

- discord canary comes from the beta remote, everything else flathub
- obs studio itself is commented out (i install it natively), the plugins are in the list

## that zip

`src/apps.zip` is just my easyeffects config backup for manual restore — the install script even says so. nothing installs from it, it's gitignored, it just lives here so i don't lose it
