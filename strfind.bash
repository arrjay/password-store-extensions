#!/usr/bin/env bash

# pass find with find-style results
[[ $# -eq 0 ]] && die "Usage: $PROGRAM $COMMAND pass-names..."
terms="*$(printf '%s*|*' "$@")"
find -L "${PREFIX}/" -iname "${terms%|*}" | sed -e "s@${PREFIX}/@@g" -E -e 's/\.gpg(\x1B\[[0-9]+m)?( ->|$)/\1\2/g'
