data "azuread_client_config" "current" {}

output "client_id" {
  description = "Application (client) ID -- AZURE_CLIENT_ID in the GitHub Actions workflow."
  value       = azuread_application.github_actions.client_id
}

output "tenant_id" {
  description = "Entra ID tenant ID -- AZURE_TENANT_ID in the GitHub Actions workflow."
  value       = data.azuread_client_config.current.tenant_id
}

output "service_principal_object_id" {
  description = "Object ID of the service principal, useful for additional role assignments outside this module."
  value       = azuread_service_principal.github_actions.object_id
}
