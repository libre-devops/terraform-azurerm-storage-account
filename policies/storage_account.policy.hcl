# The secure defaults of this module's storage accounts and blob containers. In an HCP Terraform or
# Terraform Enterprise policy set they check every azurerm_storage_account and azurerm_storage_container in a
# plan, whichever module or resource block it comes from.
policy {
  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = ">= 5.5.0, < 6.0.0"
    }
  }
}

resource_policy "azurerm_storage_account" "https_only" {
  enforcement_level = "advisory"

  enforce {
    condition     = attrs.https_traffic_only_enabled == true
    error_message = "Set https_traffic_only_enabled to true, so that the account refuses plain HTTP."
  }
}

resource_policy "azurerm_storage_account" "shared_keys_off" {
  enforcement_level = "advisory"

  enforce {
    condition     = attrs.shared_access_key_enabled == false
    error_message = "Set shared_access_key_enabled to false, so that only Microsoft Entra ID gives access to the data."
  }
}

resource_policy "azurerm_storage_account" "anonymous_access_off" {
  enforcement_level = "advisory"

  enforce {
    condition     = attrs.allow_nested_items_to_be_public == false
    error_message = "Set allow_nested_items_to_be_public to false, so that no container can be opened to anonymous readers. This does not close a static website."
  }
}

resource_policy "azurerm_storage_account" "cross_tenant_replication_off" {
  enforcement_level = "advisory"

  enforce {
    condition     = attrs.cross_tenant_replication_enabled == false
    error_message = "Set cross_tenant_replication_enabled to false, so that blobs cannot be copied to another tenant by a replication rule."
  }
}

resource_policy "azurerm_storage_account" "infrastructure_encryption_on" {
  enforcement_level = "advisory"

  # The two old kinds cannot have it.
  filter = attrs.account_kind != "Storage" && attrs.account_kind != "BlobStorage"

  enforce {
    condition     = attrs.infrastructure_encryption_enabled == true
    error_message = "Set infrastructure_encryption_enabled to true, so that data is encrypted twice at rest. Ignore this for an account already in use, because changing it replaces the account."
  }
}

resource_policy "azurerm_storage_account" "network_denied_by_default" {
  enforcement_level = "advisory"

  locals {
    public_access_off = attrs.public_network_access == "Disabled" || attrs.public_network_access == "SecuredByPerimeter"
    # Azure fills in network_rules when it is left out, so a new account without it is judged after the apply.
    denied_by_rules = core::anytrue([for rules in attrs.network_rules : rules.default_action == "Deny"])
  }

  enforce {
    condition     = core::anytrue([local.public_access_off, local.denied_by_rules])
    error_message = "Set default_action to Deny in network_rules, or set public_network_access to Disabled or SecuredByPerimeter (public_network_access_enabled = false or secured_by_perimeter = true in the Libre DevOps module). Ignore this if an azurerm_storage_account_network_rules resource holds the account's rules."
  }
}

resource_policy "azurerm_storage_container" "container_is_private" {
  enforcement_level = "advisory"

  enforce {
    condition     = attrs.container_access_type == "private"
    error_message = "Set container_access_type to private, so that anonymous requests cannot read its blobs."
  }
}
