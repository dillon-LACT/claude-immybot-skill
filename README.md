# claude-immybot-skill

A [Claude Code](https://claude.com/claude-code) skill for working with [ImmyBot](https://immy.bot), an RMM/MSP automation platform. It covers:

- Calling the ImmyBot REST API (Entra ID / Azure AD OAuth2 client-credentials auth, global/local script and software catalogs, maintenance sessions, `/dx` grids, tags)
- Troubleshooting API auth: a dedicated Entra app, matching the enterprise app's service principal Object ID to the Immy person, and diagnosing 403 `KnownTenantUserMissing`
- An end-to-end **software install / deploy playbook** (find the user's machines by person *and* computer name, catalog check, upload/analyze, timed ad-hoc + ongoing deployments, offline/reboot and logged-in-user prompts)
- **Software detection triage** for both false "missing" and false "present" results, and a **Dynamic Versions playbook** (shared helpers, return envelope, `$InstallerFile` in install scripts)
- **Proving a deployment exists** with per-id records instead of bulk text windows, including cross-tenant scope and inactive tenants
- **Safe iteration on live content**: dupe, change, prove, replace the original in place
- **Software packaging** (detection, dynamic versions, install, uninstall, resumable download installer, lab test)
- **New-customer tenant onboarding**, RMM enrollment, and **Azure tenant link / user sync / primary person**
- **Moving computers between tenants**, primary-person stickiness, and **matching Google Workspace users to computers**
- Testing gotchas for **chat / PSA-to-Immy install gateways** (false success, duplicate merges)
- **Entering-client local admin safety** and managed-admin password rotation
- **Reset Windows (wipe)** via a provisioning package: power/sleep, Wi-Fi, naming, BitLocker escrow
- **Read-only remote checks**, stress-test logging, quiet file retrieval, and read-only morning digests
- Writing ImmyBot PowerShell content (detection, dynamic-version, install/uninstall scripts, config/maintenance tasks, `Invoke-ImmyCommand` and other built-in Immy cmdlets)

This repository is shared publicly. It contains no credentials, client or tenant names, or
instance-specific ids; use the placeholders (for example `<your-instance>.immy.bot`,
`<mspOwnerTenantId>`) and your own environment variables.

Everything in this skill was verified live against a real ImmyBot tenant's Swagger spec and API, not guessed from general docs.

## Install

Clone this repo directly into your Claude Code skills directory:

```powershell
git clone https://github.com/<your-username>/claude-immybot-skill.git "$env:USERPROFILE\.claude\skills\immybot"
```

Or, for a single project only, clone into `.claude/skills/immybot` at the project root.

Claude Code will pick it up automatically — trigger it by mentioning ImmyBot, `immy.bot`, detection scripts, config tasks, or `Invoke-ImmyCommand`.

## Usage

For API calls, set these environment variables (from an Azure AD app registration under **Entra ID > App registrations** on your ImmyBot tenant):

```powershell
$env:IMMYBOT_AAD_TENANT_ID = "..."
$env:IMMYBOT_CLIENT_ID     = "..."
$env:IMMYBOT_CLIENT_SECRET = "..."
$env:IMMYBOT_BASE_URL      = "https://yourcompany.immy.bot"
```

Then dot-source `scripts/Connect-ImmyBot.template.ps1` (copy it into your own project first — don't commit a filled-in copy with a real client secret) to get an authenticated `$headers` ready for any ImmyBot API call.

## Structure

- `SKILL.md` — entry point Claude reads first: auth, core concepts, and known gotchas
- `references/api-reference.md` — REST API details: pagination/filter params, script-push pattern, ad-hoc execution, maintenance-session endpoints
- `references/scripting-guide.md` — PowerShell content guide: script categories/execution contexts, Dynamic Versions playbook, `Invoke-ImmyCommand`, built-in `*-Immy*` cmdlets, worked examples
- `references/tenant-onboarding-and-deployments.md` — new-customer tenant create, enroll, inventory, tenant-scoped deployments, Azure tenant link / user sync / primary person
- `references/software-packaging.md` — packaging a Windows title end to end, lab-first
- `references/admin-accounts-and-rotation.md` — entering-client local admin safety, managed-admin password rotation
- `references/wipe-reset-windows.md` — Reset Windows via provisioning package
- `references/remote-checks-and-file-retrieval.md` — read-only remote checks, stress-test logging, quiet file retrieval, print-client refresh
- `references/read-only-digests.md` — read-only overnight-session and new-deployment digests
- `scripts/Connect-ImmyBot.template.ps1` — copy-paste auth template, reads from env vars
- `scripts/Configure-BranchCacheDisabled.ps1` — example test/get/set config-task script (`$method`)
- `scripts/Download-Installer-Resumable.template.ps1` — Download Installer script using resumable HTTP Range chunks for slow or connection-cutting vendor servers
- `scripts/PrinterLogic-Refresh.template.ps1` — refresh a print-management client (or report its HomeURL) as an ad-hoc System script

## Changelog

See [CHANGELOG.md](CHANGELOG.md) for notable changes across versions.

## Contributing

Corrections and additions are welcome, especially anything reproducible against a live tenant's Swagger spec. Open a PR or issue.

## License

MIT — see [LICENSE](LICENSE).
