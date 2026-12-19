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

# Shared keys are off unless the caller opts in, and the portal defaults to Microsoft Entra ID.
run "shared_keys_default_off_and_oauth_on" {
  command = plan

  assert {
    condition     = azurerm_storage_account.this["stldoukstst001"].shared_access_key_enabled == false
    error_message = "Shared key access should default off."
  }

  assert {
    condition     = azurerm_storage_account.this["stldoukstst001"].default_to_oauth_authentication == true
    error_message = "default_to_oauth_authentication should default on."
  }
}

# The opt-in for something that only takes a key or connection string, such as an azurerm Logic App
# Standard's content share. One account opting in leaves the other on the default.
run "shared_keys_opt_in_is_per_account" {
  command = plan

  variables {
    storage_accounts = {
      "stldoukstst001" = {
        shared_access_key_enabled       = true
        default_to_oauth_authentication = false
      }
      "stldoukstst002" = {}
    }
  }

  assert {
    condition     = azurerm_storage_account.this["stldoukstst001"].shared_access_key_enabled == true && azurerm_storage_account.this["stldoukstst001"].default_to_oauth_authentication == false
    error_message = "shared_access_key_enabled = true and default_to_oauth_authentication = false should reach the account that sets them."
  }

  assert {
    condition     = azurerm_storage_account.this["stldoukstst002"].shared_access_key_enabled == false && azurerm_storage_account.this["stldoukstst002"].default_to_oauth_authentication == true
    error_message = "An account that does not opt in should keep shared keys off and OAuth on."
  }
}

# A network security perimeter allows only managed identity requests between the resources in it, so
# every account gets a system-assigned identity unless the caller says otherwise.
run "identity_defaults_to_system_assigned" {
  command = plan

  assert {
    condition     = one(azurerm_storage_account.this["stldoukstst001"].identity).type == "SystemAssigned"
    error_message = "An account without identity should get a system-assigned identity."
  }

  assert {
    condition     = length(one(azurerm_storage_account.this["stldoukstst001"].identity).identity_ids) == 0
    error_message = "The default system-assigned identity should carry no identity_ids."
  }
}

run "identity_none_omits_the_identity_block" {
  command = plan

  variables {
    storage_accounts = {
      "stldoukstst001" = {
        identity = { type = "None" }
      }
    }
  }

  assert {
    condition     = length(azurerm_storage_account.this["stldoukstst001"].identity) == 0
    error_message = "identity = { type = \"None\" } should omit the identity block."
  }
}

run "user_assigned_identity_passes_through" {
  command = plan

  variables {
    storage_accounts = {
      "stldoukstst001" = {
        identity = { type = "UserAssigned", identity_ids = ["/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg/providers/Microsoft.ManagedIdentity/userAssignedIdentities/id-ldo-uks-tst-001"] }
      }
    }
  }

  assert {
    condition     = one(azurerm_storage_account.this["stldoukstst001"].identity).type == "UserAssigned"
    error_message = "A caller's UserAssigned type should reach the account unchanged."
  }

  assert {
    condition     = one(azurerm_storage_account.this["stldoukstst001"].identity).identity_ids == toset(["/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg/providers/Microsoft.ManagedIdentity/userAssignedIdentities/id-ldo-uks-tst-001"])
    error_message = "A caller's identity_ids should reach the account unchanged."
  }
}

run "system_and_user_assigned_identity_passes_through" {
  command = plan

  variables {
    storage_accounts = {
      "stldoukstst001" = {
        identity = { type = "SystemAssigned, UserAssigned", identity_ids = ["/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg/providers/Microsoft.ManagedIdentity/userAssignedIdentities/id-ldo-uks-tst-001"] }
      }
    }
  }

  assert {
    condition     = one(azurerm_storage_account.this["stldoukstst001"].identity).type == "SystemAssigned, UserAssigned" && length(one(azurerm_storage_account.this["stldoukstst001"].identity).identity_ids) == 1
    error_message = "A caller's \"SystemAssigned, UserAssigned\" identity should reach the account unchanged."
  }
}

# On apply (mocked), an account with the default identity has a principal id and one with None has none.
# The accounts stay in state for the runs below, which check the ids' shape, so they get real-shaped ids.
run "identity_principal_ids_follow_the_identity" {
  command = apply

  variables {
    storage_accounts = {
      "stldoukstst001" = {}
      "stldoukstst002" = { identity = { type = "None" } }
    }
  }

  override_resource {
    target = azurerm_storage_account.this["stldoukstst001"]
    values = { id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-ldo-uks-tst-001/providers/Microsoft.Storage/storageAccounts/stldoukstst001" }
  }

  override_resource {
    target = azurerm_storage_account.this["stldoukstst002"]
    values = { id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-ldo-uks-tst-001/providers/Microsoft.Storage/storageAccounts/stldoukstst002" }
  }

  assert {
    condition     = output.identity_principal_ids["stldoukstst001"] != null && output.identity_principal_ids["stldoukstst002"] == null
    error_message = "identity_principal_ids should carry the system-assigned principal id, and null for an account with identity type None."
  }
}

run "rejects_an_unknown_identity_type" {
  command = plan

  variables {
    storage_accounts = { "stbad" = { identity = { type = "Systemassigned" } } }
  }

  expect_failures = [var.storage_accounts]
}

run "rejects_identity_ids_with_identity_type_none" {
  command = plan

  variables {
    storage_accounts = {
      "stbad" = {
        identity = { type = "None", identity_ids = ["/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg/providers/Microsoft.ManagedIdentity/userAssignedIdentities/id-ldo-uks-tst-001"] }
      }
    }
  }

  expect_failures = [var.storage_accounts]
}

run "rejects_user_assigned_identity_without_identity_ids" {
  command = plan

  variables {
    storage_accounts = { "stbad" = { identity = { type = "UserAssigned" } } }
  }

  expect_failures = [var.storage_accounts]
}

# The provider refuses a customer-managed key at apply without a user-assigned identity, and an unset
# identity now gives SystemAssigned alone.
run "rejects_a_customer_managed_key_without_a_user_assigned_identity" {
  command = plan

  variables {
    storage_accounts = {
      "stbad" = {
        customer_managed_key = {
          user_assigned_identity_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg/providers/Microsoft.ManagedIdentity/userAssignedIdentities/id-ldo-uks-tst-001"
          key_vault_key_id          = "https://kv-ldo-uks-tst-001.vault.azure.net/keys/cmk"
        }
      }
    }
  }

  expect_failures = [var.storage_accounts]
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

# Containers are keyed "<account>/<container>", private by default, and created on the account by id
# (the management plane form, which needs no network path to the account).
run "creates_containers_keyed_by_account_and_name" {
  command = plan

  variables {
    storage_accounts = {
      "stldoukstst004" = {
        public_network_access_enabled = false
        containers = {
          "deployments" = {}
          "logs-archive" = {
            metadata = { purpose = "archive" }
          }
        }
      }
      "stldoukstst005" = {
        containers = {
          "deployments" = {}
        }
      }
    }
  }

  assert {
    condition     = length(azurerm_storage_container.this) == 3
    error_message = "Three containers should be planned across the two accounts."
  }

  assert {
    condition     = toset(keys(output.container_ids)) == toset(["stldoukstst004/deployments", "stldoukstst004/logs-archive", "stldoukstst005/deployments"])
    error_message = "container_ids should be keyed \"<account>/<container>\", so the same container name on two accounts does not clash."
  }

  assert {
    condition     = toset(keys(output.containers)) == toset(keys(output.container_ids))
    error_message = "containers and container_ids should carry the same keys."
  }

  assert {
    condition     = azurerm_storage_container.this["stldoukstst004/deployments"].container_access_type == "private" && azurerm_storage_container.this["stldoukstst004/deployments"].name == "deployments"
    error_message = "A container should default to private access and take its name from its key."
  }

  assert {
    condition     = azurerm_storage_container.this["stldoukstst004/logs-archive"].metadata == tomap({ purpose = "archive" })
    error_message = "Container metadata should reach the container."
  }

  assert {
    condition     = output.containers["stldoukstst005/deployments"].name == "deployments"
    error_message = "The containers output should carry the container name."
  }
}

# On apply (mocked), each container sits on its own account's id, and the outputs carry it. The
# provider checks storage_account_id's shape, so the mocked accounts get real-shaped ids.
run "containers_sit_on_their_account" {
  command = apply

  variables {
    storage_accounts = {
      "stldoukstst004" = { containers = { "deployments" = {} } }
      "stldoukstst005" = { containers = { "deployments" = {} } }
    }
  }

  override_resource {
    target = azurerm_storage_account.this["stldoukstst004"]
    values = { id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-ldo-uks-tst-001/providers/Microsoft.Storage/storageAccounts/stldoukstst004" }
  }

  override_resource {
    target = azurerm_storage_account.this["stldoukstst005"]
    values = { id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-ldo-uks-tst-001/providers/Microsoft.Storage/storageAccounts/stldoukstst005" }
  }

  assert {
    condition     = azurerm_storage_container.this["stldoukstst004/deployments"].storage_account_id == azurerm_storage_account.this["stldoukstst004"].id
    error_message = "A container should be created on its own account, by id."
  }

  assert {
    condition     = output.containers["stldoukstst005/deployments"].storage_account_id == output.ids["stldoukstst005"]
    error_message = "The containers output should carry the account id the container sits on."
  }

  assert {
    condition     = output.container_ids["stldoukstst004/deployments"] == azurerm_storage_container.this["stldoukstst004/deployments"].id && output.containers["stldoukstst004/deployments"].id == output.container_ids["stldoukstst004/deployments"]
    error_message = "container_ids and containers should carry the container's id."
  }
}

run "container_takes_an_encryption_scope_from_the_same_account" {
  command = plan

  variables {
    storage_accounts = {
      "stldoukstst006" = {
        encryption_scopes = {
          "microsoftmanaged" = { source = "Microsoft.Storage" }
        }
        containers = {
          "sealed" = {
            default_encryption_scope          = "microsoftmanaged"
            encryption_scope_override_enabled = false
          }
        }
      }
    }
  }

  assert {
    condition     = azurerm_storage_container.this["stldoukstst006/sealed"].default_encryption_scope == "microsoftmanaged" && azurerm_storage_container.this["stldoukstst006/sealed"].encryption_scope_override_enabled == false
    error_message = "default_encryption_scope and encryption_scope_override_enabled should reach the container."
  }
}

run "accepts_the_root_and_web_containers" {
  command = plan

  variables {
    storage_accounts = {
      "stldoukstst007" = { containers = { "$root" = {}, "$web" = {} } }
    }
  }

  assert {
    condition     = length(azurerm_storage_container.this) == 2
    error_message = "$root and $web are valid container names."
  }
}

run "accepts_a_public_container_on_an_account_that_allows_it" {
  command = plan

  variables {
    storage_accounts = {
      "stldoukstst008" = {
        allow_nested_items_to_be_public = true
        containers                      = { "public-assets" = { container_access_type = "blob" } }
      }
    }
  }

  assert {
    condition     = azurerm_storage_container.this["stldoukstst008/public-assets"].container_access_type == "blob"
    error_message = "A blob container should be allowed when the account allows nested items to be public."
  }
}

run "rejects_an_uppercase_container_name" {
  command = plan

  variables {
    storage_accounts = { "stbad" = { containers = { "Deployments" = {} } } }
  }

  expect_failures = [var.storage_accounts]
}

run "rejects_a_short_container_name" {
  command = plan

  variables {
    storage_accounts = { "stbad" = { containers = { "ab" = {} } } }
  }

  expect_failures = [var.storage_accounts]
}

# The provider accepts both of these; Azure refuses them at apply.
run "rejects_consecutive_hyphens_in_a_container_name" {
  command = plan

  variables {
    storage_accounts = { "stbad" = { containers = { "app--deployments" = {} } } }
  }

  expect_failures = [var.storage_accounts]
}

run "rejects_a_trailing_hyphen_in_a_container_name" {
  command = plan

  variables {
    storage_accounts = { "stbad" = { containers = { "deployments-" = {} } } }
  }

  expect_failures = [var.storage_accounts]
}

run "rejects_an_unknown_container_access_type" {
  command = plan

  variables {
    storage_accounts = {
      "stbad" = {
        allow_nested_items_to_be_public = true
        containers                      = { "deployments" = { container_access_type = "public" } }
      }
    }
  }

  expect_failures = [var.storage_accounts]
}

run "rejects_a_public_container_on_a_private_account" {
  command = plan

  variables {
    storage_accounts = { "stbad" = { containers = { "deployments" = { container_access_type = "container" } } } }
  }

  expect_failures = [var.storage_accounts]
}

run "rejects_a_scope_override_without_a_scope" {
  command = plan

  variables {
    storage_accounts = { "stbad" = { containers = { "deployments" = { encryption_scope_override_enabled = true } } } }
  }

  expect_failures = [var.storage_accounts]
}

run "perimeter_overrides_only_the_selected_account" {
  command = plan
  variables {
    storage_accounts = {
      "stldoukstst001" = {}
      "stldoukstst002" = { public_network_access_enabled = false }
      "stldoukstst003" = { secured_by_perimeter = true }
      "stldoukstst004" = { secured_by_perimeter = true, public_network_access_enabled = false }
    }
  }
  assert {
    condition = (
      azurerm_storage_account.this["stldoukstst001"].public_network_access == "Enabled" &&
      azurerm_storage_account.this["stldoukstst002"].public_network_access == "Disabled" &&
      azurerm_storage_account.this["stldoukstst003"].public_network_access == "SecuredByPerimeter" &&
      azurerm_storage_account.this["stldoukstst004"].public_network_access == "SecuredByPerimeter"
    )
    error_message = "Only explicitly selected accounts should use SecuredByPerimeter."
  }
}
