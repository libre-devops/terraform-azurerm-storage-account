provider "azurerm" {
  features {}

  # azurerm 5 registers no resource providers by default, so name the ones this example needs.
  resource_providers_to_register = [
    "Microsoft.Insights",
    "Microsoft.OperationalInsights",
    "Microsoft.Storage",
  ]

  storage_use_azuread = true
  use_oidc            = true
}
