#!/usr/bin/env fish

if status is-interactive
    if type -q zoxide
        zoxide init fish | source
    end
end

# Alt-M binding lives in config.fish (fish_user_key_bindings).
