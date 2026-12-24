# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.0.0/), and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [5.5.0]

### Added
- Terraform policies for the module's secure defaults, in `policies/`, with their tests. They run in an HCP
  Terraform or Terraform Enterprise policy set and only warn. The module itself is unchanged.

## [5.4.0]

### Added
- `tables` on each storage account: tables keyed by name, created through the management plane
  (`Microsoft.Storage/storageAccounts/tableServices/tables` through the `azure/azapi` provider), so
  they work with shared key access off, public network access off and inside a network security
  perimeter in Enforced mode. No stored access policies are set.
- `tables` and `table_ids` outputs, keyed `"<account>/<table>"`.
- `table_api_version` (default `2023-05-01`) and `schema_validation_enabled` (default `true`) for
  the table resource.
- Plan-time checks for table names: 3 to 63 letters and digits starting with a letter, unique within
  an account without regard to case, and not the reserved name `tables`.

The module now needs the `azure/azapi` provider (`>= 2.0.0, < 3.0.0`), so existing callers run
`terraform init -upgrade` once; nothing else changes for them.

## [5.3.0]

### Added
- `secured_by_perimeter` on each storage account (default `false`): `true` sends
  `SecuredByPerimeter` as the account's public network access, for an account in a network security
  perimeter. It takes precedence over `public_network_access_enabled`. The perimeter association and
  its access rules are managed separately.

### Changed
- The module sets azurerm's native `public_network_access` argument, so it requires azurerm
  `>= 5.5.0, < 6.0.0`. Existing callers can keep using `public_network_access_enabled`.

## [5.2.0]

### Changed
- Shared key access is off by default: `shared_access_key_enabled` defaults to `false` and
  `default_to_oauth_authentication` to `true`, so Azure refuses connection strings, account SAS and
  service SAS on the account, and the portal uses Microsoft Entra ID. Turning keys on is an opt-in
  per account (`shared_access_key_enabled = true`). An existing account that does not set them gets
  an in-place update turning keys off on the next apply: check what still uses a key first (see
  "Upgrading from 5.1.0 to 5.2.0"). The module's own calls are all management-plane, so it needs no
  provider change; other azurerm data-plane resources on a keys-off account need
  `storage_use_azuread = true`.
- Each storage account gets a system-assigned managed identity unless `identity` is set. A network
  security perimeter allows only managed identity requests between the resources in it, so an account
  needs one to take part. `identity = { type = "None" }` keeps an account without one. An existing
  account without an identity gets an in-place update adding one on the next apply.

### Added
- Plan-time checks for `identity.type` (`None`, `SystemAssigned`, `UserAssigned` or
  `"SystemAssigned, UserAssigned"`), for `identity_ids` (required for a `UserAssigned` type, not
  allowed for the others), and for a `customer_managed_key` without a `UserAssigned` identity type.
  Each rejects only what the provider or Azure refused at apply.

## [5.1.0]

### Added
- `containers` on each storage account: blob containers keyed by name (`container_access_type`,
  `metadata`, `default_encryption_scope`, `encryption_scope_override_enabled`), created through the
  management plane (`azurerm_storage_container` by `storage_account_id`), so they work with public
  network access off.
- `containers` and `container_ids` outputs, keyed `"<account>/<container>"`.
- Plan-time checks for container names, `container_access_type`, a public container on an account
  with `allow_nested_items_to_be_public = false`, and a scope override without a scope.

Nothing changes for existing callers.

## [5.0.0]

### Changed
- Requires azurerm `>= 5.0.0, < 6.0.0`.
- `customer_managed_key.managed_hsm_key_id` fails the plan: azurerm 5 removed it in favour of
  `customer_managed_key.key_vault_key_id`, which takes the managed HSM key's id too.
- `min_tls_version` takes only `TLS1_2`, as azurerm 5 no longer accepts `TLS1_0` or `TLS1_1`.
- The examples register the resource providers they use, since azurerm 5 registers none by default.

## [1.0.0] - 2023-09-13

### Added
- Initial release

- Alpha release of the project.

[5.4.0]: https://github.com/libre-devops/terraform-azurerm-storage-account/releases/tag/5.4.0
[5.3.0]: https://github.com/libre-devops/terraform-azurerm-storage-account/releases/tag/5.3.0
[5.2.0]: https://github.com/libre-devops/terraform-azurerm-storage-account/releases/tag/5.2.0
[5.1.0]: https://github.com/libre-devops/terraform-azurerm-storage-account/releases/tag/5.1.0
[5.0.0]: https://github.com/libre-devops/terraform-azurerm-storage-account/releases/tag/5.0.0
[1.0.0]: https://github.com/cyber-scot/basic-repo-template/releases/tag/v1.0.0
