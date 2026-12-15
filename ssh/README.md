# ssh

ssshhhhhhhhh

this component manages **only** the non-secret parts:

- `src/config` → `~/.ssh/config`
- `src/*.pub` — public keys. they're public, commit away

## private keys are NOT in this repo

period. they live in `~/.ssh/` (600), backed up in my password manager / offline, restored by hand when i need them. nothing in here decrypts anything anymore — the old build script did gpg gymnastics with a 3-second agent TTL and i never want to think about that again

old encrypted copies sat in `~/Documents/Private/ssh-keys-backup/` until everything was moved into a password manager. delete that folder once they're safe elsewhere

## restoring a key (radvil2 as the example)

```sh
gpg -d -o ~/.ssh/radvil2 ~/Documents/Private/ssh-keys-backup/radvil2.gpg
chmod 600 ~/.ssh/radvil2
ssh-keygen -y -f ~/.ssh/radvil2 > ssh/src/radvil2.pub   # commit the .pub
ssh -T git@radvil2                                      # should say hi
```

## adding a new key

```sh
ssh-keygen -t ed25519 -f ~/.ssh/<name> -C "<name>"
ssh-keygen -y -f ~/.ssh/<name> > ssh/src/<name>.pub    # commit this
# back up ~/.ssh/<name> in the password manager NOW.
# then add the .pub to the github account it belongs to
```

## install

```sh
deno task install --source ../dotfiles ssh
```

just openssh package + the config symlink. cleanup removes `~/.ssh/config` only — it used to be `rm -rf ~/.ssh` which, uh, no
