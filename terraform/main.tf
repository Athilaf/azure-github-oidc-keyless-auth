resource "azuread_application" "github_actions" {
  display_name = var.app_display_name
}

resource "azuread_service_principal" "github_actions" {
  client_id = azuread_application.github_actions.client_id
}

# The trust: only a workflow run on this exact repo + branch, presenting a token issued by
# GitHub's own OIDC provider, may exchange it for an Entra ID access token. This is the control
# that replaces a static client secret -- scope the subject as tightly as the pipeline allows,
# same principle as the trust policy in this portfolio's aws-github-oidc-keyless-auth project.
resource "azuread_application_federated_identity_credential" "github_actions" {
  application_id = azuread_application.github_actions.id
  display_name   = "github-actions-${var.github_branch}"
  description    = "Allows GitHub Actions on ${var.github_org}/${var.github_repo}@${var.github_branch} to authenticate without a stored secret."
  audiences      = ["api://AzureADTokenExchange"]
  issuer         = "https://token.actions.githubusercontent.com"
  subject        = "repo:${var.github_org}/${var.github_repo}:ref:refs/heads/${var.github_branch}"
}

# Least-privilege example: a role assignment scoped to one resource, not Owner/Contributor at
# the subscription level -- the same anti-pattern long-lived static keys tend to accumulate.
resource "azurerm_role_assignment" "github_actions" {
  count                = var.role_scope_id != "" ? 1 : 0
  scope                = var.role_scope_id
  role_definition_name = var.role_definition_name
  principal_id         = azuread_service_principal.github_actions.object_id
}
