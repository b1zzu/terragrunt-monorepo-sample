FLOCI_IMAGE     ?= docker.io/floci/floci:2.7.0
FLOCI_PORT      ?= 4566
FLOCI_CONTAINER ?= terragrunt-explicit-stacks-floci-$(FLOCI_PORT)
PODMAN          ?= podman

FLOCI_ENDPOINT := http://localhost:$(FLOCI_PORT)
FLOCI_DIR      := $(CURDIR)/.floci/$(FLOCI_PORT)

# Terragrunt and Terraform use the AWS profile of each account, as on AWS. floci-profiles writes the profiles of
# the Floci on FLOCI_PORT.
export AWS_CONFIG_FILE             := $(FLOCI_DIR)/config
export AWS_SHARED_CREDENTIALS_FILE := $(FLOCI_DIR)/credentials
export TG_DOWNLOAD_DIR             := $(FLOCI_DIR)/terragrunt-cache

# The accounts of accounts.hcl, as <account>:<id>.
ACCOUNTS   := nethub-prod:111111111111 orders-prod:222222222222 payments-nonprod:333333333333
AWS        = aws --no-cli-pager --profile
TERRAGRUNT = terragrunt run --all --non-interactive --working-dir systems --filter './*/*/*/$(1)'

.PHONY: envs floci-profiles test-state test-global test-central test-north floci-up floci-down

# Prints the environment that points Terragrunt at the Floci on FLOCI_PORT, to load it into the shell.
envs:
	@echo "export AWS_CONFIG_FILE=$(AWS_CONFIG_FILE)"
	@echo "export AWS_SHARED_CREDENTIALS_FILE=$(AWS_SHARED_CREDENTIALS_FILE)"
	@echo "export TG_DOWNLOAD_DIR=$(TG_DOWNLOAD_DIR)"

# Writes one profile per account. Floci uses the 12-digit access key id as the account id.
floci-profiles:
	mkdir -p $(FLOCI_DIR)
	for account in $(ACCOUNTS); do \
		printf '[profile %s]\nregion = eu-central-1\nendpoint_url = %s\n\n' "$${account%%:*}" "$(FLOCI_ENDPOINT)"; \
	done > $(AWS_CONFIG_FILE)
	for account in $(ACCOUNTS); do \
		printf '[%s]\naws_access_key_id = %s\naws_secret_access_key = test\n\n' "$${account%%:*}" "$${account##*:}"; \
	done > $(AWS_SHARED_CREDENTIALS_FILE)

test-state:
	TG_NON_INTERACTIVE=true hack/bootstrap-state-bucket.sh

test-global:
	$(call TERRAGRUNT,global) -- apply -auto-approve

test-central:
	$(call TERRAGRUNT,eu-central-1) -- apply -auto-approve

test-north:
	$(call TERRAGRUNT,eu-north-1) -- apply -auto-approve

# Starts Floci on FLOCI_PORT, writes the profiles of its accounts and creates one organization that has RAM sharing
# enabled, so the hub shares its transit gateways without invitations. Then it creates the state buckets.
floci-up: floci-profiles
	$(PODMAN) run -d --name $(FLOCI_CONTAINER) -p $(FLOCI_PORT):4566 $(FLOCI_IMAGE)
	until curl -sf $(FLOCI_ENDPOINT)/_floci/health >/dev/null; do sleep 1; done
	$(AWS) nethub-prod organizations create-organization --feature-set ALL
	handshake=$$($(AWS) nethub-prod organizations invite-account-to-organization --target Id=222222222222,Type=ACCOUNT --query Handshake.Id --output text) && \
		$(AWS) orders-prod organizations accept-handshake --handshake-id $$handshake
	handshake=$$($(AWS) nethub-prod organizations invite-account-to-organization --target Id=333333333333,Type=ACCOUNT --query Handshake.Id --output text) && \
		$(AWS) payments-nonprod organizations accept-handshake --handshake-id $$handshake
	$(AWS) nethub-prod ram enable-sharing-with-aws-organization
	$(MAKE) --no-print-directory test-state

floci-down:
	$(PODMAN) rm -f $(FLOCI_CONTAINER) || true
	rm -rf $(FLOCI_DIR)
