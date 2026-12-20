output "container_ids" {
  description = "Map of \"<account>/<container>\" to the container's resource id."
  value       = { for k, c in azurerm_storage_container.this : k => c.id }
}

output "containers" {
  description = "Map of \"<account>/<container>\" to { id, name, storage_account_id }, for passing a container where its account is needed too."
  value = { for k, c in azurerm_storage_container.this : k => {
    id                 = c.id
    name               = c.name
    storage_account_id = c.storage_account_id
  } }
}

output "encryption_scope_ids" {
  description = "Map of \"<account>|<scope>\" to the encryption scope id."
  value       = { for k, s in azurerm_storage_encryption_scope.this : k => s.id }
}

output "identity_principal_ids" {
  description = "Map of account name to the principal id of its system-assigned identity, which every account has unless identity sets type None or UserAssigned alone."
  value       = { for k, s in azurerm_storage_account.this : k => try(s.identity[0].principal_id, null) }
}

output "ids" {
  description = "Map of storage account name to its resource id."
  value       = { for k, s in azurerm_storage_account.this : k => s.id }
}

output "ids_zipmap" {
  description = "Map of storage account name to a { name, id } object, for passing where both are needed together."
  value       = { for k, s in azurerm_storage_account.this : k => { name = s.name, id = s.id } }
}

output "management_policy_ids" {
  description = "Map of account name to its management (lifecycle) policy id."
  value       = { for k, p in azurerm_storage_management_policy.this : k => p.id }
}

output "names" {
  description = "The storage account names."
  value       = keys(azurerm_storage_account.this)
}

output "primary_access_keys" {
  description = "Map of account name to its primary access key. With shared_access_key_enabled = false (the default) Azure refuses requests signed with it."
  value       = { for k, s in azurerm_storage_account.this : k => s.primary_access_key }
  sensitive   = true
}

output "primary_blob_endpoints" {
  description = "Map of account name to its primary blob endpoint."
  value       = { for k, s in azurerm_storage_account.this : k => s.primary_blob_endpoint }
}

output "primary_connection_strings" {
  description = "Map of account name to its primary connection string, which carries the primary access key. With shared_access_key_enabled = false (the default) Azure refuses it."
  value       = { for k, s in azurerm_storage_account.this : k => s.primary_connection_string }
  sensitive   = true
}

output "primary_web_endpoints" {
  description = "Map of account name to its primary static-website endpoint."
  value       = { for k, s in azurerm_storage_account.this : k => s.primary_web_endpoint }
}

output "resource_group_name" {
  description = "Resource group name parsed from resource_group_id."
  value       = local.resource_group_name
}

output "secondary_access_keys" {
  description = "Map of account name to its secondary access key. With shared_access_key_enabled = false (the default) Azure refuses requests signed with it."
  value       = { for k, s in azurerm_storage_account.this : k => s.secondary_access_key }
  sensitive   = true
}

output "storage_accounts" {
  description = "Map of account name to key attributes (id, name, tier, replication, kind, and blob/dfs/web endpoints)."
  value = { for k, s in azurerm_storage_account.this : k => {
    id                       = s.id
    name                     = s.name
    account_tier             = s.account_tier
    account_replication_type = s.account_replication_type
    account_kind             = s.account_kind
    primary_blob_endpoint    = s.primary_blob_endpoint
    primary_dfs_endpoint     = s.primary_dfs_endpoint
    primary_web_endpoint     = s.primary_web_endpoint
    primary_location         = s.primary_location
  } }
}

output "subscription_id" {
  description = "Subscription id parsed from resource_group_id."
  value       = local.rg.subscription_id
}

output "table_ids" {
  description = "Map of \"<account>/<table>\" to the table's resource id."
  value       = { for k, t in azapi_resource.table : k => t.id }
}

output "tables" {
  description = "Map of \"<account>/<table>\" to { id, name, storage_account_id }, for passing a table where its account is needed too."
  value = { for k, t in azapi_resource.table : k => {
    id                 = t.id
    name               = t.name
    storage_account_id = azurerm_storage_account.this[local.tables[k].account_name].id
  } }
}

output "tags" {
  description = "The tags applied to the storage accounts."
  value       = var.tags
}
