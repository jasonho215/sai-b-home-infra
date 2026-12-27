# Home Hyper-V VM that runs the Orca server.
#
# SSH is a published hostname on this tunnel. sshd on the VM listens on
# 127.0.0.1 only, so the public internet has no path to port 22. Access
# still has to allow the client.
#
# The VM enrolls with a service token and gets its own device profile.
# Include mode sends only Mattermost, Hermes, and the Access team domain
# through WARP. ProtonVPN on the VM is the default route for everything
# else. Gateway and the Access excludes are the second lock: the cluster
# networks, the inbox, and this SSH app deny that identity even if the
# profile is wrong.

locals {
  # Cloudflare name is <location>-<machine>-<vm>.
  home_desktop_agent_vm          = "home-desktop-agent-vm"
  home_desktop_agent_vm_hostname = "${local.home_desktop_agent_vm}.cowzaap.dev"
  # Orca Mobile. Cloudflare dials 127.0.0.1:6768, so Orca stays on loopback.
  home_desktop_agent_vm_orca_hostname = "${local.home_desktop_agent_vm}-orca.cowzaap.dev"

  orca_team_domain = "cowzaap.cloudflareaccess.com"
  orca_identity    = "non_identity@${local.orca_team_domain}"

  # Service-token devices authenticate as this email and carry no groups.
  # This account rejects a service-token selector on an Allow policy, including
  # in exclude. The email is the selector that works. A later service token
  # shares the email until it has its own profile.
  orca_access_exclude = [
    {
      email = {
        email = local.orca_identity
      }
    },
  ]
}

resource "cloudflare_zero_trust_access_service_token" "orca" {
  account_id = var.account_id
  name       = local.home_desktop_agent_vm
  duration   = "forever"
}

resource "local_sensitive_file" "orca_service_token" {
  filename        = "${path.module}/generated/orca_service_token"
  file_permission = "0600"
  content         = "client_id=${cloudflare_zero_trust_access_service_token.orca.client_id}\nclient_secret=${cloudflare_zero_trust_access_service_token.orca.client_secret}\n"
}

# Existing enrollment app. This root only adds the service-token policy.
# The email allow policy stays as it is in the account.
data "cloudflare_zero_trust_access_policy" "warp_login_emails" {
  account_id = var.account_id
  policy_id  = "c1d91acb-b830-41d5-b933-ac530c7552d2"
}

resource "cloudflare_zero_trust_access_policy" "orca_enroll" {
  account_id = var.account_id
  name       = "${local.home_desktop_agent_vm} service token"
  decision   = "non_identity"

  include = [{
    service_token = {
      token_id = cloudflare_zero_trust_access_service_token.orca.id
    }
  }]
}

import {
  to = cloudflare_zero_trust_access_application.warp_login
  id = "accounts/e3108199d8c3ee04b18bf1b0a2ab79a2/0e64e683-c981-4cb0-9571-cb14875390d3"
}

resource "cloudflare_zero_trust_access_application" "warp_login" {
  account_id       = var.account_id
  name             = "Warp Login App"
  type             = "warp"
  domain           = "${local.orca_team_domain}/warp"
  session_duration = "24h"

  policies = [
    {
      id         = data.cloudflare_zero_trust_access_policy.warp_login_emails.id
      precedence = 1
    },
    {
      id         = cloudflare_zero_trust_access_policy.orca_enroll.id
      precedence = 2
    },
  ]

  lifecycle {
    prevent_destroy = true
    ignore_changes = [
      allowed_idps,
      app_launcher_visible,
      auto_redirect_to_identity,
      domain,
      name,
      session_duration,
    ]
  }
}

resource "cloudflare_zero_trust_device_custom_profile" "orca" {
  account_id                     = var.account_id
  name                           = local.home_desktop_agent_vm
  description                    = "home-desktop-agent-vm. WARP carries only Mattermost and Hermes."
  enabled                        = true
  precedence                     = 100
  match                          = "identity.email == \"${local.orca_identity}\""
  allow_mode_switch              = false
  allow_updates                  = false
  allowed_to_leave               = false
  auto_connect                   = 1
  captive_portal                 = 180
  disable_auto_fallback          = false
  exclude_office_ips             = false
  register_interface_ip_with_dns = false
  switch_locked                  = true
  profile_type                   = "warp"

  service_mode_v2 = {
    mode = "warp"
  }

  # Include mode. Anything absent here, including the cluster CIDRs, stays
  # off WARP and leaves through ProtonVPN.
  include = [
    {
      host        = var.mattermost_hostname
      description = "Mattermost"
    },
    {
      host        = var.hermes_hostname
      description = "Hermes dashboard"
    },
    {
      host        = local.orca_team_domain
      description = "Access team domain required by Include mode"
    },
  ]
}

resource "cloudflare_zero_trust_gateway_policy" "orca_block_cluster" {
  account_id  = var.account_id
  name        = "${local.home_desktop_agent_vm} block cluster networks"
  description = "home-desktop-agent-vm cannot use the private cluster routes."
  precedence  = 1
  enabled     = true
  action      = "block"
  filters     = ["l4"]
  traffic     = "net.dst.ip in {10.0.0.0/8}"
  identity    = "identity.email == \"${local.orca_identity}\""
}

resource "cloudflare_zero_trust_gateway_policy" "orca_block_other_cowzaap" {
  account_id  = var.account_id
  name        = "${local.home_desktop_agent_vm} block other cowzaap.dev sites"
  description = "home-desktop-agent-vm may open only Mattermost and Hermes on cowzaap.dev."
  precedence  = 2
  enabled     = true
  action      = "block"
  filters     = ["http"]
  traffic     = "http.request.host matches \".*\\.cowzaap\\.dev\" and not(http.request.host in {\"${var.mattermost_hostname}\" \"${var.hermes_hostname}\"})"
  identity    = "identity.email == \"${local.orca_identity}\""
}

resource "random_id" "orca_tunnel_secret" {
  byte_length = 32
}

resource "cloudflare_zero_trust_tunnel_cloudflared" "orca" {
  account_id    = var.account_id
  name          = local.home_desktop_agent_vm
  config_src    = "cloudflare"
  tunnel_secret = random_id.orca_tunnel_secret.b64_std
}

resource "cloudflare_zero_trust_access_policy" "orca_ssh" {
  account_id = var.account_id
  name       = "${local.home_desktop_agent_vm} enrolled devices"
  decision   = "allow"

  include = [{
    device_posture = {
      integration_uid = cloudflare_zero_trust_device_posture_rule.gateway.id
    }
  }]

  exclude = local.orca_access_exclude
}

resource "cloudflare_zero_trust_access_application" "orca_ssh" {
  account_id                  = var.account_id
  name                        = local.home_desktop_agent_vm
  domain                      = local.home_desktop_agent_vm_hostname
  type                        = "self_hosted"
  session_duration            = "24h"
  app_launcher_visible        = false
  allow_authenticate_via_warp = true
  auto_redirect_to_identity   = false

  policies = [{
    id         = cloudflare_zero_trust_access_policy.orca_ssh.id
    precedence = 1
  }]
}

resource "cloudflare_zero_trust_tunnel_cloudflared_config" "orca" {
  account_id = var.account_id
  tunnel_id  = cloudflare_zero_trust_tunnel_cloudflared.orca.id

  config = {
    ingress = [
      {
        hostname = local.home_desktop_agent_vm_hostname
        service  = "ssh://127.0.0.1:22"
        origin_request = {
          access = {
            required  = true
            team_name = "cowzaap"
            aud_tag   = [cloudflare_zero_trust_access_application.orca_ssh.aud]
          }
        }
      },
      {
        hostname = local.home_desktop_agent_vm_orca_hostname
        service  = "http://127.0.0.1:6768"
        origin_request = {
          access = {
            required  = true
            team_name = "cowzaap"
            aud_tag   = [cloudflare_zero_trust_access_application.orca_mobile.aud]
          }
        }
      },
      {
        service = "http_status:404"
      },
    ]
  }
}

resource "cloudflare_zero_trust_access_application" "orca_mobile" {
  account_id                  = var.account_id
  name                        = "${local.home_desktop_agent_vm}-orca"
  domain                      = local.home_desktop_agent_vm_orca_hostname
  type                        = "self_hosted"
  session_duration            = "24h"
  app_launcher_visible        = false
  allow_authenticate_via_warp = true
  auto_redirect_to_identity   = false

  policies = [{
    id         = cloudflare_zero_trust_access_policy.orca_ssh.id
    precedence = 1
  }]
}

resource "cloudflare_dns_record" "orca_ssh" {
  zone_id = var.zone_id
  name    = local.home_desktop_agent_vm_hostname
  type    = "CNAME"
  content = "${cloudflare_zero_trust_tunnel_cloudflared.orca.id}.cfargotunnel.com"
  proxied = true
  ttl     = 1
  comment = "SSH to home-desktop-agent-vm. Access gated. Origin listens on localhost."
}

resource "cloudflare_dns_record" "orca_mobile" {
  zone_id = var.zone_id
  name    = local.home_desktop_agent_vm_orca_hostname
  type    = "CNAME"
  content = "${cloudflare_zero_trust_tunnel_cloudflared.orca.id}.cfargotunnel.com"
  proxied = true
  ttl     = 1
  comment = "Orca Mobile for home-desktop-agent-vm. Access gated. Origin is 127.0.0.1:6768."
}

data "cloudflare_zero_trust_tunnel_cloudflared_token" "orca" {
  account_id = var.account_id
  tunnel_id  = cloudflare_zero_trust_tunnel_cloudflared.orca.id
}

resource "local_sensitive_file" "orca_tunnel_token" {
  filename        = "${path.module}/generated/orca_tunnel_token"
  content         = data.cloudflare_zero_trust_tunnel_cloudflared_token.orca.token
  file_permission = "0600"
}
