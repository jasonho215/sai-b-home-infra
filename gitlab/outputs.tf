output "profile_identity" {
  description = "Bot username and commit email for each Hermes profile. The token is only in generated/<profile>.env."
  value       = local.profile_identity
}
