#!/bin/bash
set -euo pipefail
umask 077

export OUTPUT_DIR="${OUTPUT_DIR:-$HOME/output}"
export GNUPG_EMAIL_ADDRESS="${GNUPG_EMAIL_ADDRESS:-anon@anonymous.com}"
export GNUPG_NAME_REAL="${GNUPG_NAME_REAL:-Anonymous User}"
export GNUPG_NAME_COMMENT="Real name"
export GNUPGHOME="$(mktemp -d)"

# Allow loopback pinentry for passphrase-fd usage
mkdir -p "$GNUPGHOME"
chmod 700 "$GNUPGHOME"
echo "allow-loopback-pinentry" > "$GNUPGHOME/gpg-agent.conf"

# ---------------------------------------------------------------------------
# Prompt for passphrase interactively (never appears in shell history or
# process list).  Falls back to no-passphrase when stdin is not a terminal.
# ---------------------------------------------------------------------------
read_passphrase() {
  if [ -t 0 ]; then
    local pass1 pass2
    read -rsp "Enter passphrase (empty for no passphrase): " pass1
    echo >&2
    if [ -n "$pass1" ]; then
      read -rsp "Confirm passphrase: " pass2
      echo >&2
      if [ "$pass1" != "$pass2" ]; then
        echo "Error: Passphrases do not match." >&2
        exit 1
      fi
    fi
    printf '%s' "$pass1"
  else
    printf ''
  fi
}

gnupg_whitespace_trim() {
  local var="$*"
  var="${var#"${var%%[![:space:]]*}"}"
  var="${var%"${var##*[![:space:]]}"}"
  echo -n "$var"
}

generate_master_key() {
  local passphrase="$1"
  local anonymous="${2:-}"

  if [ "$anonymous" == "anonymous" ]; then
    export GNUPG_NAME_REAL="Anonymous User"
    export GNUPG_NAME_COMMENT="Anonymous"
    export GNUPG_EMAIL_ADDRESS="anon@anonymous.com"
  fi

  local protection_line="%no-protection"
  if [ -n "$passphrase" ]; then
    protection_line="Passphrase: $passphrase"
  fi

  cat > "$GNUPGHOME/gpg-key-info" <<EOF
%echo Generating a GPG key...
Key-Type: RSA
Key-Length: 4096
$protection_line
Subkey-Type: RSA
Subkey-Usage: sign
Subkey-Length: 4096
Name-Real: $GNUPG_NAME_REAL
Name-Comment: $GNUPG_NAME_COMMENT
Name-Email: $GNUPG_EMAIL_ADDRESS
Expire-Date: 2y
%commit
%echo Finished generating keys.
EOF

  gpg --expert --batch --generate-key "$GNUPGHOME/gpg-key-info"
  rm -f "$GNUPGHOME/gpg-key-info"
}

generate_subkey() {
  local passphrase="$1"
  local fingerprint
  fingerprint=$(gnupg_whitespace_trim "$(gpg --list-secret-keys --keyid-format LONG | grep -A 1 sec | tail -1)")

  # Restart gpg-agent to ensure it picks up loopback config
  gpgconf --kill gpg-agent 2>/dev/null || true

  printf '%s' "$passphrase" | gpg --batch --yes \
    --pinentry-mode loopback --passphrase-fd 0 \
    --quick-add-key "$fingerprint"
}

export_keys() {
  gpg --export-secret-keys --armor "$GNUPG_EMAIL_ADDRESS" \
    > "<${GNUPG_EMAIL_ADDRESS}>.private.gpg-key"
  gpg --export-secret-subkeys --armor "$GNUPG_EMAIL_ADDRESS" \
    > "<${GNUPG_EMAIL_ADDRESS}>.private.gpg-subkeys"
  gpg --export --armor "$GNUPG_EMAIL_ADDRESS" \
    > "<${GNUPG_EMAIL_ADDRESS}>.public.gpg-key"
  cp -a "$GNUPGHOME/openpgp-revocs.d/"*.rev "<${GNUPG_EMAIL_ADDRESS}>.rev"
}

gpg_list_keys_long() {
  gpg --list-secret-keys --keyid-format LONG
}

backup_to_output() {
  mkdir -p "$OUTPUT_DIR"
  cp -a "<${GNUPG_EMAIL_ADDRESS}>"* "$OUTPUT_DIR/"
}

delete_keys_from_keychain() {
  local fingerprint
  fingerprint=$(gnupg_whitespace_trim "$(gpg --list-secret-keys --keyid-format LONG | grep -A 1 sec | tail -1)")
  gpg --yes --batch --quiet --delete-secret-keys "$fingerprint"
  gpg --yes --batch --quiet --delete-keys "$fingerprint"
}

cleanup() {
  rm -rf "<${GNUPG_EMAIL_ADDRESS}>"*
  rm -rf "$GNUPGHOME"
}

main() {
  local anonymous="${1:-}"

  # Read passphrase securely via interactive prompt
  local passphrase
  passphrase=$(read_passphrase)

  echo "==> Generating master key..."
  generate_master_key "$passphrase" "$anonymous"
  gpg_list_keys_long

  echo "==> Generating subkey..."
  generate_subkey "$passphrase"
  gpg_list_keys_long

  echo "==> Exporting keys..."
  export_keys

  echo "==> Saving keys to output directory..."
  backup_to_output

  echo "==> Cleaning up temporary keychain..."
  delete_keys_from_keychain
  cleanup

  echo "==> Done! Keys saved to $OUTPUT_DIR"
  ls -la "$OUTPUT_DIR/"
}

main "${1:-}"
