#!/usr/bin/env fish

# Abbreviations replace parsed aliases in fish (see
# core/src/aliases/README.md for the policy). Command-position
# abbrs expand visibly at the prompt and never fire mid-command.
if status is-interactive
    abbr --add --position command x exit
    abbr --add --position command n 'nnn -P v'
    abbr --add --position command N 'sudo nnn -P v'
    abbr --add --position command cl clear
    abbr --add --position command rm trash
    abbr --add --position command ls eza
    abbr --add --position command ll 'eza -alF'
    abbr --add --position command la 'eza -la'
    abbr --add --position command mx tmux
    abbr --add --position command cat 'bat -p'
    abbr --add --position command grep rg
    abbr --add --position command neofetch fastfetch
end

# Fish-specific functions (things with logic/args; bash gets the
# alias equivalents from core/src/aliases/bash.aliases).
if test -f "$DOTFILES/core/src/aliases/fish.aliases"
    source "$DOTFILES/core/src/aliases/fish.aliases"
end
