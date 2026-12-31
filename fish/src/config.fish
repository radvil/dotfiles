#!/usr/bin/env fish

# Suppress the default greeting.
function fish_greeting
end

function fish_user_key_bindings
    # Alt-M: open the zmux session picker (zoxide + fzf, see fzf/src/bin/zmux)
    bind \em 'zmux; commandline -f repaint'
end

# Syntax highlighting / pager theme.
# Migrated from the generated conf.d/fish_frozen_theme.fish (fish >= 4.3
# writes theme settings here or in variables; keep them explicit instead).
set --global fish_color_autosuggestion brblack
set --global fish_color_cancel -r
set --global fish_color_command blue
set --global fish_color_comment red
set --global fish_color_cwd green
set --global fish_color_cwd_root red
set --global fish_color_end green
set --global fish_color_error brred
set --global fish_color_escape brcyan
set --global fish_color_history_current --bold
set --global fish_color_host normal
set --global fish_color_host_remote yellow
set --global fish_color_normal normal
set --global fish_color_operator brcyan
set --global fish_color_param cyan
set --global fish_color_quote yellow
set --global fish_color_redirection cyan --bold
set --global fish_color_search_match white --background=brblack
set --global fish_color_selection white --bold --background=brblack
set --global fish_color_status red
set --global fish_color_user brgreen
set --global fish_color_valid_path --underline
set --global fish_pager_color_completion normal
set --global fish_pager_color_description yellow -i
set --global fish_pager_color_prefix normal --bold --underline
set --global fish_pager_color_progress brwhite --background=cyan
set --global fish_pager_color_selected_background -r

# PATH is managed in conf.d/00-path.fish + PATH_EXTRA in
# core/src/env/global.env (see conf.d/00-env.fish). Do not append
# installer blocks here — they get versioned and duplicated.

source $HOME/.google-cloud-cli/google-cloud-sdk/path.fish.inc

# Added by aisw
aisw shell-hook fish | source
