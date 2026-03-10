#!/bin/bash
set -euo pipefail
umask 077

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BASE_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"

git_config_get() {
  git config --get "$1" 2>/dev/null || true
}

git_config_get_path() {
  git config --path --get "$1" 2>/dev/null || true
}

git_config_get_bool() {
  local value
  value="$(git config --bool --get "$1" 2>/dev/null || true)"
  printf '%s' "$value"
}

IMAGE="${IMAGE:-$(git_config_get docker-gpg.image)}"
IMAGE="${IMAGE:-docker-gpg:latest}"

GPG_DIR="${GPG_DIR:-$(git_config_get_path docker-gpg.gpgdir)}"
GPG_DIR="${GPG_DIR:-$BASE_DIR/gnupg}"

GNUPG_EMAIL_ADDRESS="${GNUPG_EMAIL_ADDRESS:-$(git_config_get docker-gpg.email)}"
DOCKER_GPG_PROMPT_PASSPHRASE="${DOCKER_GPG_PROMPT_PASSPHRASE:-$(git_config_get_bool docker-gpg.promptpassphrase)}"

if [ -z "$GNUPG_EMAIL_ADDRESS" ]; then
  echo "docker-gpg.email is not configured. Run: make git_sign_setup email=you@example.com" >&2
  exit 1
fi

if [ ! -d "$GPG_DIR" ]; then
  echo "Configured GPG_DIR does not exist: $GPG_DIR" >&2
  exit 1
fi

docker_args=(
  run
  --rm
  -i
  -e "GNUPG_EMAIL_ADDRESS=$GNUPG_EMAIL_ADDRESS"
  -e "OUTPUT_DIR=/home/gpguser/output"
  -v "$GPG_DIR:/home/gpguser/output:ro"
)

if [ "$DOCKER_GPG_PROMPT_PASSPHRASE" = "true" ] || [ "$DOCKER_GPG_PROMPT_PASSPHRASE" = "1" ]; then
  if [ ! -r /dev/tty ] || [ ! -w /dev/tty ]; then
    echo "Passphrase prompt requested, but /dev/tty is unavailable." >&2
    exit 1
  fi

  passphrase=''
  read -rsp "Enter GPG passphrase (empty if none): " passphrase < /dev/tty
  printf '\n' > /dev/tty
  export GPG_PASSPHRASE="$passphrase"
  docker_args+=(
    -e GPG_USE_LOOPBACK=1
    -e GPG_PASSPHRASE
  )
fi

docker_args+=(
  "$IMAGE"
  /usr/local/bin/git-gpg-sign.sh
  "$@"
)

docker "${docker_args[@]}"
