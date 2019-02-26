#!/usr/bin/env bash

# simple extension to list external extensions and their signing status

# borrowed from pass core and modified to our purpose
GPG_OPTS=( $PASSWORD_STORE_GPG_OPTS "--quiet" "--yes" "--compress-algo=none" "--no-encrypt-to" )
GPG="gpg"
export GPG_TTY="${GPG_TTY:-$(tty 2>/dev/null)}"
which gpg2 &>/dev/null && GPG="gpg2"
[[ -n $GPG_AGENT_INFO || $GPG == "gpg2" ]] && GPG_OPTS+=( "--batch" "--use-agent" )

verify_file() {
  [[ -n $PASSWORD_STORE_SIGNING_KEY ]] || { echo -n '?' ; return 1 ; }
  [[ -f $1.sig ]] || { echo -n '-' ; return 1 ; }
  local fingerprints
  fingerprints="$($GPG $PASSWORD_STORE_GPG_OPTS --verify --status-fd=1 "$1.sig" "$1" 2>/dev/null | sed -n 's/^\[GNUPG:\] VALIDSIG \([A-F0-9]\{40\}\) .* \([A-F0-9]\{40\}\)$/\1\n\2/p')"
  local fingerprint found=0
  for fingerprint in $PASSWORD_STORE_SIGNING_KEY; do
    [[ $fingerprint =~ ^[A-F0-9]{40}$ ]] || continue
    [[ $fingerprints == *$fingerprint* ]] && { found=1; break; }
  done
  [[ $found -eq 1 ]] || { echo -n '-' ; return 1 ; }
  echo -n '+'
}

# list private extensions in-tree
extdir="${PREFIX}/.extensions"
for f in "${extdir}"/*.bash ; do
  verify_file "${f}"
  bfile="${f#${extdir}/}"
  bfile="${bfile%.bash}"
  echo "${bfile}"
done
