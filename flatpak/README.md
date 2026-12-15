# flatpak

Flatpak application installs. No configs are symlinked — this
component only runs install scripts.

## Install

```sh
deno task install --source ../dotfiles flatpak
```

## What the installer does

| Kind | Detail |
|---|---|
| Build step | `builds/<distro>.sh` → `builds/install-apps.sh` (adds Flathub + Flathub Beta, installs the app list); nobara delegates to fedora, cachyos additionally installs `obs-vkcapture` via paru; fedora also installs the OBS vkcapture plugin rpm |
| Configs | none |
| Cleanup | none (in manifest) |

## Layout

- `builds/install-apps.sh` — the app list (userApps array) is the
  source of truth; edit it there.
- `src/apps.zip` — per-app config backup (EasyEffects settings)
  referenced by an info message in the install script for **manual**
  restore. Gitignored: local backup only, not installed by anything.

## Notes

- Discord Canary comes from Flathub Beta; everything else from
  Flathub. OBS Studio itself is commented out in the app list
  (plugins are listed; the app itself is installed natively).
