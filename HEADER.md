<!--
  Keep the title and badges OUTSIDE the centered <div>: the Terraform Registry's markdown renderer
  does not parse markdown inside an HTML block, so a # heading or [![badge]] in the div renders as
  literal text on the registry. Only the logo (HTML) goes in the div.
-->
<div align="center">
  <a href="https://libredevops.org">
    <picture>
      <source media="(prefers-color-scheme: dark)" srcset="https://libredevops.org/assets/libre-devops-white.png">
      <img alt="Libre DevOps" src="https://libredevops.org/assets/libre-devops-black.png" width="300">
    </picture>
  </a>
</div>

# Terraform Azure Storage Account

Storage accounts (full surface) with secure defaults, plus optional encryption scopes, blob containers and lifecycle policies.

[![CI](https://github.com/libre-devops/terraform-azurerm-storage-account/actions/workflows/ci.yml/badge.svg)](https://github.com/libre-devops/terraform-azurerm-storage-account/actions/workflows/ci.yml)
[![Release](https://img.shields.io/github/v/release/libre-devops/terraform-azurerm-storage-account?sort=semver&label=release)](https://github.com/libre-devops/terraform-azurerm-storage-account/releases/latest)
[![Terraform Registry](https://img.shields.io/badge/registry-libre--devops-7B42BC?logo=terraform&logoColor=white)](https://registry.terraform.io/namespaces/libre-devops)
[![License](https://img.shields.io/github/license/libre-devops/terraform-azurerm-storage-account)](./LICENSE)

---

## Overview

Storage accounts keyed by name, covering the full `azurerm_storage_account` surface (identity, CMK,
blob/share properties, network rules, routing, SAS policy, immutability, files auth, custom domain) plus
optional per-account **encryption scopes**, **blob containers** and a **management (lifecycle) policy**. Secure by default:
**TLS 1.2** minimum, **HTTPS only**, **infrastructure encryption** on, anonymous nested (blob) access and
**cross-tenant replication** off, a **system-assigned managed identity**, and a **deny-by-default network
rule set** (Azure services bypass; the public endpoint is reachable only from allow-listed IPs/subnets).
Set `public_network_access_enabled = false` and add a private endpoint for full isolation. Ship
logs/metrics via the `diagnostic-settings` module. The resource group is passed by id.

**Identity** is system-assigned unless `identity` is set: a network security perimeter allows only
managed identity requests between the resources in it, so an account needs one to take part. Set
`identity` to use user-assigned identities (`UserAssigned` or `"SystemAssigned, UserAssigned"` with
`identity_ids`), or `identity = { type = "None" }` for no identity. A `customer_managed_key` needs a
user-assigned identity listing its `user_assigned_identity_id`; the plan fails without one.

> azurerm 5 removed the inline `queue_properties` and `static_website` blocks, and they are out of
> scope here; their dedicated `azurerm_storage_account_queue_properties` / `_static_website` resources
> are data-plane and clash with a deny-by-default network rule set. Configure them separately if needed.

To manage the firewall **outside** this module (with the
[`storage-account-network-rules`](https://registry.terraform.io/modules/libre-devops/storage-account-network-rules/azurerm)
module), set `manage_network_rules = false` on the account: the inline `network_rules` block is omitted
entirely, since Azure allows only one rule set per account and an inline block would fight the
standalone resource with perpetual diffs. An explicit `network_rules = null` does **not** do this
(Terraform replaces a null optional attribute with its default, so the deny block would still render).

**Blob containers** go in each account's `containers` map, keyed by container name. They are created
through the management plane (`azurerm_storage_container` by `storage_account_id`, the only form azurerm 5
has), so whatever runs Terraform needs no network path to the account: they work with public network
access off, behind a private endpoint, and with shared key access off. Containers are private by default;
`blob` or `container` access needs `allow_nested_items_to_be_public = true` on the account, and the plan
fails otherwise. The `containers` and `container_ids` outputs are keyed `"<account>/<container>"`.

## Usage

```hcl
module "storage" {
  source  = "libre-devops/storage-account/azurerm"
  version = "~> 5.2"

  resource_group_id = module.rg.ids["rg-ldo-uks-prd-001"]
  location          = "uksouth"
  tags              = module.tags.tags

  storage_accounts = {
    "stldouksprd001" = {
      account_replication_type = "ZRS"
      network_rules            = { default_action = "Deny", ip_rules = ["203.0.113.0/24"] }
      blob_properties          = { versioning_enabled = true, delete_retention_policy = { days = 7 } }
      containers               = { "deployments" = {} }
    }
  }
}

# Elsewhere: module.storage.container_ids["stldouksprd001/deployments"]
```

## Upgrading from 5.1.0 to 5.2.0

Every storage account now gets a system-assigned managed identity unless `identity` is set. An
existing account that had no identity gets an in-place update on the next apply that adds a
system-assigned identity; the account is not replaced. To keep an account without one, set
`identity = { type = "None" }` on it. An account that already sets `identity` plans as it did on
5.1.0.

5.2.0 also checks at plan time what the provider or Azure refused at apply: `identity.type` must be
`None`, `SystemAssigned`, `UserAssigned` or `"SystemAssigned, UserAssigned"`; `identity_ids` is
required for a `UserAssigned` type and not allowed for the others; and `customer_managed_key` needs a
`UserAssigned` identity type.

## Upgrading from 5.0.x to 5.1.0

Nothing changes for existing callers. 5.1.0 adds the optional per-account `containers` map (default
empty) and the `containers` and `container_ids` outputs; an account without `containers` plans exactly
as it did on 5.0.x.

To bring a container you created outside the module (for example a bare `azurerm_storage_container`)
under it, add it to the account's `containers` and move it in the calling configuration:

```hcl
moved {
  from = azurerm_storage_container.packages
  to   = module.storage.azurerm_storage_container.this["stldouksprd001/deployments"]
}
```

## Upgrading from 4.x

This release needs azurerm `>= 5.0.0, < 6.0.0`. azurerm 5 registers no resource providers by default,
so the calling stack's provider block should list what it needs, for example
`resource_providers_to_register = ["Microsoft.Storage"]`.

Two inputs follow azurerm 5's changes to `azurerm_storage_account`:

| 4.x | 5.x |
|-----|-----|
| `customer_managed_key.managed_hsm_key_id` | `customer_managed_key.key_vault_key_id`, which takes the managed HSM key's id too. The old key is still declared only so that a value fails the plan, rather than Terraform dropping it without a word. |
| `min_tls_version = "TLS1_0"` or `"TLS1_1"` | `"TLS1_2"`, the default and the only value azurerm 5 accepts. |

azurerm 5 also defaults `allow_nested_items_to_be_public` to `false`; the module has always set it
explicitly (default `false`), so a plan does not change.

## Examples

- [`examples/minimal`](./examples/minimal) - a single account with the secure defaults.
- [`examples/complete`](./examples/complete) - an account with blob versioning and soft-delete, a
  network allow-list, an encryption scope, a private container sealed to that scope, and a lifecycle
  management policy, with its metrics shipped to a Log Analytics workspace via the
  `diagnostic-settings` module.

## Developing

Local work needs **PowerShell 7+** and **[`just`](https://github.com/casey/just)**, because the recipes
wrap the [LibreDevOpsHelpers](https://www.powershellgallery.com/packages/LibreDevOpsHelpers)
PowerShell module (the same engine the `libre-devops/terraform-azure` action runs in CI). Install
just with `brew install just`, or `uv tool add rust-just` then `uv run just <recipe>`.

Run `just` to list recipes: `just update-ldo-pwsh` (install or force-update LibreDevOpsHelpers from
PSGallery), `just validate`, `just scan` (Trivy only), `just pwsh-analyze` (PSScriptAnalyzer only),
`just plan`, `just apply`, `just destroy`, `just e2e`, `just test`, and `just docs` (the
plan/apply/destroy recipes mirror the action, including the storage firewall dance; `just e2e`
applies an example then always destroys it, defaulting to `minimal`, so nothing is left running).
Releasing is also `just`:
`just increment-release [patch|minor|major]` bumps, tags, and publishes a GitHub release, and the
Terraform Registry picks up the tag.

## Security scan exceptions

This module is scanned with [Trivy](https://github.com/aquasecurity/trivy); HIGH and CRITICAL
findings fail the build. Any waiver is a deliberate, reviewed decision, never a way to quiet a
finding that should be fixed. Waivers live in [`.trivyignore.yaml`](./.trivyignore.yaml) (the
machine-applied source of truth, passed to Trivy with `--ignorefile`) and are mirrored in the table
below so the reason is auditable.

| Trivy ID | Resource | Finding | Justification |
|----------|----------|---------|---------------|
| AVD-AZU-0057 | Storage accounts (`main.tf`) | No storage analytics logging | Logging is via Azure Monitor diagnostic settings (the `diagnostic-settings` module), not the deprecated legacy analytics logging this check looks for. |
| AVD-AZU-0058 | Storage accounts (`main.tf`) | Not geo-redundant | Replication is a caller cost/resilience choice, not a security control. The module defaults to LRS and accepts all tiers; geo-redundancy is opt-in. |

To add an exception: add an entry to `.trivyignore.yaml` (`id`, optional `paths` to scope it, and a
`statement` recording why), then add a matching row here. Where the finding is out of this module's
scope, point the justification at the Libre DevOps module that does address it (for example the
private-endpoint module). Both the file and this table are reviewed in the pull request.

## Reference

The Requirements, Providers, Inputs, Outputs, and Resources below are generated by `terraform-docs`.
