function fe --description "Find files with rg + fzf + bat (for preview) and open in default editor"
    set -l editor (set -q EDITOR; and echo $EDITOR; or echo nvim)
    rg --files $argv \
        | fzf --preview 'bat --style=numbers --color=always --line-range :300 {} 2>/dev/null || head -n 300 {}' \
        --bind "enter:become($editor {})"
end
