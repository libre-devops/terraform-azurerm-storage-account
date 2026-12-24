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

Storage accounts (full surface) with secure defaults, plus optional encryption scopes, blob containers, tables and lifecycle policies.

[![CI](https://github.com/libre-devops/terraform-azurerm-storage-account/actions/workflows/ci.yml/badge.svg)](https://github.com/libre-devops/terraform-azurerm-storage-account/actions/workflows/ci.yml)
[![Release](https://img.shields.io/github/v/release/libre-devops/terraform-azurerm-storage-account?sort=semver&label=release)](https://github.com/libre-devops/terraform-azurerm-storage-account/releases/latest)
[![Terraform Registry](https://img.shields.io/badge/registry-libre--devops-7B42BC?logo=terraform&logoColor=white)](https://registry.terraform.io/namespaces/libre-devops)
[![License](https://img.shields.io/github/license/libre-devops/terraform-azurerm-storage-account)](./LICENSE)

---

## Overview

Storage accounts keyed by name, covering the full `azurerm_storage_account` surface (identity, CMK,
blob/share properties, network rules, routing, SAS policy, immutability, files auth, custom domain) plus
optional per-account **encryption scopes**, **blob containers**, **tables** and a **management (lifecycle) policy**. Secure by default:
**TLS 1.2** minimum, **HTTPS only**, **infrastructure encryption** on, anonymous nested (blob) access and
**cross-tenant replication** off, **shared key access off** (Microsoft Entra ID only, and the portal's
default), a **system-assigned managed identity**, and a **deny-by-default network rule set** (Azure
services bypass; the public endpoint is reachable only from allow-listed IPs/subnets). Set
`public_network_access_enabled = false` and add a private endpoint for full isolation. Ship
logs/metrics via the `diagnostic-settings` module. The resource group is passed by id.

**Shared keys** are off unless an account sets `shared_access_key_enabled = true`, so Azure refuses
anything signed with an account key: connection strings, account SAS and service SAS. Microsoft
Entra ID requests (RBAC data roles, and user delegation SAS for blobs) still work, and
`default_to_oauth_authentication` (default `true`) makes the portal use Entra ID too. Turn keys on
only for an account that serves something which takes nothing but a key or connection string, such
as the content share of a Logic App Standard or Functions app built with azurerm.

What runs Terraform needs nothing extra for this module: every call it makes (the account, blob and
file service properties, encryption scopes, containers by `storage_account_id`, tables, the
management policy, and listing keys for the outputs) is a management-plane call, which shared key
settings do not touch. Other azurerm **data-plane** resources on a keys-off account, such as
`azurerm_storage_blob`, `azurerm_storage_account_queue_properties` or
`azurerm_storage_account_static_website`, need `storage_use_azuread = true` in the provider block
(or `ARM_STORAGE_USE_AZUREAD=true`) and an Entra data role (for example Storage Blob Data
Contributor) for the identity running Terraform. The access key outputs are still filled, as Azure
still holds the keys, but with keys off a key authorises nothing.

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

**Tables** go in each account's `tables` map, keyed by table name: `tables = { "ledger" = {} }`. A
name is 3 to 63 letters and digits starting with a letter, unique within the account without regard
to case, and not the reserved name `tables`; the plan fails otherwise. They are created through the
management plane too, so like containers they need no shared key and no network path to the account,
and work with public network access off and inside a network security perimeter in Enforced mode.
Reading and writing rows is still data-plane work for whatever uses the table: an Entra data role
such as Storage Table Data Contributor, and a network path to the account. The `tables` and
`table_ids` outputs are keyed `"<account>/<table>"`.

Tables are the one place this module uses the `azure/azapi` provider
(`Microsoft.Storage/storageAccounts/tableServices/tables`), because azurerm creates a storage table
through the table data plane, which needs a shared key or a data role, plus a network path to the
account. `table_api_version` sets the api-version (default `2023-05-01`, which every azapi 2 release
embeds). azapi checks the table against the schema embedded in the installed release and refuses an
api-version that release does not know: to use a newer one, upgrade azapi or set
`schema_validation_enabled = false`, and ARM checks the request instead.

## Network security perimeter

Set `secured_by_perimeter = true` on an individual account to send
`SecuredByPerimeter` to Azure. Configure its perimeter association and access rules
separately. This setting takes precedence over `public_network_access_enabled`.
By default the existing boolean still selects `Enabled` or `Disabled`. To opt out
and keep public access off, set both flags to `false`.

### Upgrade

AzureRM 5.5.0 or later is required for the native `public_network_access` argument.
Existing callers can keep using `public_network_access_enabled`.

## Usage

```hcl
module "storage" {
  source  = "libre-devops/storage-account/azurerm"
  version = "~> 5.4"

  resource_group_id = module.rg.ids["rg-ldo-uks-prd-001"]
  location          = "uksouth"
  tags              = module.tags.tags

  storage_accounts = {
    "stldouksprd001" = {
      account_replication_type = "ZRS"
      network_rules            = { default_action = "Deny", ip_rules = ["203.0.113.0/24"] }
      blob_properties          = { versioning_enabled = true, delete_retention_policy = { days = 7 } }
      containers               = { "deployments" = {} }
      tables                   = { "ledger" = {} }
    }
  }
}

# Elsewhere: module.storage.container_ids["stldouksprd001/deployments"]
# and module.storage.table_ids["stldouksprd001/ledger"]
```

## Upgrading from 5.3.0 to 5.4.0

5.4.0 adds the `azure/azapi` provider as a requirement, for tables, so run `terraform init -upgrade`
once and the lock file gains it. azapi takes its credentials the same way azurerm does (the `ARM_*`
environment variables or the Azure CLI). Nothing else changes: an account without `tables` plans
exactly as it did on 5.3.0.

## Upgrading from 5.1.0 to 5.2.0

Two defaults change, and each is an in-place update on the next apply; no account is replaced.

**Shared keys off.** `shared_access_key_enabled` now defaults to `false` and
`default_to_oauth_authentication` to `true`. An existing account that does not set them gets an
in-place update turning shared key access off and making Entra ID the portal's default. From then
on Azure refuses every request signed with an account key: connection strings (including the
`primary_connection_strings` output), account SAS and service SAS. Before upgrading, find what
still uses a key on each account:

- an app setting or secret holding a connection string or key, such as a Logic App Standard's or
  Functions app's `AzureWebJobsStorage` and content share (`WEBSITE_CONTENTAZUREFILECONNECTIONSTRING`),
  which azurerm builds from the account key;
- azurerm data-plane resources on the account (for example `azurerm_storage_blob`,
  `azurerm_storage_account_queue_properties`, `azurerm_storage_account_static_website`): set
  `storage_use_azuread = true` in the provider block and grant whatever runs Terraform a data role
  such as Storage Blob Data Contributor;
- scripts and tools using `--auth-mode key`, an account key or a SAS signed with one, and Azure
  Files access without Entra ID role assignments.

To keep an account as it was, opt in on it:

```hcl
storage_accounts = {
  "stldouksprd001" = {
    shared_access_key_enabled       = true
    default_to_oauth_authentication = false
  }
}
```

Learn's [Prevent Shared Key authorization](https://learn.microsoft.com/azure/storage/common/shared-key-authorization-prevent)
shows how to check an account's logs for Shared Key requests before turning keys off.

**System-assigned identity.** Every storage account now gets a system-assigned managed identity
unless `identity` is set. An existing account that had no identity gets an in-place update that adds
one. To keep an account without one, set `identity = { type = "None" }` on it. An account that
already sets `identity` plans as it did on 5.1.0.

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
  network allow-list, an encryption scope, a private container sealed to that scope, a table, and a
  lifecycle management policy, with its metrics shipped to a Log Analytics workspace via the
  `diagnostic-settings` module.

## Terraform policy

[`policies`](./policies) holds [Terraform policies](https://developer.hashicorp.com/terraform/policy) for
the resources this module manages. In an HCP Terraform or Terraform Enterprise policy set they check
every plan, whichever module or resource block a resource comes from.

| Policy | Resource | What it asks for |
|--------|----------|------------------|
| `https_only` | `azurerm_storage_account` | Set `https_traffic_only_enabled` to true, so that the account refuses plain HTTP. |
| `shared_keys_off` | `azurerm_storage_account` | Set `shared_access_key_enabled` to false, so that only Microsoft Entra ID gives access to the data. |
| `anonymous_access_off` | `azurerm_storage_account` | Set `allow_nested_items_to_be_public` to false, so that no container can be opened to anonymous readers. This does not close a static website. |
| `cross_tenant_replication_off` | `azurerm_storage_account` | Set `cross_tenant_replication_enabled` to false, so that blobs cannot be copied to another tenant by a replication rule. |
| `infrastructure_encryption_on` | `azurerm_storage_account` | Set `infrastructure_encryption_enabled` to true, so that data is encrypted twice at rest. Ignore this for an account already in use, because changing it replaces the account. |
| `network_denied_by_default` | `azurerm_storage_account` | Set `default_action` to Deny in `network_rules`, or set `public_network_access` to Disabled or SecuredByPerimeter (`public_network_access_enabled` = false or `secured_by_perimeter` = true in the Libre DevOps module). Ignore this if an `azurerm_storage_account_network_rules` resource holds the account's rules. |
| `container_is_private` | `azurerm_storage_container` | Set `container_access_type` to private, so that anonymous requests cannot read its blobs. |

They warn and never stop a run, and the module works the same without them. To use them, copy the
folder at a release tag into the repository behind your policy set, and raise `enforcement_level` on
the ones that should stop a run. They need Terraform 1.17 or later. `just policy` checks them with
[`tfpolicy`](https://developer.hashicorp.com/terraform/policy/install), and the
[Terraform policy standards](https://libredevops.org/docs/documents/terraform-policy-standards) say how
they are written.

## Developing

Local work needs **PowerShell 7+** and **[`just`](https://github.com/casey/just)**, because the recipes
wrap the [LibreDevOpsHelpers](https://www.powershellgallery.com/packages/LibreDevOpsHelpers)
PowerShell module (the same engine the `libre-devops/terraform-azure` action runs in CI). Install
just with `brew install just`, or `uv tool add rust-just` then `uv run just <recipe>`.

Run `just` to list recipes: `just update-ldo-pwsh` (install or force-update LibreDevOpsHelpers from
PSGallery), `just validate`, `just scan` (Trivy only), `just pwsh-analyze` (PSScriptAnalyzer only),
`just plan`, `just apply`, `just destroy`, `just e2e`, `just test`, `just policy` (the Terraform
policies and their tests; needs tfpolicy), and `just docs` (the plan/apply/destroy recipes mirror
the action, including the storage firewall dance; `just e2e` applies an example then always
destroys it, defaulting to `minimal`, so nothing is left running). Releasing is also `just`:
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

<!-- BEGIN_TF_DOCS -->
## Requirements

| Name | Version |
| ---- | ------- |
| <a name="requirement_terraform"></a> [terraform](#requirement\_terraform) | >= 1.17.0, < 2.0.0 |
| <a name="requirement_azapi"></a> [azapi](#requirement\_azapi) | >= 2.0.0, < 3.0.0 |
| <a name="requirement_azurerm"></a> [azurerm](#requirement\_azurerm) | >= 5.5.0, < 6.0.0 |

## Providers

| Name | Version |
| ---- | ------- |
| <a name="provider_azapi"></a> [azapi](#provider\_azapi) | >= 2.0.0, < 3.0.0 |
| <a name="provider_azurerm"></a> [azurerm](#provider\_azurerm) | >= 5.5.0, < 6.0.0 |

## Modules

No modules.

## Resources

| Name | Type |
| ---- | ---- |
| [azapi_resource.table](https://registry.terraform.io/providers/azure/azapi/latest/docs/resources/resource) | resource |
| [azurerm_storage_account.this](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/storage_account) | resource |
| [azurerm_storage_container.this](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/storage_container) | resource |
| [azurerm_storage_encryption_scope.this](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/storage_encryption_scope) | resource |
| [azurerm_storage_management_policy.this](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/storage_management_policy) | resource |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| <a name="input_location"></a> [location](#input\_location) | Azure region for the storage accounts. | `string` | n/a | yes |
| <a name="input_resource_group_id"></a> [resource\_group\_id](#input\_resource\_group\_id) | Resource id of the resource group to create the storage accounts in. The name and subscription are parsed from it (pass the rg module's ids output). | `string` | n/a | yes |
| <a name="input_schema_validation_enabled"></a> [schema\_validation\_enabled](#input\_schema\_validation\_enabled) | Validate each table against the schema embedded in the azapi provider at plan. That schema knows<br/>only the api-versions the installed azapi release shipped with, and azapi refuses any other. To set<br/>table\_api\_version to a version newer than your azapi knows, upgrade azapi or set this to false, and<br/>ARM checks the request on the PUT instead. The azurerm resources in this module are not affected. | `bool` | `true` | no |
| <a name="input_storage_accounts"></a> [storage\_accounts](#input\_storage\_accounts) | Storage accounts to create, keyed by account name. Exhaustive azurerm\_storage\_account surface plus<br/>optional per-account encryption\_scopes, containers, tables and a management\_policy (lifecycle<br/>rules).<br/><br/>Secure defaults: min\_tls\_version TLS1\_2, HTTPS only, infrastructure encryption on, anonymous nested<br/>(blob) access off, cross-tenant replication off, shared key access off with Microsoft Entra ID as the<br/>portal's default authorisation, and a deny-by-default network\_rules set with Azure services allowed<br/>to bypass (so the public endpoint is reachable only from allow-listed IPs/subnets; add ip\_rules /<br/>virtual\_network\_subnet\_ids or a private endpoint, or set public\_network\_access\_enabled = false, for<br/>tighter isolation). Ship logs via the diagnostic-settings module rather than legacy storage<br/>analytics logging.<br/><br/>SHARED KEYS: shared\_access\_key\_enabled defaults to false, so Azure refuses every request signed<br/>with an account key: connection strings, account SAS and service SAS. Requests authorised by<br/>Microsoft Entra ID (RBAC data roles, and user delegation SAS for blobs) still work. Azure Files<br/>access without Entra ID role assignments fails, so Learn suggests a separate account for such<br/>workloads. Turning keys on is a deliberate opt-in: set shared\_access\_key\_enabled = true on an<br/>account that serves something which only takes a key or connection string (for example the<br/>content share of a Logic App Standard or Functions app built with azurerm).<br/>default\_to\_oauth\_authentication defaults to true, so the portal uses Entra ID for data access;<br/>set it false to go back to keys in the portal. This module makes only management-plane calls, so<br/>it works with keys off without any provider setting, but other azurerm data-plane resources on a<br/>keys-off account (azurerm\_storage\_blob, azurerm\_storage\_account\_queue\_properties,<br/>azurerm\_storage\_account\_static\_website, and the like) need storage\_use\_azuread = true in the<br/>provider block and an Entra data role for whatever runs Terraform. The access key outputs are<br/>still filled (Azure still holds the keys), but with keys off a key does not authorise anything.<br/><br/>To manage the firewall OUTSIDE this module (with the storage-account-network-rules module or a raw<br/>azurerm\_storage\_account\_network\_rules resource), set manage\_network\_rules = false: the inline<br/>network\_rules block is then omitted entirely, since Azure allows only one rule set per account and<br/>an inline block would fight the standalone resource with perpetual diffs. Note that an explicit<br/>network\_rules = null does NOT do this (Terraform replaces a null optional attribute with its<br/>default, so the deny-by-default block would still be rendered).<br/><br/>identity is system-assigned by default: a network security perimeter allows only managed identity<br/>requests between the resources in it, so an account needs one to take part. Set identity to use<br/>user-assigned identities (type UserAssigned or "SystemAssigned, UserAssigned" with identity\_ids),<br/>or identity = { type = "None" } for no identity.<br/><br/>customer\_managed\_key reads the key with the user-assigned identity user\_assigned\_identity\_id, so it<br/>needs identity with type UserAssigned or "SystemAssigned, UserAssigned" listing that identity in<br/>identity\_ids; the default system-assigned identity is not enough. customer\_managed\_key takes the<br/>key's id as key\_vault\_key\_id, which azurerm 5 requires. The 4.x managed\_hsm\_key\_id is still<br/>declared only so that a value fails the plan: azurerm 5 removed it in favour of key\_vault\_key\_id.<br/>min\_tls\_version takes only TLS1\_2, as azurerm 5 no longer accepts TLS1\_0 or TLS1\_1.<br/><br/>containers creates blob containers on the account, keyed by container name (3 to 63 lowercase<br/>letters, digits and single hyphens, starting and ending with a letter or digit, or $root / $web).<br/>They are created through the management plane (azurerm\_storage\_container by storage\_account\_id),<br/>so whatever runs Terraform needs no network path to the account: they work with public network<br/>access off, behind a private endpoint, and with shared key access off. container\_access\_type<br/>defaults to private; blob or container needs allow\_nested\_items\_to\_be\_public = true on the account.<br/>default\_encryption\_scope may name a scope from encryption\_scopes on the same account.<br/><br/>tables creates tables on the account, keyed by table name (3 to 63 letters and digits, starting with<br/>a letter, unique within the account without regard to case, and not the reserved name tables).<br/>They are created through the management plane with azapi, so like containers they work with public<br/>network access off, behind a private endpoint, with shared key access off and inside a network<br/>security perimeter. A table takes no arguments: tables = { "ledger" = {} }. Reading and writing<br/>rows is data-plane work for whatever uses the table (an Entra data role such as Storage Table Data<br/>Contributor, and a network path to the account).<br/><br/>NOTE: azurerm 5 removed the inline queue\_properties and static\_website blocks from<br/>azurerm\_storage\_account, and their replacements (azurerm\_storage\_account\_queue\_properties /<br/>azurerm\_storage\_account\_static\_website) are data-plane resources that clash with a deny-by-default<br/>network rule set, so they are intentionally out of scope here; configure them separately when needed.<br/><br/>Set secured\_by\_perimeter = true to select SecuredByPerimeter for this account.<br/>It takes precedence over public\_network\_access\_enabled. Manage the perimeter association<br/>separately. The default is false. | <pre>map(object({<br/>    account_tier             = optional(string, "Standard")<br/>    account_replication_type = optional(string, "LRS")<br/>    account_kind             = optional(string, "StorageV2")<br/>    access_tier              = optional(string)<br/><br/>    min_tls_version                   = optional(string, "TLS1_2")<br/>    https_traffic_only_enabled        = optional(bool, true)<br/>    infrastructure_encryption_enabled = optional(bool, true)<br/>    allow_nested_items_to_be_public   = optional(bool, false)<br/>    cross_tenant_replication_enabled  = optional(bool, false)<br/>    public_network_access_enabled     = optional(bool, true)<br/>    secured_by_perimeter              = optional(bool, false)<br/>    shared_access_key_enabled         = optional(bool, false)<br/>    default_to_oauth_authentication   = optional(bool, true)<br/>    allowed_copy_scope                = optional(string)<br/>    is_hns_enabled                    = optional(bool)<br/>    nfsv3_enabled                     = optional(bool)<br/>    sftp_enabled                      = optional(bool)<br/>    large_file_share_enabled          = optional(bool)<br/>    local_user_enabled                = optional(bool)<br/>    queue_encryption_key_type         = optional(string)<br/>    table_encryption_key_type         = optional(string)<br/>    dns_endpoint_type                 = optional(string)<br/>    edge_zone                         = optional(string)<br/>    provisioned_billing_model_version = optional(string)<br/><br/>    # Identity. Unset means SystemAssigned; type "None" means no identity.<br/>    identity = optional(object({<br/>      type         = string<br/>      identity_ids = optional(list(string), [])<br/>    }))<br/><br/>    customer_managed_key = optional(object({<br/>      user_assigned_identity_id = string<br/>      key_vault_key_id          = optional(string)<br/>      # Removed in azurerm 5.0.0. Kept only so that a 4.x value fails loudly: Terraform drops<br/>      # undeclared keys without a word, which would plan the key away.<br/>      managed_hsm_key_id = optional(string)<br/>    }))<br/><br/>    manage_network_rules = optional(bool, true)<br/>    network_rules = optional(object({<br/>      default_action             = optional(string, "Deny")<br/>      bypass                     = optional(set(string), ["AzureServices"])<br/>      ip_rules                   = optional(list(string), [])<br/>      virtual_network_subnet_ids = optional(list(string), [])<br/>      private_link_access = optional(list(object({<br/>        endpoint_resource_id = string<br/>        endpoint_tenant_id   = optional(string)<br/>      })), [])<br/>    }), {})<br/><br/>    blob_properties = optional(object({<br/>      versioning_enabled            = optional(bool)<br/>      change_feed_enabled           = optional(bool)<br/>      change_feed_retention_in_days = optional(number)<br/>      default_service_version       = optional(string)<br/>      last_access_time_enabled      = optional(bool)<br/>      delete_retention_policy = optional(object({<br/>        days                     = optional(number)<br/>        permanent_delete_enabled = optional(bool)<br/>      }))<br/>      container_delete_retention_policy = optional(object({<br/>        days = optional(number)<br/>      }))<br/>      restore_policy = optional(object({<br/>        days = number<br/>      }))<br/>      cors_rules = optional(list(object({<br/>        allowed_headers    = list(string)<br/>        allowed_methods    = list(string)<br/>        allowed_origins    = list(string)<br/>        exposed_headers    = list(string)<br/>        max_age_in_seconds = number<br/>      })), [])<br/>    }))<br/><br/>    share_properties = optional(object({<br/>      retention_policy = optional(object({<br/>        days = optional(number)<br/>      }))<br/>      smb = optional(object({<br/>        versions                        = optional(set(string))<br/>        authentication_types            = optional(set(string))<br/>        kerberos_ticket_encryption_type = optional(set(string))<br/>        channel_encryption_type         = optional(set(string))<br/>        multichannel_enabled            = optional(bool)<br/>      }))<br/>      cors_rules = optional(list(object({<br/>        allowed_headers    = list(string)<br/>        allowed_methods    = list(string)<br/>        allowed_origins    = list(string)<br/>        exposed_headers    = list(string)<br/>        max_age_in_seconds = number<br/>      })), [])<br/>    }))<br/><br/>    azure_files_authentication = optional(object({<br/>      directory_type                 = string<br/>      default_share_level_permission = optional(string)<br/>      active_directory = optional(object({<br/>        domain_name         = string<br/>        domain_guid         = string<br/>        domain_sid          = optional(string)<br/>        forest_name         = optional(string)<br/>        netbios_domain_name = optional(string)<br/>        storage_sid         = optional(string)<br/>      }))<br/>    }))<br/><br/>    routing = optional(object({<br/>      choice                      = optional(string)<br/>      publish_internet_endpoints  = optional(bool)<br/>      publish_microsoft_endpoints = optional(bool)<br/>    }))<br/><br/>    sas_policy = optional(object({<br/>      expiration_period = string<br/>      expiration_action = optional(string)<br/>    }))<br/><br/>    custom_domain = optional(object({<br/>      name          = string<br/>      use_subdomain = optional(bool)<br/>    }))<br/><br/>    immutability_policy = optional(object({<br/>      state                         = string<br/>      period_since_creation_in_days = number<br/>      allow_protected_append_writes = bool<br/>    }))<br/><br/>    encryption_scopes = optional(map(object({<br/>      source                             = string<br/>      key_vault_key_id                   = optional(string)<br/>      infrastructure_encryption_required = optional(bool)<br/>    })), {})<br/><br/>    # Blob containers keyed by container name, created through the management plane.<br/>    containers = optional(map(object({<br/>      container_access_type             = optional(string, "private")<br/>      metadata                          = optional(map(string), {})<br/>      default_encryption_scope          = optional(string)<br/>      encryption_scope_override_enabled = optional(bool)<br/>    })), {})<br/><br/>    # Tables keyed by table name, created through the management plane. A table's only settable ARM<br/>    # property is its stored access policies, which this module does not manage, so the object is<br/>    # empty; arguments can be added to it later without a breaking type change.<br/>    tables = optional(map(object({})), {})<br/><br/>    management_policy = optional(object({<br/>      rules = list(object({<br/>        name    = string<br/>        enabled = optional(bool, true)<br/>        filters = object({<br/>          blob_types   = list(string)<br/>          prefix_match = optional(list(string), [])<br/>          match_blob_index_tags = optional(list(object({<br/>            name      = string<br/>            value     = string<br/>            operation = optional(string, "==")<br/>          })), [])<br/>        })<br/>        actions = object({<br/>          base_blob = optional(object({<br/>            tier_to_cool_after_days_since_modification_greater_than        = optional(number)<br/>            tier_to_cool_after_days_since_last_access_time_greater_than    = optional(number)<br/>            tier_to_cool_after_days_since_creation_greater_than            = optional(number)<br/>            tier_to_cold_after_days_since_modification_greater_than        = optional(number)<br/>            tier_to_cold_after_days_since_last_access_time_greater_than    = optional(number)<br/>            tier_to_cold_after_days_since_creation_greater_than            = optional(number)<br/>            tier_to_archive_after_days_since_modification_greater_than     = optional(number)<br/>            tier_to_archive_after_days_since_last_access_time_greater_than = optional(number)<br/>            tier_to_archive_after_days_since_last_tier_change_greater_than = optional(number)<br/>            tier_to_archive_after_days_since_creation_greater_than         = optional(number)<br/>            delete_after_days_since_modification_greater_than              = optional(number)<br/>            delete_after_days_since_last_access_time_greater_than          = optional(number)<br/>            delete_after_days_since_creation_greater_than                  = optional(number)<br/>            auto_tier_to_hot_from_cool_enabled                             = optional(bool)<br/>          }))<br/>          snapshot = optional(object({<br/>            change_tier_to_cool_after_days_since_creation                  = optional(number)<br/>            change_tier_to_archive_after_days_since_creation               = optional(number)<br/>            tier_to_archive_after_days_since_last_tier_change_greater_than = optional(number)<br/>            tier_to_cold_after_days_since_creation_greater_than            = optional(number)<br/>            delete_after_days_since_creation_greater_than                  = optional(number)<br/>          }))<br/>          version = optional(object({<br/>            change_tier_to_cool_after_days_since_creation                  = optional(number)<br/>            change_tier_to_archive_after_days_since_creation               = optional(number)<br/>            tier_to_archive_after_days_since_last_tier_change_greater_than = optional(number)<br/>            tier_to_cold_after_days_since_creation_greater_than            = optional(number)<br/>            delete_after_days_since_creation                               = optional(number)<br/>          }))<br/>        })<br/>      }))<br/>    }))<br/>  }))</pre> | `{}` | no |
| <a name="input_table_api_version"></a> [table\_api\_version](#input\_table\_api\_version) | API version of Microsoft.Storage/storageAccounts/tableServices/tables for the tables. The default is<br/>embedded in every azapi release this module accepts, so it passes schema validation on any of them.<br/>A newer version needs an azapi release that embeds it, or schema\_validation\_enabled = false. | `string` | `"2023-05-01"` | no |
| <a name="input_tags"></a> [tags](#input\_tags) | Tags to apply to the storage accounts. | `map(string)` | `{}` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| <a name="output_container_ids"></a> [container\_ids](#output\_container\_ids) | Map of "<account>/<container>" to the container's resource id. |
| <a name="output_containers"></a> [containers](#output\_containers) | Map of "<account>/<container>" to { id, name, storage\_account\_id }, for passing a container where its account is needed too. |
| <a name="output_encryption_scope_ids"></a> [encryption\_scope\_ids](#output\_encryption\_scope\_ids) | Map of "<account>\|<scope>" to the encryption scope id. |
| <a name="output_identity_principal_ids"></a> [identity\_principal\_ids](#output\_identity\_principal\_ids) | Map of account name to the principal id of its system-assigned identity, which every account has unless identity sets type None or UserAssigned alone. |
| <a name="output_ids"></a> [ids](#output\_ids) | Map of storage account name to its resource id. |
| <a name="output_ids_zipmap"></a> [ids\_zipmap](#output\_ids\_zipmap) | Map of storage account name to a { name, id } object, for passing where both are needed together. |
| <a name="output_management_policy_ids"></a> [management\_policy\_ids](#output\_management\_policy\_ids) | Map of account name to its management (lifecycle) policy id. |
| <a name="output_names"></a> [names](#output\_names) | The storage account names. |
| <a name="output_primary_access_keys"></a> [primary\_access\_keys](#output\_primary\_access\_keys) | Map of account name to its primary access key. With shared\_access\_key\_enabled = false (the default) Azure refuses requests signed with it. |
| <a name="output_primary_blob_endpoints"></a> [primary\_blob\_endpoints](#output\_primary\_blob\_endpoints) | Map of account name to its primary blob endpoint. |
| <a name="output_primary_connection_strings"></a> [primary\_connection\_strings](#output\_primary\_connection\_strings) | Map of account name to its primary connection string, which carries the primary access key. With shared\_access\_key\_enabled = false (the default) Azure refuses it. |
| <a name="output_primary_web_endpoints"></a> [primary\_web\_endpoints](#output\_primary\_web\_endpoints) | Map of account name to its primary static-website endpoint. |
| <a name="output_resource_group_name"></a> [resource\_group\_name](#output\_resource\_group\_name) | Resource group name parsed from resource\_group\_id. |
| <a name="output_secondary_access_keys"></a> [secondary\_access\_keys](#output\_secondary\_access\_keys) | Map of account name to its secondary access key. With shared\_access\_key\_enabled = false (the default) Azure refuses requests signed with it. |
| <a name="output_storage_accounts"></a> [storage\_accounts](#output\_storage\_accounts) | Map of account name to key attributes (id, name, tier, replication, kind, and blob/dfs/web endpoints). |
| <a name="output_subscription_id"></a> [subscription\_id](#output\_subscription\_id) | Subscription id parsed from resource\_group\_id. |
| <a name="output_table_ids"></a> [table\_ids](#output\_table\_ids) | Map of "<account>/<table>" to the table's resource id. |
| <a name="output_tables"></a> [tables](#output\_tables) | Map of "<account>/<table>" to { id, name, storage\_account\_id }, for passing a table where its account is needed too. |
| <a name="output_tags"></a> [tags](#output\_tags) | The tags applied to the storage accounts. |
<!-- END_TF_DOCS -->
