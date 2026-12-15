FLOCI_IMAGE     ?= docker.io/floci/floci:2.7.0
FLOCI_CONTAINER ?= terragrunt-explicit-stacks-floci
FLOCI_PORT      ?= 4566
PODMAN          ?= podman

export FLOCI_ENDPOINT  := http://localhost:$(FLOCI_PORT)
export TG_DOWNLOAD_DIR := $(CURDIR)/.terragrunt-cache-floci

# Floci uses a 12-digit access key id as the account id: nethub-prod, orders-prod and payments-nonprod of accounts.hcl.
AWS_NETHUB   := AWS_ACCESS_KEY_ID=111111111111 AWS_SECRET_ACCESS_KEY=test AWS_REGION=eu-central-1 aws --no-cli-pager --endpoint-url $(FLOCI_ENDPOINT)
AWS_ORDERS   := AWS_ACCESS_KEY_ID=222222222222 AWS_SECRET_ACCESS_KEY=test AWS_REGION=eu-central-1 aws --no-cli-pager --endpoint-url $(FLOCI_ENDPOINT)
AWS_PAYMENTS := AWS_ACCESS_KEY_ID=333333333333 AWS_SECRET_ACCESS_KEY=test AWS_REGION=eu-central-1 aws --no-cli-pager --endpoint-url $(FLOCI_ENDPOINT)

TERRAGRUNT = terragrunt run --all --non-interactive --working-dir systems --filter './*/*/*/$(1)'

.PHONY: envs test-global test-central test-north floci-up floci-down

# Prints the environment that points Terragrunt at Floci, to load it into the shell.
envs:
	@echo "export FLOCI_ENDPOINT=$(FLOCI_ENDPOINT)"
	@echo "export TG_DOWNLOAD_DIR=$(TG_DOWNLOAD_DIR)"

test-global:
	$(call TERRAGRUNT,global) -- apply -auto-approve

test-central:
	$(call TERRAGRUNT,eu-central-1) -- apply -auto-approve

test-north:
	$(call TERRAGRUNT,eu-north-1) -- apply -auto-approve

# Starts Floci with one organization that has RAM sharing enabled, so the hub shares its transit gateways
# without invitations.
floci-up:
	$(PODMAN) run -d --name $(FLOCI_CONTAINER) -p $(FLOCI_PORT):4566 $(FLOCI_IMAGE)
	until curl -sf $(FLOCI_ENDPOINT)/_floci/health >/dev/null; do sleep 1; done
	$(AWS_NETHUB) organizations create-organization --feature-set ALL
	handshake=$$($(AWS_NETHUB) organizations invite-account-to-organization --target Id=222222222222,Type=ACCOUNT --query Handshake.Id --output text) && \
		$(AWS_ORDERS) organizations accept-handshake --handshake-id $$handshake
	handshake=$$($(AWS_NETHUB) organizations invite-account-to-organization --target Id=333333333333,Type=ACCOUNT --query Handshake.Id --output text) && \
		$(AWS_PAYMENTS) organizations accept-handshake --handshake-id $$handshake
	$(AWS_NETHUB) ram enable-sharing-with-aws-organization

floci-down:
	$(PODMAN) rm -f $(FLOCI_CONTAINER) || true
	rm -rf .state-floci
