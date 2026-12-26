provider "gitlab" {
  token    = var.gitlab_token
  base_url = "https://gitlab.com"
}

resource "gitlab_group_access_token" "profile" {
  for_each = var.profiles

  group        = var.gitlab_group
  name         = "hermes-${each.key}"
  access_level = var.access_level
  scopes       = ["write_repository"]

  # GitLab.com refuses a token with no expiry. Apply again inside the last
  # 30 days and this replaces the token.
  rotation_configuration = {
    expiration_days    = 365
    rotate_before_days = 30
  }
}

data "gitlab_user" "profile" {
  for_each = gitlab_group_access_token.profile

  user_id = each.value.user_id
}

locals {
  # GitLab links a commit to the bot when the author email is that bot's
  # noreply address. public_email is often empty for a bot seen by a
  # non-admin token, so the username form is the fallback.
  profile_identity = {
    for name, user in data.gitlab_user.profile : name => {
      username = user.username
      email = (
        user.public_email != null && user.public_email != ""
        ? user.public_email
        : "${user.username}@noreply.gitlab.com"
      )
    }
  }
}

resource "local_sensitive_file" "profile_env" {
  for_each = local.profile_identity

  filename        = "${path.module}/generated/${each.key}.env"
  file_permission = "0600"
  content         = <<-EOT
    GITLAB_TOKEN=${gitlab_group_access_token.profile[each.key].token}
    GIT_AUTHOR_NAME=${each.value.username}
    GIT_AUTHOR_EMAIL=${each.value.email}
    GIT_COMMITTER_NAME=${each.value.username}
    GIT_COMMITTER_EMAIL=${each.value.email}
  EOT
}
