#!/usr/bin/env bash

# pass clip for blobs with longer taildata

path="${1}"
passfile="${PREFIX}/${path}.gpg"
check_sneaky_paths "${path}"

local opts selected_line clip=1
opts="$($GETOPT -o l:: -l line:: -n "$PROGRAM" -- "$@")"
local err=$? selected_line=1
eval set -- "$opts"
while true; do case $1 in
  -l|--line) selected_line="${2:-1}"; shift 2 ;;
  --) shift; break ;;
esac done

[[ $err -ne 0 ]] && die "Usage: $PROGRAM $COMMAND [--line[=line-number],-l[line-number]] [pass-name]"

local pass
local path="$1"
local passfile="$PREFIX/$path.gpg"
check_sneaky_paths "$path"
if [[ -f $passfile ]]; then
  [[ $selected_line =~ ^[0-9]+$ ]] || die "Clip location '$selected_line' is not a number."
  # turn *off* pipe failure checking
  set +o pipefail
  pass="$($GPG -d "${GPG_OPTS[@]}" "$passfile" | tail -n +${selected_line} | head -n 1)" || exit $?
  set -o pipefail
  [[ -n $pass ]] || die "There is no password to put on the clipboard at line ${selected_line}."
  if [[ $clip -eq 1 ]]; then
    clip "$pass" "$path"
  elif [[ $qrcode -eq 1 ]]; then
    qrcode "$pass" "$path"
  fi
else
  die "Error: $path is not in the password store."
fi
