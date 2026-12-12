variable "app_display_name" {
  description = "Display name for the Entra ID (Azure AD) application registration."
  type        = string
  default     = "github-actions-oidc"
}

variable "github_org" {
  description = "GitHub organization or username that owns the repository."
  type        = string
}

variable "github_repo" {
  description = "Repository name (without org/user prefix) that is allowed to authenticate."
  type        = string
}

variable "github_branch" {
  description = "Branch allowed to authenticate. Use a separate federated credential per branch/environment if more than one is needed."
  type        = string
  default     = "main"
}

variable "role_scope_id" {
  description = <<-EOT
    Resource ID to scope the least-privilege role assignment to (e.g. a Key Vault or resource
    group), not the whole subscription. Leave empty to skip creating a role assignment -- this
    is a reference implementation, the exact role/scope depends on what the pipeline needs.
  EOT
  type        = string
  default     = ""
}

variable "role_definition_name" {
  description = "Built-in RBAC role to assign at role_scope_id. Narrow by default -- widen only if the pipeline genuinely needs more."
  type        = string
  default     = "Key Vault Secrets User"
}
