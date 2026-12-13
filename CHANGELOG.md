# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.0.0/), and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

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

[5.0.0]: https://github.com/libre-devops/terraform-azurerm-storage-account/releases/tag/5.0.0
[1.0.0]: https://github.com/cyber-scot/basic-repo-template/releases/tag/v1.0.0
