locals {
  rg                  = provider::azurerm::parse_resource_id(var.resource_group_id)
  resource_group_name = local.rg.resource_group_name

  # The identity block per account: unset means SystemAssigned, type "None" means no block, and any
  # other identity passes through as given. A network security perimeter allows only managed identity
  # requests between the resources in it, so an account needs an identity to take part.
  identities = {
    for sa_name, sa in var.storage_accounts : sa_name => (
      sa.identity == null ? { type = "SystemAssigned", identity_ids = tolist([]) } :
      sa.identity.type == "None" ? null : sa.identity
    )
  }

  # Flatten per-account encryption scopes to one map keyed "<account>|<scope>".
  encryption_scopes = merge([
    for sa_name, sa in var.storage_accounts : {
      for scope_name, scope in sa.encryption_scopes : "${sa_name}|${scope_name}" => {
        account_name                       = sa_name
        name                               = scope_name
        source                             = scope.source
        key_vault_key_id                   = scope.key_vault_key_id
        infrastructure_encryption_required = scope.infrastructure_encryption_required
      }
    }
  ]...)

  # Flatten per-account containers to one map keyed "<account>/<container>", the key the containers
  # and container_ids outputs use.
  containers = merge([
    for sa_name, sa in var.storage_accounts : {
      for c_name, c in sa.containers : "${sa_name}/${c_name}" => merge(c, {
        account_name = sa_name
        name         = c_name
      })
    }
  ]...)

  # Flatten per-account tables to one map keyed "<account>/<table>", the key the tables and table_ids
  # outputs use.
  tables = merge([
    for sa_name, sa in var.storage_accounts : {
      for t_name, t in sa.tables : "${sa_name}/${t_name}" => merge(t, {
        account_name = sa_name
        name         = t_name
      })
    }
  ]...)

  # Accounts that declare a management (lifecycle) policy, keyed by account name.
  management_policies = {
    for sa_name, sa in var.storage_accounts : sa_name => sa.management_policy if sa.management_policy != null
  }
}
