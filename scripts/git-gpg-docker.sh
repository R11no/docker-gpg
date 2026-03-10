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

debug_log() {
  if [ "${DOCKER_GPG_DEBUG:-}" = "1" ] || [ "${DOCKER_GPG_DEBUG:-}" = "true" ]; then
    echo "[docker-gpg] $*" >&2
  fi
}

normalize_passphrase() {
  local passphrase="$1"
  passphrase="${passphrase%$'\r'}"
  printf '%s' "$passphrase"
}

resolve_passphrase_file() {
  local passphrase_file="$1"

  debug_log "Trying passphrase file: $passphrase_file"

  if [ ! -r "$passphrase_file" ]; then
    echo "Passphrase file is not readable: $passphrase_file" >&2
    return 1
  fi

  normalize_passphrase "$(cat "$passphrase_file")"
}

resolve_passphrase_command() {
  local passphrase_command="$1"

  if [ -z "$passphrase_command" ]; then
    return 1
  fi

  debug_log "Trying passphrase command"
  normalize_passphrase "$(/bin/bash -lc "$passphrase_command")"
}

prompt_passphrase_tty() {
  local passphrase tty_fd

  if ! [ -t 2 ]; then
    debug_log "TTY prompt unavailable: stderr is not a TTY"
    return 1
  fi

  if ! { exec {tty_fd}<> /dev/tty; } 2>/dev/null; then
    debug_log "TTY prompt unavailable: /dev/tty could not be opened"
    return 1
  fi

  if ! read -rsp "Enter GPG passphrase (empty if none): " passphrase <&"$tty_fd"; then
    exec {tty_fd}>&-
    return 1
  fi

  printf '\n' >&"$tty_fd"
  exec {tty_fd}>&-
  normalize_passphrase "$passphrase"
}

prompt_passphrase_macos() {
  if ! command -v osascript >/dev/null 2>&1; then
    debug_log "macOS prompt unavailable: osascript not found"
    return 1
  fi

  debug_log "Showing macOS passphrase dialog"
  osascript <<'APPLESCRIPT'
try
  tell application "System Events"
    activate
    text returned of (display dialog "Enter GPG passphrase:" with title "Docker GPG" default answer "" with hidden answer buttons {"Cancel", "OK"} default button "OK")
  end tell
on error number -128
  error "Passphrase prompt canceled." number 1
end try
APPLESCRIPT
}

prompt_passphrase() {
  if prompt_passphrase_tty; then
    debug_log "Using TTY passphrase prompt"
    return 0
  fi

  if [[ "$(uname -s)" == "Darwin" ]]; then
    prompt_passphrase_macos
    debug_log "Using macOS passphrase dialog"
    return 0
  fi

  echo "Passphrase prompt requested, but no interactive prompt is available. Use DOCKER_GPG_PASSPHRASE or DOCKER_GPG_PASSPHRASE_FILE." >&2
  return 1
}

resolve_passphrase() {
  local passphrase=''

  if [ -n "$DOCKER_GPG_PASSPHRASE" ]; then
    debug_log "Using passphrase from DOCKER_GPG_PASSPHRASE"
    normalize_passphrase "$DOCKER_GPG_PASSPHRASE"
    return 0
  fi

  if [ "$DOCKER_GPG_PROMPT_PASSPHRASE" = "true" ] || [ "$DOCKER_GPG_PROMPT_PASSPHRASE" = "1" ]; then
    passphrase="$(prompt_passphrase)"
    if [ -n "$passphrase" ]; then
      debug_log "Using passphrase from interactive prompt"
      normalize_passphrase "$passphrase"
      return 0
    fi

    debug_log "Interactive prompt returned empty value"
  fi

  if [ -n "$DOCKER_GPG_PASSPHRASE_COMMAND" ]; then
    debug_log "Falling back to passphrase command"
    resolve_passphrase_command "$DOCKER_GPG_PASSPHRASE_COMMAND"
    return 0
  fi

  if [ -n "$DOCKER_GPG_PASSPHRASE_FILE" ]; then
    debug_log "Falling back to passphrase file"
    resolve_passphrase_file "$DOCKER_GPG_PASSPHRASE_FILE"
    return 0
  fi

  debug_log "No passphrase source resolved"
  return 1
}

IMAGE="${IMAGE:-$(git_config_get docker-gpg.image)}"
IMAGE="${IMAGE:-docker-gpg:latest}"

GPG_DIR="${GPG_DIR:-$(git_config_get_path docker-gpg.gpgdir)}"
GPG_DIR="${GPG_DIR:-$BASE_DIR/gnupg}"

GNUPG_EMAIL_ADDRESS="${GNUPG_EMAIL_ADDRESS:-$(git_config_get docker-gpg.email)}"
DOCKER_GPG_PROMPT_PASSPHRASE="${DOCKER_GPG_PROMPT_PASSPHRASE:-$(git_config_get_bool docker-gpg.promptpassphrase)}"
DOCKER_GPG_PASSPHRASE="${DOCKER_GPG_PASSPHRASE:-}"
DOCKER_GPG_PASSPHRASE_COMMAND="${DOCKER_GPG_PASSPHRASE_COMMAND:-$(git_config_get docker-gpg.passphrasecommand)}"
DOCKER_GPG_PASSPHRASE_FILE="${DOCKER_GPG_PASSPHRASE_FILE:-$(git_config_get_path docker-gpg.passphrasefile)}"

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

if [ "$DOCKER_GPG_PROMPT_PASSPHRASE" = "true" ] || [ "$DOCKER_GPG_PROMPT_PASSPHRASE" = "1" ] || [ -n "$DOCKER_GPG_PASSPHRASE" ] || [ -n "$DOCKER_GPG_PASSPHRASE_COMMAND" ] || [ -n "$DOCKER_GPG_PASSPHRASE_FILE" ]; then
  DOCKER_GPG_PASSPHRASE="$(resolve_passphrase)"

  export GPG_PASSPHRASE="$DOCKER_GPG_PASSPHRASE"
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
