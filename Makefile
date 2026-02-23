# ==================== Global Variables =================== #
SHELL := /bin/bash
BASE_DIR := $(shell pwd)
IMAGE := docker-gpg:latest
GPG_DIR ?= $(BASE_DIR)/gnupg

.PHONY: build keys keys_anon get_key import clean

# ======================== Targets ======================== #

# Build the Docker image
build:
	@docker build -t "$(IMAGE)" "$(BASE_DIR)"

# Generate keys with email and name
# Usage: make keys email=you@example.com name='Your Name'
keys:
	@mkdir -p "$(GPG_DIR)" && chown -f 1000:1000 "$(GPG_DIR)" 2>/dev/null || true
	@docker run --rm -it \
	  -e GNUPG_EMAIL_ADDRESS='$(email)' \
	  -e GNUPG_NAME_REAL='$(name)' \
	  -v "$(GPG_DIR)":/home/gpguser/output \
	  "$(IMAGE)"

# Generate anonymous keys
# Usage: make keys_anon
keys_anon:
	@mkdir -p "$(GPG_DIR)" && chown -f 1000:1000 "$(GPG_DIR)" 2>/dev/null || true
	@docker run --rm -it \
	  -v "$(GPG_DIR)":/home/gpguser/output \
	  "$(IMAGE)"

# Print a public key (or private with type=private)
# Usage: make get_key email=you@example.com [type=private]
get_key:
	@docker run --rm \
	  -e GNUPG_EMAIL_ADDRESS='$(email)' \
	  -v "$(GPG_DIR)":/home/gpguser/output \
	  "$(IMAGE)" \
	  /usr/local/bin/get-gpg-key.sh $(type)

# Import keys into a temporary GPG keychain
# Usage: make import email=you@example.com
import:
	@docker run --rm -it \
	  -e GNUPG_EMAIL_ADDRESS='$(email)' \
	  -v "$(GPG_DIR)":/home/gpguser/output \
	  "$(IMAGE)" \
	  /usr/local/bin/import-from-external-drive.sh

# Remove the Docker image
clean:
	@docker rmi "$(IMAGE)" 2>/dev/null || true
