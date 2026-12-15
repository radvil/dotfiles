#!/usr/bin/env fish

# nvm.fish overrides — must load BEFORE the plugin's conf.d/nvm.fish
# (lexical order: "10-nvm.fish" < "nvm.fish"), which only sets
# defaults for variables that are unset.
#
# Unified layout shared with upstream nvm (bash):
#   ~/.local/share/nvm/versions/node/<version>/bin/node
# nvm.fish expects $nvm_data/<version>, upstream expects
# $NVM_DIR/versions/node/<version> — pointing nvm_data at
# versions/node satisfies both with one tree.
set --global nvm_data $HOME/.local/share/nvm/versions/node
set --global nvm_default_version v26.13.1

# Auto-switch Node on directory change when a .nvmrc / .node-version
# exists searching upward from $PWD. nvm.fish resolves the nearest
# one itself; this only checks existence (no private _nvm_* helpers,
# which newer nvm.fish versions nest inside the nvm function).
# Silent when the named version is not installed.
function _nvm_auto_use --on-variable PWD
    if status is-interactive && functions --query nvm
        set -l _dir $PWD
        while test -n "$_dir" && test "$_dir" != /
            if test -f "$_dir/.nvmrc"; or test -f "$_dir/.node-version"
                nvm use --silent >/dev/null 2>&1
                break
            end
            set _dir (dirname "$_dir")
        end
    end
end
