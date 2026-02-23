#!/bin/bash
set -euo pipefail

finish() {
  echo 'Exiting...'
  exit 0
}
trap finish SIGINT

# If any arguments are supplied, run those as a command
if [ "$#" != 0 ]; then
  exec "$@"
fi

# Otherwise, generate keys based on environment variables
if [ -z "${GNUPG_EMAIL_ADDRESS:-}" ] || [ -z "${GNUPG_NAME_REAL:-}" ]; then
  echo "GNUPG_EMAIL_ADDRESS and GNUPG_NAME_REAL not set."
  echo "Generating anonymous key..."
  /usr/local/bin/gpg-key-gen.sh anonymous
else
  /usr/local/bin/gpg-key-gen.sh
fi
