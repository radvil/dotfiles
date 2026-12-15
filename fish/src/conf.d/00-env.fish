#!/usr/bin/env fish

# Load core/src/env/global.env WITHOUT eval: only allow-listed
# variable references ($HOME, $PROJECTS, $DOTFILES, ${...} forms)
# are expanded; everything else is taken literally. Keys must be
# valid shell identifiers. PATH_EXTRA is special-cased into
# fish_add_path. DOTFILES is derived in 00-dotfiles.fish and wins
# over the (machine-specific) copy in global.env.
set -l _env_file "$DOTFILES/core/src/env/global.env"

function _dotfiles_expand_vars --argument-names value
    for _known in HOME PROJECTS DOTFILES
        if set --query $_known
            set value (string replace --all "\$$_known" "$$_known" -- $value)
            set value (string replace --all "\${$_known}" "$$_known" -- $value)
        end
    end
    echo $value
end

if test -f $_env_file
    for _line in (cat $_env_file)
        # Skip comments and empty lines
        if string match --quiet --regex '^\s*(#|$)' -- $_line
            continue
        end

        set _kv (string split -m 1 "=" -- $_line)
        if test (count $_kv) -lt 2
            continue
        end
        set _key $_kv[1]
        set _value $_kv[2]

        if not string match --quiet --regex '^[A-Za-z_][A-Za-z0-9_]*$' -- $_key
            continue
        end

        if test "$_key" = DOTFILES
            continue
        else if test "$_key" = PATH_EXTRA
            set _extra_paths (string split " " -- $_value)
        else
            set -gx $_key (_dotfiles_expand_vars $_value)
        end
    end
end

functions --erase _dotfiles_expand_vars

# PATH_EXTRA -> fish_add_path: preserves listed priority order,
# skips missing dirs, never duplicates entries.
if set -q _extra_paths
    set -l _valid_paths
    for _dir in $_extra_paths
        # Expand known vars (same allow-list; $HOME is the common case)
        set -l _expanded_dir (string replace --all '$HOME' $HOME -- $_dir)
        set -l _expanded_dir (string replace --all '${HOME}' $HOME -- $_expanded_dir)
        if test -d $_expanded_dir
            set -a _valid_paths $_expanded_dir
        end
    end
    if set -q _valid_paths[1]
        fish_add_path $_valid_paths
    end
end
