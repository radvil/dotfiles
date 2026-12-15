# SSH

This component manages **only** the non-secret parts:

- `src/config` → symlinked to `~/.ssh/config` (via `manifest.jsonc`)
- `src/*.pub` — public keys (safe to commit, they're public)

## Private keys are NOT in this repo

Private keys live in `~/.ssh/` with mode `600`, restored manually from
your password manager / offline backup. Nothing here decrypts anything.

Legacy encrypted backups (pre-2026-12-15, kept only until they're moved
into a password manager) live outside the repo at:

```
~/Documents/Private/ssh-keys-backup/*.gpg
```

> ⚠️ Those `.gpg` files are still in this repo's *git history* until the
> planned fresh-history re-init. Treat their passphrase as load-bearing
> until then, and rotate the keys if it was ever weak.

## Restoring `radvil2` (not currently in `~/.ssh/`)

```sh
gpg -d -o ~/.ssh/radvil2 ~/Documents/Private/ssh-keys-backup/radvil2.gpg
chmod 600 ~/.ssh/radvil2
ssh-keygen -y -f ~/.ssh/radvil2 > ssh/src/radvil2.pub   # commit the .pub
```

## Adding a new key

```sh
ssh-keygen -t ed25519 -f ~/.ssh/<name> -C "<name>"
ssh-keygen -y -f ~/.ssh/<name> > ssh/src/<name>.pub    # commit this
# back up ~/.ssh/<name> in your password manager NOW, then add the
# public key to the relevant GitHub account(s)
```
