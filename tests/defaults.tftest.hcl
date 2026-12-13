# Plan-time tests for the module. The azurerm provider is mocked, so no credentials, no
# features block, and no cloud calls are needed:
#   terraform init -backend=false && terraform test

mock_provider "azurerm" {}

variables {
  resource_group_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-ldo-uks-tst-001"
  location          = "uksouth"

  storage_accounts = {
    "stldoukstst001" = {}
  }
}

run "creates_account_with_secure_defaults" {
  command = plan

  assert {
    condition     = azurerm_storage_account.this["stldoukstst001"].min_tls_version == "TLS1_2" && azurerm_storage_account.this["stldoukstst001"].https_traffic_only_enabled == true
    error_message = "Accounts should default to TLS1_2 and HTTPS-only."
  }

  assert {
    condition     = azurerm_storage_account.this["stldoukstst001"].infrastructure_encryption_enabled == true && azurerm_storage_account.this["stldoukstst001"].allow_nested_items_to_be_public == false
    error_message = "Infrastructure encryption should default on and anonymous nested access off."
  }

  assert {
    condition     = one(azurerm_storage_account.this["stldoukstst001"].network_rules).default_action == "Deny"
    error_message = "The default network rule set should deny by default."
  }

  assert {
    condition     = output.resource_group_name == "rg-ldo-uks-tst-001"
    error_message = "resource_group_name should be parsed from resource_group_id."
  }
}

run "manage_network_rules_false_omits_inline_block" {
  command = plan

  variables {
    storage_accounts = {
      "stldoukstst001" = {
        manage_network_rules = false
      }
    }
  }

  assert {
    condition     = length(azurerm_storage_account.this["stldoukstst001"].network_rules) == 0
    error_message = "manage_network_rules = false should omit the inline network_rules block, leaving the firewall to the storage-account-network-rules module."
  }
}

run "creates_blob_props_encryption_scope_and_management_policy" {
  command = plan

  variables {
    storage_accounts = {
      "stldoukstst002" = {
        account_replication_type = "GRS"
        blob_properties = {
          versioning_enabled      = true
          delete_retention_policy = { days = 7 }
          cors_rules = [{
            allowed_headers    = ["*"]
            allowed_methods    = ["GET"]
            allowed_origins    = ["https://example.com"]
            exposed_headers    = ["*"]
            max_age_in_seconds = 3600
          }]
        }
        encryption_scopes = {
          "microsoftmanaged" = { source = "Microsoft.Storage" }
        }
        management_policy = {
          rules = [{
            name    = "tier-and-expire"
            filters = { blob_types = ["blockBlob"], prefix_match = ["logs/"] }
            actions = {
              base_blob = {
                tier_to_cool_after_days_since_modification_greater_than = 30
                delete_after_days_since_modification_greater_than       = 365
              }
            }
          }]
        }
      }
    }
  }

  assert {
    condition     = length(azurerm_storage_encryption_scope.this) == 1 && length(azurerm_storage_management_policy.this) == 1
    error_message = "One encryption scope and one management policy should be created."
  }

  assert {
    condition     = length(one(azurerm_storage_account.this["stldoukstst002"].blob_properties).cors_rule) == 1
    error_message = "The blob CORS rule should be created."
  }
}

run "rejects_invalid_replication" {
  command = plan

  variables {
    storage_accounts = { "stbad" = { account_replication_type = "MEGA" } }
  }

  expect_failures = [var.storage_accounts]
}

run "rejects_invalid_tls" {
  command = plan

  variables {
    storage_accounts = { "stbad" = { min_tls_version = "TLS1_3" } }
  }

  expect_failures = [var.storage_accounts]
}

# azurerm 5 no longer accepts TLS1_0 or TLS1_1, so the module rejects them before the provider does.
run "rejects_tls_versions_azurerm_5_removed" {
  command = plan

  variables {
    storage_accounts = { "stbad" = { min_tls_version = "TLS1_1" } }
  }

  expect_failures = [var.storage_accounts]
}

# azurerm 5 removed customer_managed_key.managed_hsm_key_id in favour of key_vault_key_id. The key
# is still declared so that a 4.x value fails the plan rather than being dropped without a word.
run "rejects_the_4x_managed_hsm_key_id" {
  command = plan

  variables {
    storage_accounts = {
      "stbad" = {
        identity = { type = "UserAssigned", identity_ids = ["/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg/providers/Microsoft.ManagedIdentity/userAssignedIdentities/id-ldo-uks-tst-001"] }
        customer_managed_key = {
          user_assigned_identity_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg/providers/Microsoft.ManagedIdentity/userAssignedIdentities/id-ldo-uks-tst-001"
          managed_hsm_key_id        = "https://hsm-ldo-uks-tst-001.managedhsm.azure.net/keys/cmk"
        }
      }
    }
  }

  expect_failures = [var.storage_accounts]
}

run "customer_managed_key_reaches_account" {
  command = plan

  variables {
    storage_accounts = {
      "stldoukstst003" = {
        identity = { type = "UserAssigned", identity_ids = ["/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg/providers/Microsoft.ManagedIdentity/userAssignedIdentities/id-ldo-uks-tst-001"] }
        customer_managed_key = {
          user_assigned_identity_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg/providers/Microsoft.ManagedIdentity/userAssignedIdentities/id-ldo-uks-tst-001"
          key_vault_key_id          = "https://kv-ldo-uks-tst-001.vault.azure.net/keys/cmk"
        }
      }
    }
  }

  assert {
    condition     = one(azurerm_storage_account.this["stldoukstst003"].customer_managed_key).key_vault_key_id == "https://kv-ldo-uks-tst-001.vault.azure.net/keys/cmk"
    error_message = "customer_managed_key.key_vault_key_id should reach the account."
  }
}
