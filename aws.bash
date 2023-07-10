#!/usr/bin/env bash
set -e
set -o pipefail

# handle aws credentials, mostly used with `credentials_process` in AWS sdk `config` files.
CREDPROC_VERSION="1" # constant for the SDK handoff

# first, go to the password store directory. save the old directory for get_shell.
opwd="${PWD}"
cd "${PREFIX}" || { printf 'could not return to password store PREFIX\n' 1>&2 ; exit 1 ; }

type jq 2>/dev/null 1>&2 || { printf 'jq required, please add to PATH\n' 1>&2 ; exit 1 ; }
type aws 2>/dev/null 1>&2 || { printf 'aws required, please add to PATH\n' 1>&2 ; exit 1 ; }
type date 2>/dev/null 1>&2 || { printf 'date required, please add to PATH\n' 1>&2 ; exit 1 ; }

# all the below stuff is explicitly using the builtin so that it doesn't start a process revealing secrets.
# pre, post printing
preamble () {
  builtin printf '%s\n' '{' '  "Version": '"${CREDPROC_VERSION}"','
}

postfix () {
  builtin printf '%s\n' '}'
}

# handle a slug of arguments as k/v printing
kvp () {
  # handle everything except the last two...
  while [ "${#}" -gt 2 ] ; do
    builtin printf '  "%s": "%s",\n' "${1}" "${2}"
    shift ; shift
  done
  # and print the last two now.
  builtin printf '  "%s": "%s"\n' "${1}" "${2}"
}

# handle aws credentials
aws_credproc () {
  local pass_item="${1}"
  shift
  local line AccessKeyId SecretAccessKey SessionToken Expiration mfaser kva tokencode _opt OPTARG OPTIND use_mfa rolesrc

  while getopts "mr:" _opt ; do
    case "${_opt}" in
     m) # mfa
       use_mfa=1
     ;;
     r) # role
       rolesrc="${OPTARG}"
     ;;
     *) # halp
     cat <<EOF>&2
supported options:
 -m : use mfa via pass otp (uses the same password store item)
 -r ROLE : assume role after getting creds (and mfa)
EOF
      exit 1
      ;;
    esac
  done
  shift "$((OPTIND-1))"

  # read the password store item for starting values.
  while read -r line ; do
    case "${line}" in
      "AWS_MFA_SERIAL: "*) mfaser="${line#AWS_MFA_SERIAL: }" ;;
      "AWS_ACCESS_KEY_ID: "*) AccessKeyId="${line#AWS_ACCESS_KEY_ID: }" ;;
      "AWS_SECRET_ACCESS_KEY: "*) SecretAccessKey="${line#AWS_SECRET_ACCESS_KEY: }" ;;
    esac
  done < <(pass ls "${pass_item}")

  # we *have* to have pulled an akid and secret at this point.
  { [[ "${AccessKeyId}" ]] && [[ "${SecretAccessKey}" ]] ; } || { printf 'could not retrieve AWS credentials from password item\n' 1>&2 ; exit 1 ; }

  # handle needing a session token (mfa)...
  # this will *replace* the secret and akid
  # also, you better trust the `aws` and `jq` commands!
  [[ "${use_mfa}" -eq 1 ]] && {
    [[ "${mfaser}" ]] || { printf 'could not retrieve MFA device serial from password item\n' 1>&2 ; exit 1 ; }
    tokencode="$(pass otp "${pass_item}")"
    [[ "${tokencode}" ]] || { printf 'could not get OTP code from password item\n' 1>&2 ; exit 1 ; }
    eval "$(\
      AWS_SECRET_ACCESS_KEY="${SecretAccessKey}" \
      AWS_ACCESS_KEY_ID="${AccessKeyId}" \
      aws sts get-session-token --serial-number "${mfaser}" --token-code "${tokencode}" | \
        jq -r '.Credentials | to_entries[] | "printf -v \(.key) \"\(.value)\";"' \
    )"
  }

  # handle assuming a role. this could *also* replace your tokens ;)
  [[ "${rolesrc}" ]] && {
    eval "$(\
      AWS_SECRET_ACCESS_KEY="${SecretAccessKey}" \
      AWS_ACCESS_KEY_ID="${AccessKeyId}" \
      AWS_SESSION_TOKEN="${SessionToken}" \
      aws sts assume-role --role-arn "${rolesrc}" --role-session-name "pass-$(date +%s)" | \
        jq -r '.Credentials|to_entries[]|"printf -v \(.key) \"\(.value)\";"' \
    )"
  }

  # compose kva now.
  kva=("AccessKeyId" "${AccessKeyId}" "SecretAccessKey" "${SecretAccessKey}")
  # if we have a session token, we have expiry, add those.
  [[ "${SessionToken}" ]] && kva=("${kva[@]}" "SessionToken" "${SessionToken}" "Expiration" "${Expiration}")

  preamble
  kvp "${kva[@]}"
  postfix
}

# if we do make an AWS_SHARED_CREDENTIALS_FILE, clean it up.
cleanup () {
  [ -n "${PASS_AWS_SHARED_CREDENTIALS_FILE}" ] && rm "${PASS_AWS_SHARED_CREDENTIALS_FILE}"
}

trap cleanup EXIT ERR

# start an interactive shell via AWS_SHARED_CREDENTIALS_FILE
get_shell () {
  PASS_AWS_SHARED_CREDENTIALS_FILE=$(mktemp /dev/shm/cr.XXXXXX)
  # this will _always_ give you tokens with the default profile. you want multi-role? go wire the sdk yourself.
  {
    printf '[%s]\n' 'default'
    # munge the credproc format to a shared credentials file format...
    aws_credproc "${@}" | jq -r \
      '.aws_access_key_id = .AccessKeyId | .aws_secret_access_key = .SecretAccessKey | (if .SessionToken != null then .aws_session_token = .SessionToken else . end) | del (.SessionToken) | del(.AccessKeyId) | del(.SecretAccessKey) | del(.Version) | to_entries[] | "\(.key) = \(.value)"'
  } > "${PASS_AWS_SHARED_CREDENTIALS_FILE}"
  export AWS_SHARED_CREDENTIALS_FILE="${PASS_AWS_SHARED_CREDENTIALS_FILE}"
  export AWS_PROFILE="default"
  cd "${opwd}" || { printf 'could not return to CWD for shell execution??' 1>&2 ; exit 1 ; }
  bash -i
}

verb="${1}" ; shift

case "${verb}" in
  credproc) aws_credproc "${@}" ;;
  shell)    get_shell "${@}"    ;;
  *) cat <<EOF>&2
credproc - return output appropriate for AWS SDK \`credential_process\`
shell - assume shell with environment variables
EOF
  ;;
esac
