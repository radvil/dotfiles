function we --description "Grep with rg + fzf and open the match in default editor at its line"
    set -l editor (set -q EDITOR; and echo $EDITOR; or echo nvim)
    set -l preview 'bat --style=numbers --color=always --highlight-line {2} --line-range {2}:+30 {1} 2>/dev/null || head -n 300 {1}'
    set -l enter_bind "enter:become($editor {1} +{2})"
    if test -z "$argv"
        # No pattern (or empty string): live mode - type to grep,
        # rg re-runs on every change. Empty query = no rg run at all,
        # so the picker starts empty instead of matching every line.
        true | fzf --disabled --query '' --delimiter ':' \
            --header 'type to grep (rg), Enter opens the match' \
            --bind 'change:reload:test -n {q}; and rg --line-number --with-filename -- {q} 2>/dev/null; or true' \
            --preview $preview \
            --bind $enter_bind
        return $status
    end
    rg --line-number --with-filename $argv \
        | fzf --delimiter ':' \
        --preview $preview \
        --bind $enter_bind
end
