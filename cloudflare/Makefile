# Manage the Cloudflare Terraform root.
#   make init
#   make plan
#   make apply
#   make encrypt-all
#   make decrypt-all
#   make cleanup

.PHONY: help init plan apply

help:
	@echo "targets: init plan apply agent-inbox encrypt-all decrypt-all cleanup"

init:
	terraform init

plan:
	terraform plan

apply:
	terraform apply

# Deploy the pinned Agentic Inbox Worker and store its Access secrets.
# The R2 bucket and the Access application must already exist.
.PHONY: agent-inbox
agent-inbox:
	@set -euo pipefail; \
	token=$$(python3 -c 'import re; print(re.search(r"cloudflare_api_token\s*=\s*\"([^\"]+)\"", open("terraform.tfvars").read()).group(1))'); \
	aud=$$(terraform output -raw inbox_access_aud); \
	src=$$(mktemp -d); \
	trap 'rm -rf "$$src"' EXIT; \
	git clone https://github.com/cloudflare/agentic-inbox.git "$$src"; \
	git -C "$$src" checkout 48039bb6785af34e592c2966f87cde2b255c4c80; \
	python3 patch-agent-inbox.py "$$src/wrangler.jsonc"; \
	npm ci --prefix "$$src"; \
	export CLOUDFLARE_API_TOKEN="$$token"; \
	export CLOUDFLARE_ACCOUNT_ID=e3108199d8c3ee04b18bf1b0a2ab79a2; \
	( cd "$$src" && npm run deploy ); \
	printf '%s' "$$aud" | ( cd "$$src" && npx wrangler secret put POLICY_AUD ); \
	printf '%s' "https://cowzaap.cloudflareaccess.com" | ( cd "$$src" && npx wrangler secret put TEAM_DOMAIN )

BINARY := \
	terraform.tfvars terraform.tfvars.enc \
	terraform.tfstate terraform.tfstate.enc \
	terraform.tfstate.backup terraform.tfstate.backup.enc \
	generated/tunnel_token generated/tunnel_token.enc \
	generated/orca_tunnel_token generated/orca_tunnel_token.enc \
	generated/orca_service_token generated/orca_service_token.enc

include ../shared/Makefile
