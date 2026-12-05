output "tunnel_id" {
  description = "Remotely managed cloudflared tunnel for the home cluster."
  value       = cloudflare_zero_trust_tunnel_cloudflared.this.id
}

output "mattermost_url" {
  description = "Mattermost URL. Its Access application is separate from the Kubernetes API."
  value       = "https://${var.mattermost_hostname}"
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
