# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.0.0/), and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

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

[5.2.0]: https://github.com/libre-devops/terraform-azurerm-storage-account/releases/tag/5.2.0
[5.1.0]: https://github.com/libre-devops/terraform-azurerm-storage-account/releases/tag/5.1.0
[5.0.0]: https://github.com/libre-devops/terraform-azurerm-storage-account/releases/tag/5.0.0
[1.0.0]: https://github.com/cyber-scot/basic-repo-template/releases/tag/v1.0.0
