#!/bin/bash
set -euo pipefail
umask 077

export OUTPUT_DIR="${OUTPUT_DIR:-$HOME/output}"
export GNUPG_EMAIL_ADDRESS="${GNUPG_EMAIL_ADDRESS:-}"
export GNUPGHOME="$(mktemp -d)"
export GPG_PASSPHRASE="${GPG_PASSPHRASE:-}"
export GPG_USE_LOOPBACK="${GPG_USE_LOOPBACK:-}"

cleanup() {
  rm -rf "$GNUPGHOME"
}
trap cleanup EXIT

if [ -z "$GNUPG_EMAIL_ADDRESS" ]; then
  echo "GNUPG_EMAIL_ADDRESS is not set." >&2
  exit 1
fi

PUBLIC_KEY_PATH="${OUTPUT_DIR}/<${GNUPG_EMAIL_ADDRESS}>.public.gpg-key"
PRIVATE_SUBKEY_PATH="${OUTPUT_DIR}/<${GNUPG_EMAIL_ADDRESS}>.private.gpg-subkeys"

if [ ! -f "$PUBLIC_KEY_PATH" ]; then
  echo "Public key file not found: $PUBLIC_KEY_PATH" >&2
  exit 1
fi

if [ ! -f "$PRIVATE_SUBKEY_PATH" ]; then
  echo "Private subkey file not found: $PRIVATE_SUBKEY_PATH" >&2
  exit 1
fi

mkdir -p "$GNUPGHOME"
chmod 700 "$GNUPGHOME"
printf '%s\n' 'allow-loopback-pinentry' > "$GNUPGHOME/gpg-agent.conf"
gpgconf --kill gpg-agent 2>/dev/null || true

gpg --batch --quiet --import "$PUBLIC_KEY_PATH"
gpg --batch --quiet --import "$PRIVATE_SUBKEY_PATH"

if [ "$GPG_USE_LOOPBACK" = "1" ]; then
  exec 3<<<"$GPG_PASSPHRASE"
  exec gpg --batch --pinentry-mode loopback --passphrase-fd 3 "$@"
fi

exec gpg "$@"
