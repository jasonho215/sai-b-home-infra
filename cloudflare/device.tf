# The default profile already exists in the account. Import it; do not create
# a second one. exclude replaces the whole split-tunnel list, so every entry
# that should survive is declared here: the Cloudflare defaults, the holes
# that keep the rest of 10.0.0.0/8 off the tunnel, and the Gemini hosts.
locals {
  warp_exclude_defaults = [
    { address = "ff05::/16" },
    { address = "ff04::/16" },
    { address = "ff03::/16" },
    { address = "ff02::/16" },
    { address = "ff01::/16" },
    { address = "fe80::/10", description = "IPv6 Link Local" },
    { address = "fd00::/8" },
    { address = "255.255.255.255/32", description = "DHCP Broadcast" },
    { address = "240.0.0.0/4" },
    { address = "224.0.0.0/24" },
    { address = "192.168.0.0/16" },
    { address = "192.0.0.0/24" },
    { address = "172.16.0.0/12" },
    { address = "169.254.0.0/16", description = "DHCP Unspecified" },
    { address = "100.64.0.0/10" },
  ]

  # Gaps left in 10.0.0.0/8. 10.0.1.0/24, 10.0.2.0/28, and 10.0.3.0/24 are
  # absent on purpose: those are the tunnel routes.
  warp_exclude_private_holes = [
    for cidr in [
      "10.8.0.0/13",
      "10.64.0.0/10",
      "10.4.0.0/14",
      "10.32.0.0/11",
      "10.2.0.0/15",
      "10.16.0.0/12",
      "10.128.0.0/9",
      "10.1.0.0/16",
      "10.0.8.0/21",
      "10.0.64.0/18",
      "10.0.4.0/22",
      "10.0.32.0/19",
      "10.0.2.64/26",
      "10.0.2.32/27",
      "10.0.2.16/28",
      "10.0.2.128/25",
      "10.0.16.0/20",
      "10.0.128.0/17",
      "10.0.0.0/24",
      ] : {
      address     = cidr
      description = "Remainder of 10.0.0.0/8 outside the home cluster"
    }
  ]

  # Google decides Gemini's region from the address it sees. The Cloudflare
  # One egress is not a region it accepts, so these names stay on the home path.
  warp_exclude_gemini = [
    for host in [
      "gemini.google.com",
      "generativelanguage.googleapis.com",
      "aistudio.google.com",
      "makersuite.google.com",
      "ai.google.dev",
      "alkalimakersuite-pa.clients6.google.com",
      "proactivebackend-pa.googleapis.com",
      ] : {
      host        = host
      description = "Gemini. Leave on the local path so Google sees the home address."
    }
  ]

  # A host entry covers that name and its subdomains. Excluded traffic uses
  # the system route, so with ProtonVPN connected it leaves through Proton.
  warp_exclude_claude_codex = [
    for host in [
      "anthropic.com",
      "claude.ai",
      "claude.com",
      "claudeusercontent.com",
      "openai.com",
      "chatgpt.com",
      "oaistatic.com",
      "oaiusercontent.com",
      ] : {
      host        = host
      description = "Claude and Codex. Leave on the local path so they use ProtonVPN."
    }
  ]
}

resource "cloudflare_zero_trust_device_default_profile" "warp" {
  account_id                              = var.account_id
  allow_mode_switch                       = false
  allow_updates                           = false
  allowed_to_leave                        = true
  auto_connect                            = 0
  captive_portal                          = 180
  disable_auto_fallback                   = false
  exclude_office_ips                      = false
  register_interface_ip_with_dns          = true
  sccm_vpn_boundary_support               = false
  switch_locked                           = false
  uninstall_protection                    = false
  enable_device_credential_authentication = false
  support_url                             = ""
  tunnel_protocol                         = ""

  service_mode_v2 = {
    mode = "warp"
  }

  exclude = concat(
    local.warp_exclude_defaults,
    local.warp_exclude_private_holes,
    local.warp_exclude_gemini,
    local.warp_exclude_claude_codex,
  )
}

# Onboarding profile that matches personal devices (e.g. MacBook, phone)
# enrolled as jasonho215@gmail.com. Include mode sends only the private cluster
# subnets, cowzaap.dev, and the Access team domain through WARP so ProtonVPN
# can carry Claude, Codex, and general internet traffic without WARP's firewall
# blocking ProtonVPN's outer tunnel.
import {
  to = cloudflare_zero_trust_device_custom_profile.personal
  id = "e3108199d8c3ee04b18bf1b0a2ab79a2/66b37dd8-aca4-47f3-adbd-1d4e115f8511"
}

resource "cloudflare_zero_trust_device_custom_profile" "personal" {
  account_id                     = var.account_id
  name                           = "Onboarding Device profile: 14/11/2026"
  description                    = "Personal devices (jasonho215@gmail.com). Include mode for cluster subnets and cowzaap.dev so ProtonVPN carries everything else."
  enabled                        = true
  precedence                     = 1000
  match                          = "identity.email in {\"jasonho215@gmail.com\"}"
  profile_type                   = "warp"
  allow_mode_switch              = false
  allow_updates                  = false
  allowed_to_leave               = true
  auto_connect                   = 0
  captive_portal                 = 180
  disable_auto_fallback          = false
  exclude_office_ips             = false
  register_interface_ip_with_dns = true
  sccm_vpn_boundary_support      = false
  switch_locked                  = false
  uninstall_protection           = false
  support_url                    = ""
  tunnel_protocol                = ""

  service_mode_v2 = {
    mode = "warp"
  }

  include = concat(
    [
      for name, cidr in local.private_routes : {
        address     = cidr
        description = "sai-b-home ${name}"
      }
    ],
    [
      {
        host        = "cowzaap.dev"
        description = "cowzaap.dev apex"
      },
      {
        host        = "*.cowzaap.dev"
        description = "All cowzaap.dev subdomains (SSH, Orca Mobile, Mattermost, Hermes, Inbox)"
      },
      {
        host        = local.orca_team_domain
        description = "Access team domain required by Include mode"
      },
    ],
  )
}
