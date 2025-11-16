#!/usr/bin/env bash

set -ex

# I loathe keeping track of the gnupg args, so here.
[[ -n "${1}" ]] || { echo "extension name required" ; exit 1 ; }
[[ -n "${PASSWORD_STORE_SIGNING_KEY}" ]] || { echo "PASSWORD_STORE_SIGNING_KEY not set" ; exit 1 ; }

[[ -f "${PREFIX}/.extensions/${1}.bash" ]] || { echo "cannot find extension $1" ; exit 1 ; }
[[ -e "${PREFIX}/.extensions/${1}.bash.sig" ]] && rm "${PREFIX}/.extensions/${1}.bash.sig" || :
echo -n "DO YOU WISH TO SIGN EXTENSION ${1} [y/N]: " 1>&2
read -r continue
case "${continue}" in
  y|Y|YES|yes) : ;;
  *)           { echo "canceled" 1>&2 ; exit 1 ; } ;;
esac

GPG_OPTS=( $PASSWORD_STORE_GPG_OPTS "--quiet" "--yes" "--compress-algo=none" "--no-encrypt-to" )
GPG="gpg"
export GPG_TTY="${GPG_TTY:-$(tty 2>/dev/null)}"
which gpg2 &>/dev/null && GPG="gpg2"
[[ -n $GPG_AGENT_INFO || $GPG == "gpg2" ]] && GPG_OPTS+=( "--batch" "--use-agent" )

# initially set up to use user ref in existing keyring...
gpg_words=(-u "0x${PASSWORD_STORE_SIGNING_KEY}")

# is the gpg secret key available?
"$GPG" --list-secret-keys --with-colons | grep -qF "fpr:::::::::${PASSWORD_STORE_SIGNING_KEY}:" || {
  # is the key in the password store?
  IFS= read -r item rest < <(find "${PASSWORD_STORE_DIR}" -name "${PASSWORD_STORE_SIGNING_KEY}.gpg")
  [[ "${item}" ]] && {
    item="${item#"${PASSWORD_STORE_DIR}/"}"
    item="${item%.gpg}"
    # we can reconsider this if we patch the pass gpg extension to strip a leading 0x
    gpg_words=(-u "${PASSWORD_STORE_SIGNING_KEY}")
  }
}

gpg_words+=("${GPG_OPTS[@]}"
           --output     "${PREFIX}/.extensions/${1}.bash.sig"
           --detach-sig "${PREFIX}/.extensions/${1}.bash")

if [[ "${item}" ]] ; then
  pass gpg passthrough "${gpg_words[@]}"
else
  $GPG "${gpg_words[@]}"
fi

# scream louder if things didn't work
[[ -e "${PREFIX}/.extensions/${1}.bash.sig" ]] || exit 1
[[ "${PREFIX}/.extensions/${1}.bash" -nt "${PREFIX}/.extensions/${1}.bash.sig" ]] && exit 1
