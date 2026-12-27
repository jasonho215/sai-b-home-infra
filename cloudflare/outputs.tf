output "tunnel_id" {
  description = "Remotely managed cloudflared tunnel for the home cluster."
  value       = cloudflare_zero_trust_tunnel_cloudflared.this.id
}

output "mattermost_url" {
  description = "Mattermost URL. Its Access application is separate from the Kubernetes API."
  value       = "https://${var.mattermost_hostname}"
}

output "inbox_url" {
  description = "Agentic Inbox. Each Hermes role profile has a mailbox on this host."
  value       = "https://${var.inbox_hostname}"
}

output "inbox_access_aud" {
  description = "Access application audience. Wrangler stores this as the Worker secret POLICY_AUD."
  value       = cloudflare_zero_trust_access_application.agent_inbox.aud
  sensitive   = true
}

output "hermes_url" {
  description = "Hermes dashboard URL. Its Access application is separate from Mattermost and the Kubernetes API."
  value       = "https://${var.hermes_hostname}"
}

output "kubernetes_access_application" {
  description = "Private Access application for the OKE API on TCP 6443. Enrollment alone does not allow this destination."
  value       = cloudflare_zero_trust_access_application.kubernetes.name
}

output "private_routes" {
  description = "CIDRs published through the tunnel."
  value       = local.private_routes
}

output "warp_profile_id" {
  description = "Default device profile. Its split-tunnel exclude list is managed in device.tf."
  value       = cloudflare_zero_trust_device_default_profile.warp.policy_id
}

output "home_desktop_agent_vm_orca_hostname" {
  description = "Access hostname for Orca Mobile. The phone connects with wss on port 443. Origin is 127.0.0.1:6768."
  value       = local.home_desktop_agent_vm_orca_hostname
}

output "home_desktop_agent_vm_hostname" {
  description = "Access hostname for home-desktop-agent-vm. Connect with cloudflared access ssh."
  value       = local.home_desktop_agent_vm_hostname
}

output "home_desktop_agent_vm_tunnel_id" {
  description = "cloudflared tunnel that runs on home-desktop-agent-vm."
  value       = cloudflare_zero_trust_tunnel_cloudflared.orca.id
}

output "home_desktop_agent_vm_device_profile_id" {
  description = "Include-mode device profile for home-desktop-agent-vm."
  value       = cloudflare_zero_trust_device_custom_profile.orca.policy_id
}
