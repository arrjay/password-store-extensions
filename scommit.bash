#!/usr/bin/env bash

# write a signed commit with the PASSWORD_STORE_SIGNING_KEY
GPG_OPTS=( $PASSWORD_STORE_GPG_OPTS "--quiet" "--yes" "--compress-algo=none" "--no-encrypt-to" )
GPG="gpg"
export GPG_TTY="${GPG_TTY:-$(tty 2>/dev/null)}"
which gpg2 &>/dev/null && GPG="gpg2"
[[ -n $GPG_AGENT_INFO || $GPG == "gpg2" ]] && GPG_OPTS+=( "--batch" "--use-agent" )

cd "${PREFIX}" || exit 1
git config gpg.program "${GPG}"
git commit -Scodesign@gpg.arrjay.net "${@:-}"
