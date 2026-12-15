#!/usr/bin/env fish

# Derive DOTFILES from this file's real location inside the repo.
# conf.d loads before 00-env.fish (lexical order), so $DOTFILES is
# available to every later conf.d script. The symlink from
# ~/.config/fish resolves through realpath to the repo checkout.
set -l _dotfiles_file (realpath (status --current-filename))
set -gx DOTFILES (dirname (dirname (dirname (dirname $_dotfiles_file))))
