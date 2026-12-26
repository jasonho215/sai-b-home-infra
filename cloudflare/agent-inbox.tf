# Agentic Inbox (https://github.com/cloudflare/agentic-inbox, 48039bb).
# Terraform owns the bucket, hostname, Access app, and routing rules.
# The Worker script is deployed with Wrangler: make -C cloudflare agent-inbox.

locals {
  agent_inbox_script = "agentic-inbox"
  agent_inbox_addresses = {
    dev           = "hermes-dev@cowzaap.dev"
    product-owner = "hermes-product-owner@cowzaap.dev"
    qa            = "hermes-qa@cowzaap.dev"
    tech-lead     = "hermes-tech-lead@cowzaap.dev"
  }
}

resource "cloudflare_r2_bucket" "agent_inbox" {
  account_id = var.account_id
  name       = local.agent_inbox_script
}

# Apex MX, SPF, and the cf2024-1 DKIM selector are created by enabling Email
# Routing (POST /zones/{zone_id}/email/routing/dns). Cloudflare then rejects
# edits to those records, so they stay outside this root.

resource "cloudflare_zero_trust_access_policy" "agent_inbox" {
  account_id = var.account_id
  name       = "sai-b-home agent inbox enrolled devices"
  decision   = "allow"

  include = [{
    device_posture = {
      integration_uid = cloudflare_zero_trust_device_posture_rule.gateway.id
    }
  }]

  exclude = local.orca_access_exclude
}

resource "cloudflare_zero_trust_access_application" "agent_inbox" {
  account_id                  = var.account_id
  name                        = "agent-inbox"
  domain                      = var.inbox_hostname
  type                        = "self_hosted"
  session_duration            = "24h"
  allow_authenticate_via_warp = true
  auto_redirect_to_identity   = false

  policies = [{
    id         = cloudflare_zero_trust_access_policy.agent_inbox.id
    precedence = 1
  }]
}

resource "cloudflare_workers_custom_domain" "agent_inbox" {
  account_id = var.account_id
  zone_id    = var.zone_id
  hostname   = var.inbox_hostname
  service    = local.agent_inbox_script
}

resource "cloudflare_email_routing_rule" "agent_inbox" {
  for_each = local.agent_inbox_addresses

  zone_id = var.zone_id
  name    = "Hermes ${each.key}"
  enabled = true

  matchers = [{
    type  = "literal"
    field = "to"
    value = each.value
  }]

  actions = [{
    type  = "worker"
    value = [local.agent_inbox_script]
  }]
}
