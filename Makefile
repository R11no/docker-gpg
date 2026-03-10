# ==================== Global Variables =================== #
SHELL := /bin/bash
BASE_DIR := $(shell pwd)
IMAGE := docker-gpg:latest
GPG_DIR ?= $(BASE_DIR)/gnupg

.PHONY: build keys keys_anon get_key import git_sign_init git_sign_setup git_sign_show git_sign_dryrun git_sign_test clean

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

# Rebuild the image and configure Git signing in one step
# Usage: make git_sign_init email=you@example.com [signingkey=<key id>] [scope=global|local] [promptpassphrase=true|false] [passphrasecommand='...'] [passphrasefile=/path/to/file]
git_sign_init: build git_sign_setup

# Configure Git to use Docker-backed GPG signing
# Usage: make git_sign_setup email=you@example.com [signingkey=<key id>] [scope=global|local] [promptpassphrase=true|false] [passphrasecommand='...'] [passphrasefile=/path/to/file]
git_sign_setup:
	@if [ -z "$(email)" ]; then \
	  echo "Usage: make git_sign_setup email=you@example.com [signingkey=<key id>] [scope=global|local] [promptpassphrase=true|false] [passphrasecommand='...'] [passphrasefile=/path/to/file]" >&2; \
	  exit 1; \
	fi
	@scope='$(if $(scope),--$(scope),--global)'; \
	promptpassphrase='$(if $(promptpassphrase),$(promptpassphrase),false)'; \
	passphrasecommand='$(passphrasecommand)'; \
	passphrasefile='$(passphrasefile)'; \
	if [ "$$scope" != "--global" ] && [ "$$scope" != "--local" ]; then \
	  echo "scope must be 'global' or 'local'" >&2; \
	  exit 1; \
	fi; \
	if [ "$$promptpassphrase" != "true" ] && [ "$$promptpassphrase" != "false" ]; then \
	  echo "promptpassphrase must be 'true' or 'false'" >&2; \
	  exit 1; \
	fi; \
	if [ -n "$$passphrasecommand" ] && [ -n "$$passphrasefile" ]; then \
	  echo "Set either passphrasecommand or passphrasefile, not both" >&2; \
	  exit 1; \
	fi; \
	chmod +x "$(BASE_DIR)/scripts/git-gpg-docker.sh" "$(BASE_DIR)/scripts/git-gpg-sign.sh"; \
	signingkey='$(if $(signingkey),$(signingkey),$(email))'; \
	git config "$$scope" gpg.program "$(BASE_DIR)/scripts/git-gpg-docker.sh"; \
	git config "$$scope" gpg.format openpgp; \
	git config "$$scope" user.signingkey "$$signingkey"; \
	git config "$$scope" commit.gpgsign true; \
	git config "$$scope" tag.gpgsign true; \
	git config "$$scope" docker-gpg.email '$(email)'; \
	git config "$$scope" docker-gpg.image '$(IMAGE)'; \
	git config "$$scope" docker-gpg.gpgdir '$(GPG_DIR)'; \
	git config "$$scope" docker-gpg.promptpassphrase "$$promptpassphrase"; \
	if [ -n "$$passphrasecommand" ]; then \
	  git config "$$scope" docker-gpg.passphrasecommand "$$passphrasecommand"; \
	else \
	  git config "$$scope" --unset-all docker-gpg.passphrasecommand 2>/dev/null || true; \
	fi; \
	if [ -n "$$passphrasefile" ]; then \
	  git config "$$scope" docker-gpg.passphrasefile "$$passphrasefile"; \
	else \
	  git config "$$scope" --unset-all docker-gpg.passphrasefile 2>/dev/null || true; \
	fi; \
	echo "Configured Git signing with $$scope using Docker GPG"; \
	echo "  gpg.program=$(BASE_DIR)/scripts/git-gpg-docker.sh"; \
	echo "  docker-gpg.email=$(email)"; \
	echo "  docker-gpg.image=$(IMAGE)"; \
	echo "  docker-gpg.gpgdir=$(GPG_DIR)"; \
	echo "  docker-gpg.promptpassphrase=$$promptpassphrase"; \
	echo "  docker-gpg.passphrasecommand=$$passphrasecommand"; \
	echo "  docker-gpg.passphrasefile=$$passphrasefile"

# Show current Docker-backed Git signing settings
git_sign_show:
	@echo "gpg.program: $$(git config --get gpg.program || true)"
	@echo "gpg.format: $$(git config --get gpg.format || true)"
	@echo "user.signingkey: $$(git config --get user.signingkey || true)"
	@echo "commit.gpgsign: $$(git config --get commit.gpgsign || true)"
	@echo "tag.gpgsign: $$(git config --get tag.gpgsign || true)"
	@echo "docker-gpg.email: $$(git config --get docker-gpg.email || true)"
	@echo "docker-gpg.image: $$(git config --get docker-gpg.image || true)"
	@echo "docker-gpg.gpgdir: $$(git config --path --get docker-gpg.gpgdir || true)"
	@echo "docker-gpg.promptpassphrase: $$(git config --bool --get docker-gpg.promptpassphrase || true)"
	@echo "docker-gpg.passphrasecommand: $$(git config --get docker-gpg.passphrasecommand || true)"
	@echo "docker-gpg.passphrasefile: $$(git config --path --get docker-gpg.passphrasefile || true)"

# Probe the current signing path without creating a commit
git_sign_dryrun:
	@printf 'docker-gpg signing probe\n' | DOCKER_GPG_DEBUG=1 "$(BASE_DIR)/scripts/git-gpg-docker.sh" \
	  --batch --armor --detach-sign --local-user "$$(git config --get user.signingkey)" \
	  >/dev/null
	@echo "Signing probe succeeded"

# Backward-compatible alias
git_sign_test: git_sign_dryrun

# Remove the Docker image
clean:
	@docker rmi "$(IMAGE)" 2>/dev/null || true
