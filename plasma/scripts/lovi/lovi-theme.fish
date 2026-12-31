#!/usr/bin/env fish
# Fish wrapper & completions for lovi-theme.sh

function __lovi_theme_names
    for f in \
        ~/.config/kitty/themes/lovi-*.conf \
        ~/.config/alacritty/themes/lovi-*.toml \
        ~/.config/wezterm/colors/lovi-*.lua \
        ~/.config/tmux/themes/lovi-*.conf \
        ~/.config/starship/themes/lovi-*.toml \
        ~/.local/share/color-schemes/lovi-*.colors
        if test -f "$f"
            set -l base (basename "$f")
            string replace -r '^lovi-(.*)\.[^.]+$' '$1' -- "$base"
        end
    end | sort -u
end

# Register completions for `lovi-theme`
complete -c lovi-theme -f
complete -c lovi-theme -n "__fish_use_subcommand" -a "list" -d "List available themes"
complete -c lovi-theme -n "__fish_use_subcommand" -a "apply" -d "Apply a theme across apps"
complete -c lovi-theme -n "__fish_use_subcommand" -a "show" -d "Show config paths for a theme"
complete -c lovi-theme -n "__fish_use_subcommand" -a "status" -d "Show active theme per app"
complete -c lovi-theme -n "__fish_use_subcommand" -a "reset" -d "Restore original default configs"
complete -c lovi-theme -n "__fish_use_subcommand" -a "transparent" -d "Toggle transparency (90% / 100%)"
complete -c lovi-theme -n "__fish_use_subcommand" -a "install-to-path" -d "Install lovi-theme to ~/.local/bin"
complete -c lovi-theme -n "__fish_use_subcommand" -a "uninstall-from-path" -d "Remove lovi-theme from ~/.local/bin"
complete -c lovi-theme -n "__fish_use_subcommand" -a "(__lovi_theme_names)" -d "Apply theme"

complete -c lovi-theme -n "__fish_seen_subcommand_from apply show" -a "(__lovi_theme_names)" -d "Theme name"
complete -c lovi-theme -n "__fish_seen_subcommand_from list" -l json -d "Output machine-readable JSON"
complete -c lovi-theme -n "__fish_seen_subcommand_from transparent" -a "on off toggle status" -d "Transparency mode"
complete -c lovi-theme -l dry-run -d "Preview changes without modifying files"
complete -c lovi-theme -l only -d "Only target specific apps (comma-separated)"
complete -c lovi-theme -l skip -d "Skip specific apps (comma-separated)"
complete -c lovi-theme -n "__fish_seen_subcommand_from reset" -s y -l yes -d "Skip confirmation prompt"
complete -c lovi-theme -s h -l help -d "Show help"

# When invoked directly as a script with arguments, delegate to lovi-theme.sh
if test (count $argv) -gt 0
    set -l script_dir (dirname (realpath (status -f)))
    exec bash "$script_dir/lovi-theme.sh" $argv
end
