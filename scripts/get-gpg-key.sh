#!/bin/bash
set -euo pipefail

export OUTPUT_DIR="${OUTPUT_DIR:-$HOME/output}"
export GNUPG_EMAIL_ADDRESS="${GNUPG_EMAIL_ADDRESS:-anon@anonymous.com}"

KEY_FILENAME="public.gpg-key"

if [ "${1:-}" == "private" ]; then
  KEY_FILENAME="private.gpg-subkeys"
fi

KEY_PATH="${OUTPUT_DIR}/<${GNUPG_EMAIL_ADDRESS}>.${KEY_FILENAME}"

if [ ! -f "$KEY_PATH" ]; then
  echo "Key file not found: $KEY_PATH" >&2
  exit 1
fi

cat "$KEY_PATH"
