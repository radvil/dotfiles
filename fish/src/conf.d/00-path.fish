#!/usr/bin/env fish

# Normalize PATH once at startup: drop duplicates inherited from the
# parent environment (login shells, other shells' rc files, nested
# simulations, ...), preserving first-occurrence order.
set -l _path_seen
for _p in $PATH
    if not contains -- $_p $_path_seen
        set -a _path_seen $_p
    end
end
set -gx PATH $_path_seen
