variable "location" {
  description = "Azure region for the storage accounts."
  type        = string
}

variable "resource_group_id" {
  description = "Resource id of the resource group to create the storage accounts in. The name and subscription are parsed from it (pass the rg module's ids output)."
  type        = string

  validation {
    condition     = try(provider::azurerm::parse_resource_id(var.resource_group_id).resource_type, "") == "resourceGroups"
    error_message = "resource_group_id must be a resource group id of the form /subscriptions/<sub>/resourceGroups/<name>."
  }
}

variable "schema_validation_enabled" {
  description = <<-EOT
    Validate each table against the schema embedded in the azapi provider at plan. That schema knows
    only the api-versions the installed azapi release shipped with, and azapi refuses any other. To set
    table_api_version to a version newer than your azapi knows, upgrade azapi or set this to false, and
    ARM checks the request on the PUT instead. The azurerm resources in this module are not affected.
  EOT
  type        = bool
  default     = true
  nullable    = false
}

variable "storage_accounts" {
  description = <<-EOT
    Storage accounts to create, keyed by account name. Exhaustive azurerm_storage_account surface plus
    optional per-account encryption_scopes, containers, tables and a management_policy (lifecycle
    rules).

    Secure defaults: min_tls_version TLS1_2, HTTPS only, infrastructure encryption on, anonymous nested
    (blob) access off, cross-tenant replication off, shared key access off with Microsoft Entra ID as the
    portal's default authorisation, and a deny-by-default network_rules set with Azure services allowed
    to bypass (so the public endpoint is reachable only from allow-listed IPs/subnets; add ip_rules /
    virtual_network_subnet_ids or a private endpoint, or set public_network_access_enabled = false, for
    tighter isolation). Ship logs via the diagnostic-settings module rather than legacy storage
    analytics logging.

    SHARED KEYS: shared_access_key_enabled defaults to false, so Azure refuses every request signed
    with an account key: connection strings, account SAS and service SAS. Requests authorised by
    Microsoft Entra ID (RBAC data roles, and user delegation SAS for blobs) still work. Azure Files
    access without Entra ID role assignments fails, so Learn suggests a separate account for such
    workloads. Turning keys on is a deliberate opt-in: set shared_access_key_enabled = true on an
    account that serves something which only takes a key or connection string (for example the
    content share of a Logic App Standard or Functions app built with azurerm).
    default_to_oauth_authentication defaults to true, so the portal uses Entra ID for data access;
    set it false to go back to keys in the portal. This module makes only management-plane calls, so
    it works with keys off without any provider setting, but other azurerm data-plane resources on a
    keys-off account (azurerm_storage_blob, azurerm_storage_account_queue_properties,
    azurerm_storage_account_static_website, and the like) need storage_use_azuread = true in the
    provider block and an Entra data role for whatever runs Terraform. The access key outputs are
    still filled (Azure still holds the keys), but with keys off a key does not authorise anything.

    To manage the firewall OUTSIDE this module (with the storage-account-network-rules module or a raw
    azurerm_storage_account_network_rules resource), set manage_network_rules = false: the inline
    network_rules block is then omitted entirely, since Azure allows only one rule set per account and
    an inline block would fight the standalone resource with perpetual diffs. Note that an explicit
    network_rules = null does NOT do this (Terraform replaces a null optional attribute with its
    default, so the deny-by-default block would still be rendered).

    identity is system-assigned by default: a network security perimeter allows only managed identity
    requests between the resources in it, so an account needs one to take part. Set identity to use
    user-assigned identities (type UserAssigned or "SystemAssigned, UserAssigned" with identity_ids),
    or identity = { type = "None" } for no identity.

    customer_managed_key reads the key with the user-assigned identity user_assigned_identity_id, so it
    needs identity with type UserAssigned or "SystemAssigned, UserAssigned" listing that identity in
    identity_ids; the default system-assigned identity is not enough. customer_managed_key takes the
    key's id as key_vault_key_id, which azurerm 5 requires. The 4.x managed_hsm_key_id is still
    declared only so that a value fails the plan: azurerm 5 removed it in favour of key_vault_key_id.
    min_tls_version takes only TLS1_2, as azurerm 5 no longer accepts TLS1_0 or TLS1_1.

    containers creates blob containers on the account, keyed by container name (3 to 63 lowercase
    letters, digits and single hyphens, starting and ending with a letter or digit, or $root / $web).
    They are created through the management plane (azurerm_storage_container by storage_account_id),
    so whatever runs Terraform needs no network path to the account: they work with public network
    access off, behind a private endpoint, and with shared key access off. container_access_type
    defaults to private; blob or container needs allow_nested_items_to_be_public = true on the account.
    default_encryption_scope may name a scope from encryption_scopes on the same account.

    tables creates tables on the account, keyed by table name (3 to 63 letters and digits, starting with
    a letter, unique within the account without regard to case, and not the reserved name tables).
    They are created through the management plane with azapi, so like containers they work with public
    network access off, behind a private endpoint, with shared key access off and inside a network
    security perimeter. A table takes no arguments: tables = { "ledger" = {} }. Reading and writing
    rows is data-plane work for whatever uses the table (an Entra data role such as Storage Table Data
    Contributor, and a network path to the account).

    NOTE: azurerm 5 removed the inline queue_properties and static_website blocks from
    azurerm_storage_account, and their replacements (azurerm_storage_account_queue_properties /
    azurerm_storage_account_static_website) are data-plane resources that clash with a deny-by-default
    network rule set, so they are intentionally out of scope here; configure them separately when needed.

    Set secured_by_perimeter = true to select SecuredByPerimeter for this account.
    It takes precedence over public_network_access_enabled. Manage the perimeter association
    separately. The default is false.
  EOT
  type = map(object({
    account_tier             = optional(string, "Standard")
    account_replication_type = optional(string, "LRS")
    account_kind             = optional(string, "StorageV2")
    access_tier              = optional(string)

    min_tls_version                   = optional(string, "TLS1_2")
    https_traffic_only_enabled        = optional(bool, true)
    infrastructure_encryption_enabled = optional(bool, true)
    allow_nested_items_to_be_public   = optional(bool, false)
    cross_tenant_replication_enabled  = optional(bool, false)
    public_network_access_enabled     = optional(bool, true)
    secured_by_perimeter              = optional(bool, false)
    shared_access_key_enabled         = optional(bool, false)
    default_to_oauth_authentication   = optional(bool, true)
    allowed_copy_scope                = optional(string)
    is_hns_enabled                    = optional(bool)
    nfsv3_enabled                     = optional(bool)
    sftp_enabled                      = optional(bool)
    large_file_share_enabled          = optional(bool)
    local_user_enabled                = optional(bool)
    queue_encryption_key_type         = optional(string)
    table_encryption_key_type         = optional(string)
    dns_endpoint_type                 = optional(string)
    edge_zone                         = optional(string)
    provisioned_billing_model_version = optional(string)

    # Identity. Unset means SystemAssigned; type "None" means no identity.
    identity = optional(object({
      type         = string
      identity_ids = optional(list(string), [])
    }))

    customer_managed_key = optional(object({
      user_assigned_identity_id = string
      key_vault_key_id          = optional(string)
      # Removed in azurerm 5.0.0. Kept only so that a 4.x value fails loudly: Terraform drops
      # undeclared keys without a word, which would plan the key away.
      managed_hsm_key_id = optional(string)
    }))

    manage_network_rules = optional(bool, true)
    network_rules = optional(object({
      default_action             = optional(string, "Deny")
      bypass                     = optional(set(string), ["AzureServices"])
      ip_rules                   = optional(list(string), [])
      virtual_network_subnet_ids = optional(list(string), [])
      private_link_access = optional(list(object({
        endpoint_resource_id = string
        endpoint_tenant_id   = optional(string)
      })), [])
    }), {})

    blob_properties = optional(object({
      versioning_enabled            = optional(bool)
      change_feed_enabled           = optional(bool)
      change_feed_retention_in_days = optional(number)
      default_service_version       = optional(string)
      last_access_time_enabled      = optional(bool)
      delete_retention_policy = optional(object({
        days                     = optional(number)
        permanent_delete_enabled = optional(bool)
      }))
      container_delete_retention_policy = optional(object({
        days = optional(number)
      }))
      restore_policy = optional(object({
        days = number
      }))
      cors_rules = optional(list(object({
        allowed_headers    = list(string)
        allowed_methods    = list(string)
        allowed_origins    = list(string)
        exposed_headers    = list(string)
        max_age_in_seconds = number
      })), [])
    }))

    share_properties = optional(object({
      retention_policy = optional(object({
        days = optional(number)
      }))
      smb = optional(object({
        versions                        = optional(set(string))
        authentication_types            = optional(set(string))
        kerberos_ticket_encryption_type = optional(set(string))
        channel_encryption_type         = optional(set(string))
        multichannel_enabled            = optional(bool)
      }))
      cors_rules = optional(list(object({
        allowed_headers    = list(string)
        allowed_methods    = list(string)
        allowed_origins    = list(string)
        exposed_headers    = list(string)
        max_age_in_seconds = number
      })), [])
    }))

    azure_files_authentication = optional(object({
      directory_type                 = string
      default_share_level_permission = optional(string)
      active_directory = optional(object({
        domain_name         = string
        domain_guid         = string
        domain_sid          = optional(string)
        forest_name         = optional(string)
        netbios_domain_name = optional(string)
        storage_sid         = optional(string)
      }))
    }))

    routing = optional(object({
      choice                      = optional(string)
      publish_internet_endpoints  = optional(bool)
      publish_microsoft_endpoints = optional(bool)
    }))

    sas_policy = optional(object({
      expiration_period = string
      expiration_action = optional(string)
    }))

    custom_domain = optional(object({
      name          = string
      use_subdomain = optional(bool)
    }))

    immutability_policy = optional(object({
      state                         = string
      period_since_creation_in_days = number
      allow_protected_append_writes = bool
    }))

    encryption_scopes = optional(map(object({
      source                             = string
      key_vault_key_id                   = optional(string)
      infrastructure_encryption_required = optional(bool)
    })), {})

    # Blob containers keyed by container name, created through the management plane.
    containers = optional(map(object({
      container_access_type             = optional(string, "private")
      metadata                          = optional(map(string), {})
      default_encryption_scope          = optional(string)
      encryption_scope_override_enabled = optional(bool)
    })), {})

    # Tables keyed by table name, created through the management plane. A table's only settable ARM
    # property is its stored access policies, which this module does not manage, so the object is
    # empty; arguments can be added to it later without a breaking type change.
    tables = optional(map(object({})), {})

    management_policy = optional(object({
      rules = list(object({
        name    = string
        enabled = optional(bool, true)
        filters = object({
          blob_types   = list(string)
          prefix_match = optional(list(string), [])
          match_blob_index_tags = optional(list(object({
            name      = string
            value     = string
            operation = optional(string, "==")
          })), [])
        })
        actions = object({
          base_blob = optional(object({
            tier_to_cool_after_days_since_modification_greater_than        = optional(number)
            tier_to_cool_after_days_since_last_access_time_greater_than    = optional(number)
            tier_to_cool_after_days_since_creation_greater_than            = optional(number)
            tier_to_cold_after_days_since_modification_greater_than        = optional(number)
            tier_to_cold_after_days_since_last_access_time_greater_than    = optional(number)
            tier_to_cold_after_days_since_creation_greater_than            = optional(number)
            tier_to_archive_after_days_since_modification_greater_than     = optional(number)
            tier_to_archive_after_days_since_last_access_time_greater_than = optional(number)
            tier_to_archive_after_days_since_last_tier_change_greater_than = optional(number)
            tier_to_archive_after_days_since_creation_greater_than         = optional(number)
            delete_after_days_since_modification_greater_than              = optional(number)
            delete_after_days_since_last_access_time_greater_than          = optional(number)
            delete_after_days_since_creation_greater_than                  = optional(number)
            auto_tier_to_hot_from_cool_enabled                             = optional(bool)
          }))
          snapshot = optional(object({
            change_tier_to_cool_after_days_since_creation                  = optional(number)
            change_tier_to_archive_after_days_since_creation               = optional(number)
            tier_to_archive_after_days_since_last_tier_change_greater_than = optional(number)
            tier_to_cold_after_days_since_creation_greater_than            = optional(number)
            delete_after_days_since_creation_greater_than                  = optional(number)
          }))
          version = optional(object({
            change_tier_to_cool_after_days_since_creation                  = optional(number)
            change_tier_to_archive_after_days_since_creation               = optional(number)
            tier_to_archive_after_days_since_last_tier_change_greater_than = optional(number)
            tier_to_cold_after_days_since_creation_greater_than            = optional(number)
            delete_after_days_since_creation                               = optional(number)
          }))
        })
      }))
    }))
  }))
  default = {}

  validation {
    condition     = alltrue([for s in values(var.storage_accounts) : contains(["Standard", "Premium"], s.account_tier)])
    error_message = "Each storage account account_tier must be Standard or Premium."
  }

  validation {
    condition     = alltrue([for s in values(var.storage_accounts) : contains(["LRS", "GRS", "RAGRS", "ZRS", "GZRS", "RAGZRS"], s.account_replication_type)])
    error_message = "Each account_replication_type must be one of LRS, GRS, RAGRS, ZRS, GZRS, RAGZRS."
  }

  validation {
    condition     = alltrue([for s in values(var.storage_accounts) : contains(["TLS1_2"], s.min_tls_version)])
    error_message = "Each min_tls_version must be TLS1_2: azurerm 5 no longer accepts TLS1_0 or TLS1_1."
  }

  validation {
    condition     = alltrue([for s in values(var.storage_accounts) : s.customer_managed_key == null ? true : s.customer_managed_key.managed_hsm_key_id == null])
    error_message = "customer_managed_key.managed_hsm_key_id was removed in azurerm 5: give the managed HSM key's id as customer_managed_key.key_vault_key_id instead."
  }

  validation {
    condition = alltrue([
      for s in values(var.storage_accounts) :
      s.identity == null || contains(["None", "SystemAssigned", "UserAssigned", "SystemAssigned, UserAssigned"], try(s.identity.type, ""))
    ])
    error_message = "identity.type must be None, SystemAssigned, UserAssigned or \"SystemAssigned, UserAssigned\" (leave identity unset for SystemAssigned)."
  }

  # The provider refuses identity_ids without a UserAssigned type, and Azure refuses a UserAssigned
  # type without identity_ids, both at apply, so fail the plan instead.
  validation {
    condition = alltrue([
      for s in values(var.storage_accounts) : s.identity == null ? true : (
        strcontains(s.identity.type, "UserAssigned") ? length(s.identity.identity_ids) > 0 : length(s.identity.identity_ids) == 0
      )
    ])
    error_message = "identity_ids is required for a UserAssigned identity type and not allowed for None or SystemAssigned."
  }

  # The provider refuses a customer-managed key at apply unless the account has a user-assigned
  # identity, so fail the plan instead. An unset identity means SystemAssigned alone.
  validation {
    condition = alltrue([
      for s in values(var.storage_accounts) :
      s.customer_managed_key == null || strcontains(try(s.identity.type, ""), "UserAssigned")
    ])
    error_message = "customer_managed_key needs identity with type UserAssigned or \"SystemAssigned, UserAssigned\", with user_assigned_identity_id in identity_ids. An unset identity gives SystemAssigned alone, which a customer-managed key cannot use."
  }

  validation {
    condition     = alltrue([for s in values(var.storage_accounts) : contains(["Storage", "StorageV2", "BlobStorage", "BlockBlobStorage", "FileStorage"], s.account_kind)])
    error_message = "Each account_kind must be Storage, StorageV2, BlobStorage, BlockBlobStorage, or FileStorage."
  }

  validation {
    condition     = alltrue([for s in values(var.storage_accounts) : s.network_rules == null ? true : contains(["Allow", "Deny"], s.network_rules.default_action)])
    error_message = "network_rules.default_action must be Allow or Deny."
  }

  # Azure's container naming rules, which the provider only partly checks (it accepts consecutive
  # hyphens and a trailing hyphen, which Azure then refuses at apply).
  validation {
    condition = alltrue(flatten([
      for s in values(var.storage_accounts) : [
        for name in keys(s.containers) :
        contains(["$root", "$web"], name) || (length(name) >= 3 && length(name) <= 63 && can(regex("^[a-z0-9](-?[a-z0-9])*$", name)))
      ]
    ]))
    error_message = "Container names must be 3 to 63 lowercase letters, digits and single hyphens, starting and ending with a letter or digit, or $root or $web. Rejected: ${join(", ", flatten([for sa, s in var.storage_accounts : [for name in keys(s.containers) : "${sa}/${name}" if !(contains(["$root", "$web"], name) || (length(name) >= 3 && length(name) <= 63 && can(regex("^[a-z0-9](-?[a-z0-9])*$", name))))]]))}."
  }

  validation {
    condition = alltrue(flatten([
      for s in values(var.storage_accounts) : [
        for c in values(s.containers) : contains(["private", "blob", "container"], c.container_access_type)
      ]
    ]))
    error_message = "Each container_access_type must be private, blob or container."
  }

  # Azure refuses a public container on an account that forbids anonymous access, so fail the plan
  # rather than the apply.
  validation {
    condition = alltrue(flatten([
      for s in values(var.storage_accounts) : [
        for c in values(s.containers) : c.container_access_type == "private" || s.allow_nested_items_to_be_public
      ]
    ]))
    error_message = "A container with container_access_type blob or container needs allow_nested_items_to_be_public = true on its account, which defaults to false. Rejected: ${join(", ", flatten([for sa, s in var.storage_accounts : [for name, c in s.containers : "${sa}/${name}" if c.container_access_type != "private" && !s.allow_nested_items_to_be_public]]))}."
  }

  validation {
    condition = alltrue(flatten([
      for s in values(var.storage_accounts) : [
        for c in values(s.containers) : c.encryption_scope_override_enabled == null || c.default_encryption_scope != null
      ]
    ]))
    error_message = "A container's encryption_scope_override_enabled can only be set together with its default_encryption_scope."
  }

  # Azure's table naming rule, checked here whether or not azapi schema validation is on, plus the
  # reserved name tables, which the pattern allows and Azure refuses.
  validation {
    condition = alltrue(flatten([
      for s in values(var.storage_accounts) : [
        for name in keys(s.tables) : can(regex("^[A-Za-z][A-Za-z0-9]{2,62}$", name)) && lower(name) != "tables"
      ]
    ]))
    error_message = "Table names must be 3 to 63 letters and digits, starting with a letter, and not the reserved name tables. Rejected: ${join(", ", flatten([for sa, s in var.storage_accounts : [for name in keys(s.tables) : "${sa}/${name}" if !(can(regex("^[A-Za-z][A-Za-z0-9]{2,62}$", name)) && lower(name) != "tables")]]))}."
  }

  # Table names are case-insensitive in Azure, so two keys that differ only in case would name the
  # same table.
  validation {
    condition = alltrue([
      for s in values(var.storage_accounts) : length(distinct([for name in keys(s.tables) : lower(name)])) == length(s.tables)
    ])
    error_message = "Table names must be unique within an account without regard to case. Rejected accounts: ${join(", ", [for sa, s in var.storage_accounts : sa if length(distinct([for name in keys(s.tables) : lower(name)])) != length(s.tables)])}."
  }
}

variable "table_api_version" {
  description = <<-EOT
    API version of Microsoft.Storage/storageAccounts/tableServices/tables for the tables. The default is
    embedded in every azapi release this module accepts, so it passes schema validation on any of them.
    A newer version needs an azapi release that embeds it, or schema_validation_enabled = false.
  EOT
  type        = string
  default     = "2023-05-01"
  nullable    = false

  validation {
    condition     = can(regex("^[0-9]{4}-[0-9]{2}-[0-9]{2}(-preview)?$", var.table_api_version))
    error_message = "table_api_version must be an api-version such as 2023-05-01 or 2025-06-01."
  }
}

variable "tags" {
  description = "Tags to apply to the storage accounts."
  type        = map(string)
  default     = {}
}
