policytest {
  targets = ["storage_account.policy.hcl"]
}

# What the module builds when only the required inputs are given.
resource "azurerm_storage_account" "module_defaults" {
  attrs = {
    account_kind                      = "StorageV2"
    https_traffic_only_enabled        = true
    shared_access_key_enabled         = false
    allow_nested_items_to_be_public   = false
    cross_tenant_replication_enabled  = false
    infrastructure_encryption_enabled = true
    public_network_access             = "Enabled"
    network_rules                     = [{ default_action = "Deny" }]
  }
}

# Public network access off needs no network rules.
resource "azurerm_storage_account" "public_access_disabled" {
  attrs = {
    account_kind                      = "StorageV2"
    https_traffic_only_enabled        = true
    shared_access_key_enabled         = false
    allow_nested_items_to_be_public   = false
    cross_tenant_replication_enabled  = false
    infrastructure_encryption_enabled = true
    public_network_access             = "Disabled"
    network_rules                     = []
  }
}

# Nor does an account in a network security perimeter.
resource "azurerm_storage_account" "secured_by_perimeter" {
  attrs = {
    account_kind                      = "StorageV2"
    https_traffic_only_enabled        = true
    shared_access_key_enabled         = false
    allow_nested_items_to_be_public   = false
    cross_tenant_replication_enabled  = false
    infrastructure_encryption_enabled = true
    public_network_access             = "SecuredByPerimeter"
    network_rules                     = []
  }
}

resource "azurerm_storage_account" "http_allowed" {
  expect_failure = true
  attrs = {
    account_kind                      = "StorageV2"
    https_traffic_only_enabled        = false
    shared_access_key_enabled         = false
    allow_nested_items_to_be_public   = false
    cross_tenant_replication_enabled  = false
    infrastructure_encryption_enabled = true
    public_network_access             = "Enabled"
    network_rules                     = [{ default_action = "Deny" }]
  }
}

resource "azurerm_storage_account" "shared_keys_on" {
  expect_failure = true
  attrs = {
    account_kind                      = "StorageV2"
    https_traffic_only_enabled        = true
    shared_access_key_enabled         = true
    allow_nested_items_to_be_public   = false
    cross_tenant_replication_enabled  = false
    infrastructure_encryption_enabled = true
    public_network_access             = "Enabled"
    network_rules                     = [{ default_action = "Deny" }]
  }
}

resource "azurerm_storage_account" "anonymous_access_allowed" {
  expect_failure = true
  attrs = {
    account_kind                      = "StorageV2"
    https_traffic_only_enabled        = true
    shared_access_key_enabled         = false
    allow_nested_items_to_be_public   = true
    cross_tenant_replication_enabled  = false
    infrastructure_encryption_enabled = true
    public_network_access             = "Enabled"
    network_rules                     = [{ default_action = "Deny" }]
  }
}

resource "azurerm_storage_account" "cross_tenant_replication_on" {
  expect_failure = true
  attrs = {
    account_kind                      = "StorageV2"
    https_traffic_only_enabled        = true
    shared_access_key_enabled         = false
    allow_nested_items_to_be_public   = false
    cross_tenant_replication_enabled  = true
    infrastructure_encryption_enabled = true
    public_network_access             = "Enabled"
    network_rules                     = [{ default_action = "Deny" }]
  }
}

resource "azurerm_storage_account" "infrastructure_encryption_off" {
  expect_failure = true
  attrs = {
    account_kind                      = "StorageV2"
    https_traffic_only_enabled        = true
    shared_access_key_enabled         = false
    allow_nested_items_to_be_public   = false
    cross_tenant_replication_enabled  = false
    infrastructure_encryption_enabled = false
    public_network_access             = "Enabled"
    network_rules                     = [{ default_action = "Deny" }]
  }
}

# This kind cannot have infrastructure encryption.
resource "azurerm_storage_account" "blob_storage_kind" {
  attrs = {
    account_kind                      = "BlobStorage"
    https_traffic_only_enabled        = true
    shared_access_key_enabled         = false
    allow_nested_items_to_be_public   = false
    cross_tenant_replication_enabled  = false
    infrastructure_encryption_enabled = false
    public_network_access             = "Enabled"
    network_rules                     = [{ default_action = "Deny" }]
  }
}

resource "azurerm_storage_account" "open_to_every_network" {
  expect_failure = true
  attrs = {
    account_kind                      = "StorageV2"
    https_traffic_only_enabled        = true
    shared_access_key_enabled         = false
    allow_nested_items_to_be_public   = false
    cross_tenant_replication_enabled  = false
    infrastructure_encryption_enabled = true
    public_network_access             = "Enabled"
    network_rules                     = [{ default_action = "Allow" }]
  }
}

resource "azurerm_storage_account" "no_network_rules" {
  expect_failure = true
  attrs = {
    account_kind                      = "StorageV2"
    https_traffic_only_enabled        = true
    shared_access_key_enabled         = false
    allow_nested_items_to_be_public   = false
    cross_tenant_replication_enabled  = false
    infrastructure_encryption_enabled = true
    public_network_access             = "Enabled"
    network_rules                     = []
  }
}

resource "azurerm_storage_container" "private" {
  attrs = {
    container_access_type = "private"
  }
}

resource "azurerm_storage_container" "public_blobs" {
  expect_failure = true
  attrs = {
    container_access_type = "blob"
  }
}

resource "azurerm_storage_container" "public_container" {
  expect_failure = true
  attrs = {
    container_access_type = "container"
  }
}
