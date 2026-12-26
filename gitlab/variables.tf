variable "gitlab_token" {
  description = "Personal access token with the api scope, from an Owner of gitlab_group. This token creates the profile bots. It is not one of them."
  type        = string
  sensitive   = true
}

variable "gitlab_group" {
  description = "GitLab group path. https://gitlab.com/project-1010 is the group project-1010."
  type        = string
  default     = "project-1010"
}

variable "profiles" {
  description = "Hermes role profiles under /opt/data/profiles. Each one gets its own group access token. The default profile (bell) is omitted and uses the existing owner account."
  type        = set(string)
  default     = ["dev", "product-owner", "qa", "tech-lead"]
}

variable "access_level" {
  description = "Role of each bot on the group. Protected branches that only maintainers can push to need maintainer."
  type        = string
  default     = "developer"
}
