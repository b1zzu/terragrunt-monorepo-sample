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
ACCOUNTS     := nethub-prod:100000000001 orders-prod:100000000002 payments-prod:100000000003 \
                nethub-nonprod:200000000001 orders-nonprod:200000000002 payments-nonprod:200000000003
ENVIRONMENTS := prod nonprod
# Management account of the organization of each environment: on Floci, only the management account can share without
# invitations.
MANAGEMENT   := nethub-prod nethub-nonprod
SCOPES       := global eu-central-1 eu-north-1
TESTS        := $(foreach environment,$(ENVIRONMENTS),$(foreach scope,$(SCOPES),test-$(environment)-$(scope)))

AWS          = aws --no-cli-pager --profile

.PHONY: envs floci-profiles test-state test-global test-central test-north $(TESTS) floci-up floci-down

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

# test-<environment>-<scope> applies the units of the accounts of one environment in one scope. The account directory
# is named <account>-<environment>.
$(TESTS): test-%:
	terragrunt run --all --non-interactive --working-dir systems \
		--filter './*/*/*-$(firstword $(subst -, ,$*))/$(patsubst $(firstword $(subst -, ,$*))-%,%,$*)' \
		-- apply -auto-approve

test-global: $(foreach environment,$(ENVIRONMENTS),test-$(environment)-global)
test-central: $(foreach environment,$(ENVIRONMENTS),test-$(environment)-eu-central-1)
test-north: $(foreach environment,$(ENVIRONMENTS),test-$(environment)-eu-north-1)

# Starts Floci on FLOCI_PORT, writes the profiles of its accounts and creates one organization per environment, managed
# by its account in MANAGEMENT, with the accounts of that environment. RAM sharing within each organization is
# enabled, so each hub shares its transit gateways without invitations. Then it creates the state buckets.
floci-up: floci-profiles
	$(PODMAN) run -d --name $(FLOCI_CONTAINER) -p $(FLOCI_PORT):4566 $(FLOCI_IMAGE)
	until curl -sf $(FLOCI_ENDPOINT)/_floci/health >/dev/null; do sleep 1; done
	set -e; for management in $(MANAGEMENT); do \
		$(AWS) $$management organizations create-organization --feature-set ALL >/dev/null; \
		for account in $(ACCOUNTS); do \
			name=$${account%%:*}; \
			[ "$${name##*-}" = "$${management##*-}" ] && [ "$$name" != "$$management" ] || continue; \
			handshake=$$($(AWS) $$management organizations invite-account-to-organization \
				--target Id=$${account##*:},Type=ACCOUNT --query Handshake.Id --output text); \
			$(AWS) $$name organizations accept-handshake --handshake-id $$handshake >/dev/null; \
		done; \
		$(AWS) $$management ram enable-sharing-with-aws-organization >/dev/null; \
	done
	$(MAKE) --no-print-directory test-state

floci-down:
	$(PODMAN) rm -f $(FLOCI_CONTAINER) || true
	rm -rf $(FLOCI_DIR)
