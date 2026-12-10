# Changelog

All notable changes to this skill are documented here. Everything was verified against live ImmyBot
Swagger specs and APIs, not guessed from general docs.

## [1.8.1] - 2026-12-10

### Added
- **Dynamic Versions gotcha:** when the DV script never runs and "latest" equals the ImmyBot Agent's
  own version, the deployment's `providerLinkIdForMaintenanceItem` is set to the agent provider link.
  Clear it to `null` with a full-body PUT, diff before/after, prove with a detection-only session.
  Notes the duplicate-deployment 400 on update.

## [1.8.0] - 2026-12-08

### Added
- **Moving a computer between tenants:** `POST /api/v1/computers/change-tenant` with
  `{ targetTenantId, computersToMove }`, snapshot first, 403 when the app's role lacks the permission.
- **Primary person stickiness:** Immy doesn't overwrite a set primary; only last logged-on user changes.
  Verify with a maintenance session with reboots suppressed, then read back.
- **Google Workspace person matching:** last signed-in user mapped to the real Google address and set as
  primary, review list for anything ambiguous, filters for non-person accounts, many devices per person.
- **Chat / PSA install gateway testing gotchas:** false "went well" on errors, sign-in identity decides
  the tenant, duplicate-merge and dispatch rules, retest with an app that isn't already detected.
- **Autodesk Access (ODIS):** `AllowSystemContextInstall = "1"` lets updates install without admin.

## [1.4.3] - 2026-07-20

### Added
- Timed ad-hoc via `POST /api/v1/run-immy-service-new` + `updateTime` (`HH:mm`) documented in the
  software playbook.
- **Gotcha:** `suppressRebootsDuringBusinessHours` is independent of Force reboot — must be `false`
  for after-hours Force installs or reboots can still defer.

## [1.4.2] - 2026-07-20

### Changed
- Generalized wording: removed customer names, hostnames, and instance-specific operational anecdotes
  from `SKILL.md` and references.

## [1.4.1] - 2026-07-20

### Added
- End-to-end **software install / deploy playbook** (primary-user targeting, catalog check,
  installer ask-first, ad-hoc + ongoing, offline/reboot prompts).

## [1.7.0] - 2026-12-07

Brings the shared repo up to date with the working Immy skill (v1.6.9) and later runbooks
(software packaging, Azure tenant relink, wipe / Reset Windows, local admin rotation, workstation
stress testing, read-only digests). All additions are generalized: no credentials, client or tenant
names, person names, ticket numbers, or instance-specific ids.

### Added
- **Auth troubleshooting:** dedicated Entra app per integration; the Azure Object ID on the Immy
  person must be the enterprise application's service principal Object ID; diagnosis of
  403 `KnownTenantUserMissing`; Entra user sync matching by email can overwrite the mapping.
- **Target gate in the install/deploy playbook:** search by person *and* by computer name, union the
  results, and ask the operator when more than one machine matches.
- **Logged-in user vs online vs ApplyOnConnect**, and a **read-back of LocalMaintenanceTask**
  (`isConfigurationTask = false`, Runs Against Computers) before ad-hoc enqueue.
- **Dynamic Versions quick rules:** installer-helper one-liner, one return path, check
  `useDynamicVersions`, smoke before enabling, `$InstallerFile` in install scripts, debug order.
- **False "present" / Pass** detection (ARP DisplayName vs real EXE) and remediation pattern;
  `excludeFromMaintenance` foot-gun.
- **Proving a deployment exists:** per-id record reads, never bulk text windows, completeness before
  any absence claim, cross-tenant scope and tenant exclusion preferences.
- **Resolving a tenant by name:** skip inactive tenants, slug only as fallback, don't guess on duplicates.
- **Safe iteration:** dupe, change, prove on a lab computer, replace the original in place, delete dupes.
- Gotchas: opt-in Tag + Adhoc tasks, deployment notes endpoint, tag create `authorizedViewerTenants`,
  action logs endpoint, long child-process pipe deadlock, ad-hoc run history (latest ~100 across all
  computers), stalled ad-hoc queue, `primaryPersonId` field name.
- New references:
  - `references/software-packaging.md`
  - `references/admin-accounts-and-rotation.md`
  - `references/wipe-reset-windows.md`
  - `references/remote-checks-and-file-retrieval.md`
  - `references/read-only-digests.md`
  - Azure tenant link / user sync / primary person section in
    `references/tenant-onboarding-and-deployments.md`
- New example scripts: `scripts/Configure-BranchCacheDisabled.ps1`,
  `scripts/Download-Installer-Resumable.template.ps1`, `scripts/PrinterLogic-Refresh.template.ps1`.

### Changed
- Scrubbed remaining instance-specific leftovers from the tip: provider-link ids, MSP owner tenant id,
  a customer tenant id in a deployment template, real session/computer/task/script ids in examples, a
  client code in a detection example, the operator's name, and a local laptop file path.

## [1.6.0] - 2026-07-22

### Added
- **Dynamic Versions playbook** (sampled 200 Global category-9 scripts; strategy sanity on 500):
  decision tree for shared Function helpers (`Get-DynamicVersionFromInstallerURL`,
  `Get-DynamicVersionsFromURL`, `Get-DynamicVersionsFromGitHubUrl`, UriRedirect, SourceForge,
  AppInstaller, Microsoft LinkID, etc.), return envelope (`Versions = @(New-DynamicVersion …)`),
  named-capture conventions (`Version`/`Uri`/`FileName`/`Architecture`), helper parameter
  cheat-sheet, `$SoftwareName` / `$DownloadURL` binding notes, authoring checklist, anti-patterns.
- Confirmed **`scriptExecutionContext = 4` on every Global DynamicVersions script sampled**
  (outside Swagger’s documented 0–3 string enum) — copy from a live DV script when creating one.
- Synced newer skill content into this repo (tenant onboarding/deployments reference, software
  detection triage, install playbook / post-session follow-up, etc.) — still env-var auth only;
  no tenant secrets.

## [1.4.0] - 2026-07-16

### Changed
- **Corrected the Global vs Local catalog semantics** (previously described backwards). `Global` is
  ImmyBot's shared/community catalog that syncs across *every ImmyBot instance* — writing there
  effectively **publishes your script to the public ImmyBot codebase**. `Local` is *your own
  instance's* catalog, private to your company. **Default to Local** for normal MSP work; only use
  Global when the explicit intent is a public contribution. "Reusable across *your own* tenants" is a
  separate axis — tenant visibility within Local (`visibleToAllTenants`), not Local vs Global.

### Added
- **Documented the built-in registry `*Should-Be` helper family** and the declarative combined-script
  idiom for registry config tasks — the preferred alternative to a hand-rolled `switch ($method)`:
  - `Get-WindowsRegistryValue -Path ... -Name ... [-IncludeDefaultProfile]` as the getter you pipe in.
  - `RegistryShould-Be` (HKLM, or auto-loops all user profiles on an `HKCU:` path) and `HKCUShould-Be`
    (all profiles + the Default profile) — both `$method`-aware (test → bool, set → apply).
  - `Get-WindowsControlRegistryValue` / `WindowsControlRegistryValueShould-Be` for named "Windows
    Control" settings.
  - These are **Metascript-context** helpers; ImmyBot aggregates multiple `*Should-Be` lines into the
    task's overall test result. No manual `reg load`/hive looping needed.

## [1.3.0]

### Added
- "Runs Against" selector gotcha: default deployments to Computers, and note that config/maintenance
  tasks can't deploy standalone.

## [1.2.0]

### Added
- DevExtreme `/dx` scale patterns and an action-first weekly reporting path: `requireTotalCount=true`
  (not the date filter) is the timeout culprit on wide `maintenance-actions/dx` windows; group/filter
  on integer enum fields (`actionType`/`result`), not the `*Name` strings (which 500); `actionType`/
  `result` enum maps; day-windowed, `NoAction`-excluded weekly reporting (~7 calls/week vs 14k).

## [1.1.0]

### Added
- PS7-only syntax (`??`, ternary, `?.`) fails to *parse* under ImmyBot's default Windows PowerShell
  5.1 context — with the `pwsh`-inside-`Invoke-ImmyCommand` workaround.
- Reading/updating a deployment's parameter overrides via the target-assignments API.
- Console-window focus-stealing bug for background GUI-automation processes (`pythonw.exe` fix).
- `POST /api/v1/scripts/run` hard ~120s gateway timeout, and the "submit-and-poll" restructure.
- "Onboarding" naming collision (ImmyBot's device-lifecycle term vs. generic onboarding).
- Install-time parameter baking: params written to disk at install don't update live until reinstall.

## [1.0.0]

### Added
- Initial ImmyBot skill for Claude Code: Azure AD OAuth2 auth, core concepts, gotchas, the REST API
  reference, and the PowerShell scripting guide (script categories/contexts, `Invoke-ImmyCommand`,
  built-in `*-Immy*` cmdlets, and real worked examples).
