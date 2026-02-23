#!/bin/bash
set -euo pipefail

export OUTPUT_DIR="${OUTPUT_DIR:-$HOME/output}"
export GNUPG_EMAIL_ADDRESS="${GNUPG_EMAIL_ADDRESS:-anon@anonymous.com}"
export GNUPGHOME="${GNUPGHOME:-$HOME/.gnupg}"

# Allow loopback pinentry for passphrase-protected key import
mkdir -p "$GNUPGHOME"
chmod 700 "$GNUPGHOME"
echo "allow-loopback-pinentry" > "$GNUPGHOME/gpg-agent.conf"
gpgconf --kill gpg-agent 2>/dev/null || true

gpg_list_keys_long() {
  gpg --list-secret-keys --keyid-format LONG
}

import_keys() {
  gpg --batch --import "${OUTPUT_DIR}/<${GNUPG_EMAIL_ADDRESS}>.public.gpg-key"
  gpg --batch --pinentry-mode loopback --allow-secret-key-import --import "${OUTPUT_DIR}/<${GNUPG_EMAIL_ADDRESS}>.private.gpg-subkeys"
}

main() {
  import_keys
  gpg_list_keys_long
}

main
