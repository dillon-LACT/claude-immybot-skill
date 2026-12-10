---
name: immybot
description: This skill should be used when working with ImmyBot — an RMM/MSP automation platform. Covers calling the ImmyBot REST API (OAuth2 client-credentials auth, global/local script and software catalogs, maintenance sessions), creating Immy tenants and enrolling RMM devices without onboarding sessions, inventory-then-tenant-scoped deployments (LatestVersion / UpdateIfFound), the end-to-end software install/deploy playbook (identify via primary user, catalog check, upload/analyze, ad-hoc + ongoing deployments), software detection triage (SoftwareTable name/mode mismatches, Regex exact-match, read-only detection previews), post-session verification + Thread customer follow-up (@mentions from session results), proving whether a deployment exists (per-id records, cross-tenant scope, inactive tenants), safe iteration on live content (dupe, change, prove, replace in place), software packaging, API auth troubleshooting (403 KnownTenantUserMissing), Azure tenant links / user sync / primary person, entering-client local admin safety, Reset Windows wipes, remote checks and file retrieval, read-only digests, and writing ImmyBot PowerShell content (detection scripts, dynamic-version scripts, install/uninstall scripts, config/maintenance tasks with test-get-set, Invoke-ImmyCommand and other built-in Immy cmdlets). Trigger on "ImmyBot", "immy.bot", "create Immy tenant", "enroll from RMM", "inventory then deployments", "push a script to Immy", "install software", "deploy software", "check sessions", "timed install", "detection script", "detection failing", "software table name", "dynamic versions script", "does this tenant have a deployment", "KnownTenantUserMissing", "relink Azure tenant", "primary person", "dupe script", "package software", "wipe", "Reset Windows", "config task", "maintenance task", "Invoke-ImmyCommand", or RMM software-deployment automation.
version: 1.8.1
---

# ImmyBot

ImmyBot is an RMM automation platform (MSP-focused). Tenants run at `https://<subdomain>.immy.bot`.
Everything below was verified against live ImmyBot Swagger specs and APIs — not guessed from
general docs. See `references/` for the deep dives; this file is the map.

## Tenant onboarding + present-software deployments (new customer)

When asked to stand up Immy for a customer that already has devices in the MSP RMM — create
tenant → enroll without sessions → inventory → tenant-scoped deployments — follow
**`references/tenant-onboarding-and-deployments.md`**. Do not invent a parallel process.

Checklist (ask before **every** mutation; read-only discovery is fine):

1. **Identity invariant** — confirm `{Immy tenant name+id, provider-link name+id, RMM customer/site name+id, expected device count}` (+ hostname sample) before any customer-scoped write.
2. **Create tenant** — `POST /api/v1/tenants` (`name` unique, `ownerTenantId` = MSP, optional Azure `principalId`), then `PATCH /api/v1/tenants/activate/{id}`.
3. **Enroll without sessions** — **prefer Datto RMM** (your Datto RMM provider-link id): link the Datto site/client to the Immy tenant, then let agents sync. Confirm `linkedToTenantId` and that devices land under the right tenant with no onboarding sessions. Manual ImmyBot Agent PowerShell install (`.../powershell-install-script-with-onboarding` + `automaticallyOnboard=false`) is fallback only. Never paste raw install scripts into the skill/Slack/board. Pilot one device when using the script path.
4. **Inventory** — prefer `GET /api/v1/tenants/software-from-inventory/{tenantId}`. Refresh jobs need
   their own approval + completeness threshold before shortlisting.
5. **Deployments** — shortlist significant apps already in Immy (match by software id +
   Global/Local). Desired states are **not** interchangeable: `LatestVersion` (5) ≈ keep updated /
   install if missing; `UpdateIfFound` (7) ≈ update only where found. Tenant scope is typically
   `targetType = AllForTenant` + `tenantId`. Full deployment approval = manifest; read back after
   each create. Do **not** enqueue fleet sessions unless explicitly asked — but document whether
   saving the assignment will ride an existing schedule.
6. **Tracking** — Thread = operational source of truth; board card = status/time; Slack only if
   post-worthy and sanitized.

Label durable notes as `Observed` / `Swagger` / `read-back` / `Unresolved` (see the reference doc).

## Software install / deploy playbook (ALL software)

When asked to install software for named users or machines, follow this path — do not invent a
one-off process. Applies to **every** title (CAD apps, browsers, vendor tools, etc.).

1. **HARD GATE: find the user's machines by person AND by computer name, then ask the operator if
   there is more than one.** Run **both** lookups and **union** the hits. Neither one alone is enough.
   - **Person path:** resolve the Immy person (email / display name), then read the tenant's computers
     with per-id `GET /api/v1/computers/{id}` (list rows often omit `primaryPerson`). Keep every box
     whose primary person id/email/name matches.
   - **Computer-name path:** fuzzy hostname match (first name, last name, `HOME`, `LT`, initials, a
     tenant prefix). A PSA/Thread `search_immybot_computers` lookup is name-only, so use it here but
     never as the only check.
   - **Merge + dedupe** by computer id. Show the operator: id, hostname, online, primary person, and
     which lookup(s) matched.
   - **Exactly one** clear match: confirm once, then proceed.
   - **More than one:** **stop and ask the operator** which to target (or all). Do not silently pick
     the "obvious" hostname. If the request mentions home + office, always ask.
   - **Zero** after both lookups: only then say "not in Immy" / self-install / enroll.
   - A real miss looked like this: a name search found only the office PC (`PREFIX-FIRSTNAME20`); the
     home PC (`LASTNAME-HOME`) was online under the same primary person and was wrongly reported to the
     customer as not managed.
   - Keep primary users up to date. That hygiene is part of the workflow.
2. **Multiple computers for one user.** When both lookups return more than one (or the ticket says
   home + office), list them, compare last agent contact, and **ask the operator** which to run ad-hoc
   (or all). Call out stale check-ins (more than a few weeks) in that question. Never silently drop a
   second box or tell the customer it doesn't exist. An ongoing Person-targeted deployment can still
   cover both.
3. **Confirm each chosen target before enqueue.** After the operator picks, verify the last signed-in
   user / primary person match (or a short read-only endpoint check) on those machines only.
4. **Prefer person-targeted ad-hoc when it fits** — ad-hoc can target the **user**, not only the
   hostname. Still verify the active machine looks like that user’s daily driver first.
5. **Prefer hostname targeting when person records are stale risk.** If the tenant is **not** a
   solid Microsoft 365 directory shop (e.g. Google Workspace / manual user sync), Immy people can
   go stale when someone switches computers and nobody updates primary user. In those cases, target
   the **hostname** (computer) after confirmation — safer than a stale person link.
6. **Check Global and Local catalogs** for existing software. Prefer an existing **Global** title when
   it is already battle-tested by the ImmyBot community. **Custom / MSP-authored writes stay Local**
   unless the operator explicitly wants Global community publish.
7. **If software is missing — always ask before fetching an installer:** *“Should I go look for the
   installer, or do you have a link I should use?”* Only hunt after they say so; if they give a
   link/path, upload from that. Then Local upload → analyze / fast-create so Immy can generate
   detection/install scripts.
8. **If generated scripts look generic or wrong — fix them** (silent args, detection, complex
   vendor installers often need this). Smoke-test one machine when practical.
9. **Timed ad-hoc via `POST /api/v1/run-immy-service-new`** (not weekly `/schedules`, and not
   `scripts/run`). This enqueues maintenance sessions; returns **202** with an empty body when
   `sessionGroupId` is set. Populate exactly one of `computers` / `persons` / `tenants`.
   - **`updateTime`**: `"HH:mm"` 24-hour string. **Null / omit = start immediately.** With a time set,
     the session is queued for that clock time in `timeZoneInfoId` (e.g. `America/Los_Angeles`). If
     that time already passed today, it rolls to the **next day**. Requires SchedulesFeature.
   - **`rebootPreference`**: `Force` = `-1`, `Normal` = `0`, `Suppress` = `1`, `Prompt` = `2`.
   - **`offlineBehavior`**: `Skip` = `1`, `ApplyOnConnect` = `2`. Always confirm with the operator.
     **ApplyOnConnect is not "user logged in"**: it only waits for the *agent/machine* to connect, not
     for an interactive user session. See step 11.
   - **`desiredSoftwareState`**: usually `LatestVersion` = `5` for “install/update to newest.”
   - **Do not call `run-now`** if the intent is “configure for tonight / later.”
10. **`suppressRebootsDuringBusinessHours` — easy to get wrong, high impact.** The UI/default often
    leaves this `true`. That flag is **independent of `rebootPreference`**: even with **Force**,
    Immy can still defer reboots that fall inside the computer’s configured business hours. For
    after-hours Force installs (reboot before/after required), set
    **`suppressRebootsDuringBusinessHours: false`**. Leaving it `true` is a silent foot-gun — the
    session looks correctly Force-flagged but reboots may not happen when you expect. Always check
    this field before enqueueing. Put it in the skill checklist every time.
11. **Work that needs a logged-in user: don't fleet-blast blindly.** Anything that needs an
    interactive user (app toolset imports, User-context scripts, HKCU for the *active* session only,
    AppData for the signed-in user, UI automation, per-user profile writes that
    `Invoke-ImmyCommand -ContextString User` would skip) **fails when nobody is logged in**, even if
    the computer is online. Before enqueue:
    - Decide whether the task needs a logged-in user. If it does, **say so and confirm the window**
      with the operator.
    - Prefer machines that currently have an interactive session, or schedule for a time users are
      typically logged in, not early morning / overnight unless those machines stay logged in.
    - `offlineBehavior: ApplyOnConnect` does **not** fix "online, no user".
12. **Before any LocalMaintenanceTask ad-hoc run, read the task back.**
    `GET /api/v1/maintenance-tasks/local/{id}` and confirm `isConfigurationTask = false` and
    `maintenanceTaskCategory = Computer` when you meant **Runs Against: Computers**. If
    `isConfigurationTask = true`, **stop and fix it** (POST replace on
    `/api/v1/maintenance-tasks/local/{id}`; PUT/PATCH return 405) before enqueueing. A config task does
    not run as stand-alone computer maintenance: sessions sit Failed / Pending with no real TaskEnforce.
13. **Ongoing deployment** after the immediate need: target machine / user / tenant / group / tag so
    updates and new matching machines stay covered on later maintenance.
14. **Ask before blasting the fleet.** Enqueue one target first, confirm the queued session in the UI
    looks right (time, Force, offline behavior, business-hours suppress, **and** that a
    user-session-dependent task has a logged-in target), then clone the rest.
15. **Always follow up after sessions complete.** Do not leave timed/overnight installs as "queued and
    forgotten." See **Post-session follow-up (Thread)** below. Record session IDs when you enqueue,
    check results, **@mention each affected user** on the ticket with their outcome, log time, and move
    the ticket to QAQC (or keep it open on failures). Prefer scheduling that follow-up when you
    enqueue (next morning / after the last window). When a follow-up is armed (loop / ticket
    schedule), **proactively report** the Success/Failed counts to the operator.

Keep primary users and person↔computer links current; the playbook depends on them.

## App deploy stacks (example: Claude Desktop / Cowork)

Some apps only work when a stack of items is deployed together, not as a single software install.
For **Claude Desktop** (or enabling **Cowork**), required every time:

1. **Claude Desktop** (Global software, `LatestVersion`). Prefer SYSTEM / machine-wide MSIX
   provisioning so Cowork's VM service registers; a user-context `Add-AppxPackage` can leave Cowork
   missing.
2. **Virtual Machine Platform** (Global maintenance task "Virtual Machine Platform (Windows Optional
   Feature)", Enforce / Enable=true).
3. **Restart.** VMP (and often Cowork readiness) needs a real reboot. Plan `rebootPreference` with the
   operator; don't default to Suppress and forget. Prefer after-hours `Force` with
   `suppressRebootsDuringBusinessHours` set intentionally, or `Prompt` during the day.

Optional, when the user wants developer tooling: **Git**, **VS Code**. Look up the catalog ids on your
instance rather than hard-coding them.

Confirm targets, enqueue (or assign) the required pieces together, capture session IDs, and follow up
after the reboot. Pilot users at a tenant still get the full required stack even when a fleet rollout is
held.

## Post-session follow-up (Thread) — mandatory after deploy work

Customer-facing software installs (especially **timed overnight ad-hoc**) are not done when the
session is queued. Close the loop the next morning (or once sessions finish):

### When you enqueue (same day)

1. **Capture session IDs** in an **internal** Thread note + board activity (person → hostname →
   session id → scheduled local time). Timed `run-immy-service-new` returns **202 empty** when a
   `sessionGroupId` is used — look up the created sessions in Immy (or note IDs from the UI) and
   write them down immediately.
2. **Schedule the follow-up** so it is not forgotten:
   - **Preferred:** Thread `schedule_ticket` for the ticket owner the **next business morning** (or ~1h after
     the last install window) with a description like: *Check Immy sessions \<ids\>; @mention users
     with Success/Failed; QAQC or rerun failures.*
   - **Same-session / still running:** Cursor loop / reminder to re-check until terminal status.
   - Do **not** schedule a customer-visible “it worked” note blindly — the follow-up must read
     live session/action results first.

### When you check results

1. **Prefer known session IDs** — `GET /api/v1/maintenance-sessions/{id}` then actions via
   `/api/v1/maintenance-actions/dx` with `filter=[["maintenanceSessionId","=",id]]`.
   - `sessionStatus` / `executionStageStatus`: `0=Passed`, `1=Running`, `2=Failed`.
   - On actions: `result` `1=Success`, `2=Failed` — read `resultReasonMessage` on failures
     (timeouts, “no version found”, etc.).
2. **If IDs were lost** — query `/maintenance-actions/dx` in **narrow UTC hour windows**
     (`requireTotalCount=false`), filter client-side by `tenantName` / software display name, or
     by `computerId`. Do **not** pull multi-day windows in one call (timeouts). Filter out
     `actionType=0` (NoAction) when hunting installs.
3. **Map computer → person** via `GET /api/v1/computers/{id}` → `primaryPerson`
     (`displayName`, `emailAddress`). List endpoints often omit person fields — use per-ID GET.
4. **Thread customer reply with @mentions (per person, not one vague blast):**
   - `search_contacts` to resolve names already on the ticket when needed.
   - Customer-visible `add_ticket_note` (`is_internal: false`) — address **each** user by name and
     state **their** machine + outcome. Prefer **one note per person** when several people are on
     the ticket (clearer than one mega-reply).
   - **Mention gotcha (MCP):** blocked on no secondary-resource / mention tool — `@Name` in
     `add_ticket_note` is plain text (see thread-ticket-ops **@mentions**). Still use `@First Last`
     for readability; for a real Inbox ping, re-@ in Thread UI (or a proven secondary-resource path).
     `send_to_email` only when the operator explicitly asks.
   - **Success:** ask them to open/launch the app, confirm it looks good, and reply on the ticket
     if anything is wrong.
   - **Failed / partial (multi-machine user):** say we’re still fixing / ask to reschedule a rerun
     (same window when that was the prior plan); do **not** ask them to “verify the install” as if
     it succeeded. Include a short honest reason when it helps (timeout, detection miss) without
     dumping raw logs.
5. **Ticket hygiene:** `log_time_entry` for the check + follow-up; set status **QAQC** when
   successes are ready for customer validation (keep ticket open / Work in Progress if critical
   targets still failed — note failures internally and plan reruns).
6. **Board:** activity note with the same Success/Failed table; keep the card `in_progress` +
   weekly deliverable while hours should show on the grid.

### Why schedule from Immy output (not a fixed canned reply)

Immy session results are the source of truth. A scheduled Thread calendar entry (or agent reminder)
should trigger **“read sessions → draft @mentions from results → post”**, never a pre-written
“all good” message. Partial failures are common (timeouts, detection lag, offline apply-on-connect
still pending) — treat them explicitly.

## Auth (do this first)

ImmyBot API auth is **Azure AD OAuth2 client-credentials** — an app registration, not a user login.

```powershell
$tenantId     = $env:IMMYBOT_AAD_TENANT_ID
$clientId     = $env:IMMYBOT_CLIENT_ID
$clientSecret = $env:IMMYBOT_CLIENT_SECRET
$immyBase     = $env:IMMYBOT_BASE_URL   # e.g. https://yourcompany.immy.bot

$tok = (Invoke-RestMethod -Method Post -Uri "https://login.microsoftonline.com/$tenantId/oauth2/v2.0/token" -Body @{
    grant_type    = "client_credentials"
    client_id     = $clientId
    client_secret = $clientSecret
    scope         = "$immyBase/.default"
}).access_token
$headers = @{ Authorization = "Bearer $tok"; "Content-Type" = "application/json" }
```

Full copy-paste script: `scripts/Connect-ImmyBot.template.ps1` (reads from env vars — fill in your
own tenant's values, or point at a project that already has a filled-in copy).

### Dedicated Entra app + the Immy person mapping (403 `KnownTenantUserMissing`)

For automations, use a **dedicated Entra app registration** per integration, registered in Immy with a
limited role. Getting a token from Entra is only half of it: Immy maps the caller to an **Immy person**
(the API user) and applies that person's role.

- **The Azure Object ID stored on the Immy person must be the Object ID of the app's *enterprise
  application* (the service principal) in Entra ID**, not the app registration's Object ID (those are two
  different objects: Entra ID > Enterprise applications vs. App registrations). A mismatch gives
  **HTTP 403 `KnownTenantUserMissing`** on API calls even though the token request succeeded.
- **Diagnosis order for `KnownTenantUserMissing`:**
  1. Token request OK but API 403: look at the Immy person that represents the integration.
  2. Compare its Azure Object ID with the enterprise app's Object ID (service principal).
  3. Fix the Immy person, then re-run a simple read (`GET /api/v1/tenants`) and check the role.
- **Entra user sync can overwrite the mapping.** If an Entra *user* exists with the same email as the
  Immy person used by the app (for example a mailbox created for the integration), the next Azure user
  sync can match by email and replace the person's Azure Object ID with the user's, and the 403 comes
  back. Prevent it: keep the integration person's email different from any real Entra user, or remove the
  unused Entra user. After any fix, re-check API access once the next scheduled Azure sync has run.
- Never print client secrets or tokens. Store them in your password vault and inject them as
  environment variables.

**Discover the live API yourself** — every tenant's Swagger spec is authoritative and current
(enum fields often carry human-readable `x-enum-descriptions`):
```powershell
$sw = Invoke-RestMethod -Uri "$immyBase/swagger/v1/swagger.json" -Headers $headers
$sw.paths.PSObject.Properties.Name | Sort-Object          # every route
$sw.components.schemas.<SomeEnum>                          # enum meanings, in plain English
```

## Core concepts

- **Global vs Local catalog** (`DatabaseType`) — this is NOT "shared across your tenants vs one
  tenant." **Global = ImmyBot's shared/community catalog that syncs across *every ImmyBot instance*;
  writing there effectively publishes your script to the public ImmyBot codebase. Local = *your own
  instance's* catalog (your MSP), private to your company.** Most entities (scripts, software,
  maintenance tasks, media) exist in both `.../global` and `.../local` route trees with parallel shapes.
  **Default to Local for anything you write** — normal MSP work (a registry fix, a config task, a
  detection script, a client remediation) is Local, and that's correct; Local is not "wrong" or
  "siloed." **Don't create in / migrate to Global unless the explicit intent is to publicly contribute
  the script to the shared ImmyBot community catalog.** "Private vs reusable across *your own* tenants"
  is a *separate* axis — tenant **visibility within** your Local catalog (`visibleToAllTenants`), not
  Local vs Global. The create response doesn't echo `visibleToAllTenants` back, so verify via
  `GET /api/v1/scripts/local/{id}/authorization`. When in doubt, Local.
- **Scripts** are the atomic unit. A `Script` has: `name`, `action` (the PowerShell/CMD body — **field
  is `action`, not `scriptContent`**), `scriptLanguage`, `scriptExecutionContext`, `scriptCategory`,
  `timeout`, `outputType`.
- **Software** is a higher-level entity that *wires scripts together*: a detection method/script, an
  install/uninstall/upgrade/repair script, an optional test script, and optionally a dynamic-versions
  script + download-installer script instead of static versions.
- **Maintenance Tasks** (shown as "Config Tasks" in the UI when `isConfigurationTask` is true) wire up
  to three scripts — test / get / set — often all three pointing at *the same script*, which branches
  internally on an implicit `$method` variable (`"test"`, `"get"`, `"set"`). See the built-in
  hibernation-style example in `references/scripting-guide.md`. **For registry-only config tasks,
  don't hand-roll that `switch ($method)` — use the built-in `$method`-aware `RegistryShould-Be` /
  `HKCUShould-Be` helpers (Metascript context)**, which collapse test/get/set into a few declarative
  lines and auto-fan-out HKCU across all user profiles + the Default profile. See
  `references/scripting-guide.md` ("PREFER the built-in `*Should-Be` helpers" section).
- **Invoke-ImmyCommand** is the bridge: Metascript-context code (runs on the ImmyBot backend, has
  access to `Get-ImmyComputer`, tenant data, etc.) hands a scriptblock to `Invoke-ImmyCommand` to
  actually execute *on the target endpoint*. Use `$using:` to pass variables across that boundary,
  exactly like `Invoke-Command`. Full verified parameter list in `references/scripting-guide.md`.
- **"Onboarding" is ImmyBot's own term for a *device* lifecycle state** — a new/reimaged computer
  being brought under management for the first time (`NeedsOnboarding` status, the onboarding
  wizard, `set-to-needs-onboarding`/`skip-onboarding` endpoints, `onboardingOnly` on tasks). If your
  own project also uses the word "onboarding" for something else (e.g. onboarding a *person* into
  apps/accounts), these are unrelated concepts that happen to share a name — don't reach for
  ImmyBot's onboarding-flow endpoints just because your task is also called "onboarding." A
  `MaintenanceTask`/`Software` deployment with `onboardingOnly: false` runs through completely
  normal maintenance-session mechanics, with no connection to the device-onboarding feature at all.

Read `references/scripting-guide.md` before writing any ImmyBot script — it has the full
`ScriptCategory`/`ScriptExecutionContext` semantics, the verified `Invoke-ImmyCommand` signature, all
43 built-in `*-Immy*` cmdlets, and worked examples (detection, dynamic-versions, config task).

**Dynamic Versions (category 9)** — prefer existing Global software with a working DV script; when
authoring Local, **call a shared `Function` helper** (`Get-DynamicVersionFromInstallerURL`,
`Get-DynamicVersionsFromURL`, `Get-DynamicVersionsFromGitHubUrl`, etc.) instead of hand-rolling
HTTP/regex. Copy `scriptExecutionContext = 4` from a live DV script (not Metascript `2`). Full
decision tree, helper params, return envelope, and named-capture conventions live in
`references/scripting-guide.md` → **Dynamic Versions playbook**.

Quick rules (from later packaging and messenger-style title work):
- **DV script never runs and "latest" equals the ImmyBot Agent version?** Check the deployment's
  `providerLinkIdForMaintenanceItem`; clear it to `null` (see scripting-guide → Dynamic Versions gotcha).
- **Stable direct MSI/EXE URL:** `Get-DynamicVersionFromInstallerURL '<url>'` is the preferred one-liner
  (about 42–47% of a 200-script Global sample were installer-helper one-liners). Don't point the
  page-scrape helper `Get-DynamicVersionsFromURL` at a bare binary URL.
- **One return path.** Never call a helper and then `return @{ Versions = @() }`. The empty second
  return wins and the script resolves zero versions.
- **Check `useDynamicVersions` before rewriting a versions script.** A linked DV script does nothing
  while the flag is `false`, and the static catalog can lag the vendor (the catalog topped out at an old
  version while the live CDN installer was newer). With `LatestVersion`, detection that is at or above
  the stale catalog max lets the session **Pass / no-op**.
- **Smoke before enabling.** Run the DV script in the Script Editor until it returns at least one
  `Version` + https `Url` that matches the live vendor channel. Only then set `useDynamicVersions = true`.
- **When DV is on, the install script runs `$InstallerFile`** (Immy's downloaded local path), not a
  second hardcoded CDN URL. Keep vendor MSI properties / silent flags.
  ```powershell
  Start-Process msiexec -ArgumentList @('/i', "`"$InstallerFile`"", '/qn') -NoNewWindow -Wait
  ```
  A hardcoded URL is only for static (non-DV) titles.
- **Debug order when "DV isn't updating":** flag on? → Script Editor smoke → right helper for the
  source shape → scrape regex / redirects / arch → install and detection last.
- Never embed credentials or cookies in a DV script body.

Read `references/api-reference.md` before calling the REST API — it has pagination/filter query params,
the script-push pattern, ad-hoc script execution, maintenance-session rerun/status endpoints,
local-software PATCH, and `run-immy-service-new` phase flags (`detectionOnly` / `inventoryOnly` / etc.).

## Software detection triage (false “missing” installs)

When impact reports / sessions say install/repair because software “wasn’t installed yet,” but operators
suspect it **is** installed — check detection before reinstalling:

1. **Read the software record** — `GET /api/v1/software/local/{id}` (or global). Note
   `detectionMethod`, `softwareTableName`, `softwareTableNameSearchMode`, `upgradeCode`.
2. **Read endpoint inventory** — `GET /api/v1/computers/{computerId}/detected-computer-software`.
   Compare installed `softwareName` rows to `softwareTableName`. If inventory shows the real app name
   but detection is pointed at a different string, Immy will keep trying to install.
3. **`SoftwareTable` + `Contains` is a substring trap.** Example (verified live): table name
   `UNIFI` with Contains also matches **Chaos Unified Login** (`Unified` contains `unifi`). Prefer
   **`softwareTableNameSearchMode = Regex`** with an anchored pattern, e.g. `(?i)^UNIFI$`, when the
   display name must be exact (case-insensitive). Wrong table name is worse — e.g. detecting
   `Content Catalog` while inventory says `UNIFI` → fleet-wide false missing.
4. **Patch local software** — `PATCH /api/v1/software/local/{id}` with
   `UpdateLocalSoftwareRequestBody` (replace-style: send current fields + the detection fix;
   include `*ScriptType` `Global`/`Local` for script refs). Read back `softwareTableName` + mode.
5. **Preview before fleet** — do **not** enqueue installs to validate detection. Run a **read-only**
   Metascript via `POST /api/v1/scripts/run` (`scriptExecutionContext = 2`) that
   `Invoke-ImmyCommand`s uninstall-key enumeration and applies the **same** regex/logic. Confirm
   `WouldDetect=true` and that near-miss names are excluded. Optionally use
   `run-immy-service-new` with `detectionOnly: true` (no install) — see api-reference.
6. **Then install on a pilot** — `POST /api/v1/run-immy-service-new` with
   `maintenanceType: LocalSoftware` (or Global), `maintenanceIdentifier: "<softwareId>"`,
   `desiredSoftwareState: LatestVersion`, `computers: [{ computerId }]`, null `updateTime` for now.
   Returns **202** empty when `sessionGroupId` is set — resolve session via
   `/maintenance-sessions/dx` filtered by `computerId` (newest), then poll
   `/maintenance-sessions/{id}` + `/maintenance-actions/dx`.

Full field notes: `references/scripting-guide.md` (Software entity). Wire examples:
`references/api-reference.md` (PATCH software + run-immy flags + session lookup).

## False "present" / Pass (display-name detection)

The triage section above covers **false missing**. The inverse bites Local software too: Immy
**Passes / skips** because detection says the title is installed when the app is broken on the desktop.

Typical symptom: the shortcut opens Windows Installer asking for the source MSI (a vendor CDN path
moved, and the old one returns 404). The uninstall registry still shows the DisplayName, so
`SoftwareTable` / ARP DisplayName detection reports **present**, even though the EXE is gone or the
entry is only an advertised install.

**Detection rule (especially MSI / Electron wrappers):** don't rely on DisplayName alone when users can
hit an MSI repair/source dialog. Detect installed only when a real binary (or ProductCode **plus** files)
exists:
1. `Test-Path` on the known EXE, and/or
2. the EXE file version / `Get-Package`, and/or
3. UpgradeCode/ProductCode **plus** file presence.

Return not-installed (`$null`) when ARP or the Start menu entry exists but the EXE is missing. That
forces Install or Repair instead of a silent Pass. ARP `DisplayVersion` can also be a non-numeric label
(for example `desktop`); normalize it or read the EXE file version so `LatestVersion` compares sanely.

**Remediation pattern (not fleet-default uninstall-on-any-fail):**
1. Fix the master software record once (correct URL / DV / install script).
2. For broken machines, run a device-scoped **repair/reinstall**.
3. Tighten detection (EXE present) so `LatestVersion` won't no-op.
4. Pilot a few production devices before any tenant-wide push.
5. Full uninstall-then-install only if repair still leaves an MSI source prompt.

**Exclude-from-maintenance foot-gun:** lab/test machines may have `excludeFromMaintenance = true`, which
also blocks ad-hoc runs. Clear it only with approval, then **restore** the prior setting afterward.

## Proving a deployment exists (per-id records, never bulk text windows)

Before concluding whether a tenant has a software or task deployment:

1. Resolve the tenant (name + id). Search **both** the Global and Local software catalogs for the name
   and aliases. Keep each software id paired with its catalog: the assignment's database type is
   separate from the software's catalog identity.
2. A supplied deployment URL is the starting point: read
   `GET /api/v1/target-assignments/{id}?databaseType={type-from-URL}`. Verify tenant, software/task
   identity and catalog, exclusions, desired state, target/filter, and relevant parameters from that
   individual record.
3. Bulk assignment dumps can *discover* candidate ids, but never attribute software, tenant, desired
   state, or filters using regex or nearby text. Neighboring fields may belong to another assignment.
   If a parser fails (PowerShell `ConvertFrom-Json` breaks on JSON keys that differ only by case), use a
   parser that preserves object boundaries, or targeted per-id reads. Never use text windows as proof.
4. Follow candidate ids with individual record reads, using the correct assignment database type. If
   unknown, check both stores.
5. **Before any "no deployment" claim**, verify discovery completeness (pagination, scope), both
   software catalogs, and all potentially applicable assignments: tenant-specific **and** broader /
   filter-based / **cross-tenant** ones. Incomplete enumeration means "not verified", not "missing".
   Excluded or disabled assignments still exist; report that distinction.
6. Inventory counts show installation detections only. Zero or partial detections don't prove there is
   no deployment, and an assignment doesn't prove a successful install. Report configuration and
   observed install results separately.
7. Keep the client install distinct from vendor-side configuration (for example drive mapping); capture
   flags like `DoNotMapInitialDrives` when relevant.
8. Don't publish an absence claim in documentation until these checks pass. On correction, remove the
   inaccurate wording and link the verified deployment.

**Cross-tenant scope:** cross-tenant ("All tenants") deployments and schedules apply only to tenants
that are **not** opted out by a tenant preference (`GET /api/v1/preferences/tenants/{tenantId}`:
`excludeFromCrossTenantDeployments`, `excludeFromCrossTenantSchedules`). The exclusion also blocks
cross-tenant **tag** deployments. Child tenants are reached by a parent-tenant deployment only when
`propagateToChildTenants = true`. Use `POST /api/v1/target-assignments/target-preview` to prove what a
deployment actually reaches.

## Resolving a tenant by name

```python
rows = [t for t in get("/api/v1/tenants") if t.get("active", True)]   # skip inactive tenants
hits = [t for t in rows if key(t.get("name")) == key(name)]          # exact name, case/spacing ignored
if not hits and slug:                                                # slug only as a fallback
    hits = [t for t in rows if (t.get("slug") or "").lower() == slug.lower()]
tenant_id = int(hits[0]["id"]) if len(hits) == 1 else None           # duplicates: don't guess
```
- **Inactive tenants are skipped.** Old or retired tenants can share a name or slug with the live one,
  and assignments left on inactive tenants show up in bulk scans.
- A short code alone (for example the parenthetical suffix) is not the full tenant name. Match the full
  name, or pin the tenant id in configuration.
- If two active tenants match, return nothing and ask, rather than picking one.

## Safe iteration on live Immy content (dupe, change, prove, replace in place)

For any change to an existing script, task, or software item that needs iteration:
1. **Dupe:** create a new Local copy of the item (copy the body, keep it unassigned / inactive).
2. **Change:** make the edits on the copy, never on the live original.
3. **Prove:** test the copy on a designated lab computer (one device), read the session/action logs,
   and check the device state. Don't burn another full run on the unchanged original after a known
   failure.
4. **Replace the original in place:** write the proven body into the original item so every existing
   deployment/assignment keeps pointing at it. Don't rescope or recreate deployments.
5. **Delete the temporary duplicates** (and any temporary versions).

Lab computers can have stale duplicate records with the same hostname (for example an old unlicensed,
offline copy). Confirm the tenant, the computer id, and that it's online before enqueueing.

## Reference map

| Topic | File |
|---|---|
| REST API details, sessions, `/dx` grids, tags, action logs | `references/api-reference.md` |
| PowerShell content, Dynamic Versions, `*Should-Be` helpers | `references/scripting-guide.md` |
| New-customer tenant, enroll, inventory, tenant deployments, Azure link / user sync / primary person | `references/tenant-onboarding-and-deployments.md` |
| Packaging a title (detection, DV, install, uninstall, download installer, lab test) | `references/software-packaging.md` |
| Entering-client local admin safety + managed-admin password rotation | `references/admin-accounts-and-rotation.md` |
| Reset Windows (wipe) via provisioning package | `references/wipe-reset-windows.md` |
| Read-only remote checks, stress-test logging, quiet file retrieval | `references/remote-checks-and-file-retrieval.md` |
| Read-only morning digests (overnight sessions, new deployments) | `references/read-only-digests.md` |
| Generic example scripts | `scripts/` |

## Gotchas (bite people every time)

- **`suppressRebootsDuringBusinessHours` vs Force reboot.** Setting `rebootPreference` to Force does
  **not** override this flag. If suppress-during-business-hours is `true`, after-hours Force jobs can
  still defer reboots. For intentional Force before/after installs, set it `false` and verify on the
  queued session. (Caught live on a timed `run-immy-service-new` ad-hoc — UI defaults often leave it on.)
- Timed ad-hoc installs use `POST /api/v1/run-immy-service-new` with `updateTime` (`HH:mm`), not
  weekly `/schedules`, and not immediate `scripts/run`. Null `updateTime` = run now.
- **After any timed/overnight deploy: follow up.** Record session IDs at enqueue time; next morning
  (or via Thread `schedule_ticket` / agent reminder) read session+action results, @mention each
  user with Success vs Failed, log time, QAQC. Never post a canned “all good” before reading Immy.
- Script body field is `action`, not `scriptContent`.
- List-style GET endpoints (e.g. `maintenance-sessions?computerId=X`) return the HTML SPA instead of
  JSON — only per-ID GETs (`/maintenance-sessions/{id}`) work through the API.
- **`/maintenance-actions/dx` OR filters across multiple `maintenanceSessionId`s → 500.** One session
  per call. Wide multi-day pulls time out — use hour/day windows with `requireTotalCount=false`.
- Computer **list** responses often omit `primaryPerson`; use `GET /api/v1/computers/{id}` for
  displayName/email when drafting Thread @mentions.
- Raw API JSON serializes enum fields (`scriptCategory`, `scriptExecutionContext`, etc.) as **integers**,
  and those integers do **not** reliably match the declaration order shown in the Swagger enum
  description. Don't compute an enum's integer from its position in the doc — fetch a real existing
  script/task of the category you want and copy its integer, or use the `Filters=field==N` query to
  probe (see `references/scripting-guide.md` for confirmed mappings).
- PS5.1 `Expand-Archive` requires a `.zip` extension — copy `.whl`/other archive files to a temp `.zip`
  first.
- `Set-Content -Encoding UTF8` on PS5.1 adds a BOM. If a downstream file parser (Python `.env`, a
  `._pth` file, etc.) chokes on the first line, write with
  `[System.IO.File]::WriteAllText($path, $content, [System.Text.Encoding]::ASCII)` instead.
- `useScriptParamBlock=true` on a maintenance task only works when its Set script's execution
  context is `Metascript` — fails on `System`-context scripts (needed for filesystem/registry work
  on the endpoint) with "param blocks can only be used with metascripts." For System-context
  scripts, declare the task's `parameters[]` explicitly instead; they arrive as pre-set
  script-scope variables (no `param()` block needed) — see `references/api-reference.md`.
- **When creating a stand-alone maintenance task, the "Runs Against" selector is the single
  easiest thing to get wrong, and ImmyBot is unforgiving about it.** The four radio options map to
  the target/type fields: **Computers** (`maintenanceTaskCategory = Computer`,
  `isConfigurationTask = false`, UI says "This is a normal maintenance task") is a normal task that
  runs on the endpoint — the correct default for almost everything (registry/filesystem work,
  enforcing settings, running a script on machines). **Cloud** = `Tenant`, **People** = `Person`
  (task runs against the tenant/person, not a device). **Software (Configuration Task)** sets
  `isConfigurationTask = true` and attaches the task to a *Software* item so it can inject
  runtime/parameter configuration into that software's install — it's more complex and only correct
  when you are *specifically* parameterizing an installer. **The trap:** a Configuration Task is
  *not* selectable on the Edit Deployment page and can't be deployed on its own — it only fires when
  its associated Software is detected/installed on the machine (per ImmyBot's own docs). So a task
  you meant to run everywhere, marked as a config task, will silently never run as a normal
  deployment. Rule of thumb: **unless the task exists to inject runtime parameters for an installer,
  pick Computers.** Common miss: creating a normal task as *Software (Configuration Task)* when it
  should have been *Runs Against: Computers*, so it never deploys on its own. When in doubt, choose
  Computers.
- `GET /api/v1/computers` uses plain `name`/`tenantId` query params, not the `Filters=` Sieve
  syntax that `/scripts` and `/software` use — check each route's own params in Swagger.
  **Gotcha:** `?tenantId=` is unreliable in practice — always filter the list client-side on
  `.tenantId` before trusting scope. The unfiltered list is often **incomplete / not a full
  fleet dump** — for “online machines in tenant X,” prefer Thread MCP `search_immybot_computers`
  (`tenant_id` + `online`) or per-name lookups, then `GET /api/v1/computers/{id}`.
- **Per-ID computer GETs use `computerName`, not `name`.** List/search payloads often expose
  `name`; `GET /api/v1/computers/{id}` returns `computerName` (plus `isOnline`, `tenantId`,
  `primaryPerson`, …). Don’t assume one property name everywhere.
- **SoftwareTable `Contains` ≠ exact name.** Substring matches cause false positives
  (`UNIFI` ⊆ `Chaos Unified Login`). For exact display-name detection use Regex
  `(?i)^DisplayName$` (or UpgradeCode/ProductCode when MSI identity is stable).
- **False missing installs are often detection, not package.** If inventory already has the app
  under the real name but sessions keep Install/Repair-missing, fix `softwareTableName` /
  search mode (or custom detection) before blasting reinstalls.
- New-customer tenant / enroll / inventory / tenant deployments: see
  **Tenant onboarding + present-software deployments** above and
  `references/tenant-onboarding-and-deployments.md`.
- `POST /api/v1/scripts/run` lets you test a script/task against a computer with parameter and
  variable overrides (e.g. simulate `$method`) without deploying anything — see
  `references/api-reference.md`. For anything unproven, prefer a strictly read-only preview variant
  rather than trusting `-WhatIf`.
- Detection/version scripts commonly run `scriptExecutionContext = Metascript` and reach onto the
  endpoint via `Invoke-ImmyCommand { ... } -Verbose`, returning a version string (or `$null` if not
  installed) — not a boolean. See the Chrome / store-app detection examples in
  `references/scripting-guide.md`.
- **`POST /api/v1/scripts/run` has a hard ~120s gateway timeout** (observed as `504 Gateway Timeout` /
  `stream timeout`). It's a synchronous streaming call that blocks until the script finishes. For
  anything that legitimately runs longer (DISM/SFC, big cleanups), **don't use `/scripts/run` for the
  full Set path**: pilot with a real maintenance session and poll
  `GET /api/v1/maintenance-actions/{actionId}/logs`. Full pattern in `references/api-reference.md`.
- **Opt-in / multi-hour repair tasks: Tag + Adhoc, not Required.** Prefer `targetType = Tag` +
  `targetEnforcement = Adhoc` so techs tag a machine, run now, then remove the tag. A `test()` that
  returns "compliant" skips Set even when a tech opted in. For pure opt-in tools, `test` should return
  `$false`, and fleet safety comes from Tag + Adhoc (never flip to Required or a broad schedule without
  explicit fleet-impact approval).
- **Deployment notes are a separate endpoint:** `POST /api/v1/target-assignments/{id}/notes` with
  `{ "notes": "..." }` (not PUT/POST on the assignment, which returns 405).
- **Tag create requires `authorizedViewerTenants`** (an empty array is fine) even when
  `visibleToAllTenants = true`. Omit it and create returns 400.
- **Action console output:** `GET /api/v1/maintenance-actions/{actionId}/logs`. Script `Write-Host`
  lines land in `displayEvents[].payload`. A bare `GET .../maintenance-actions/{id}` often returns the
  HTML SPA, not JSON.
- **Long System-context child processes:** don't `ReadToEnd()` stdout and then stderr (pipe deadlock).
  Redirect both streams to temp files (or drain them concurrently), heartbeat sparingly, and keep Immy
  logs short. Dumping whole `dism.log` / CBS tails floods the session UI.
- **Logged-in user is not computer online is not ApplyOnConnect.** User-context / interactive-profile
  work fails when no interactive user is logged in. Machine online + ApplyOnConnect only covers agent
  connectivity. Don't "run it right now" across a fleet early in the morning or overnight unless those
  machines are known to stay logged in.
- **Runs Against: Computers is the default.** Before every ad-hoc enqueue of a LocalMaintenanceTask,
  GET the task and refuse if `isConfigurationTask` is still true. A task left as a Software
  Configuration Task sat overnight with sessions Failed / Pending and no real TaskEnforce until it was
  flipped to Computers.
- **Ad-hoc run results:** `/api/v1/adhoc-script-runs/dx` (sorted by `createdAt`) lists only the latest
  ~100 runs across **all** computers, so your run can be buried when other machines are active. Match on
  a marker string your script prints, and filter by computer id.
- **Ad-hoc queue can stall** (script accepted, never runs). Don't re-post blindly, which starts
  duplicates. Wait a few minutes, then try `run-adhoc-metascript` / `Invoke-ImmyCommand`.
- **Setting a computer's primary person:** `POST /api/v1/computers/{id}/update-primary-person` with
  `{ "primaryPersonId": <personId> }`. Sending `{"personId": ...}` returns **204 with no error and
  changes nothing**, or clears an existing primary person. A correct call returns 200 with the person
  record. Always read the computer back.
- **Primary person is sticky.** Immy doesn't overwrite a primary once set; only "last logged-on user"
  changes. Prove it by setting it, running a maintenance session with reboots suppressed (inventory runs
  at the top of every session), and reading it back. Move a computer between tenants with
  `POST /api/v1/computers/change-tenant` `{ "targetTenantId": .., "computersToMove": [..] }`. Details and
  the Google Workspace person-matching approach: `references/tenant-onboarding-and-deployments.md`.
- **Chat / PSA install gateways can report false success.** If a chat agent hands requests to an
  install gateway that calls Immy, the chat platform may tell the agent "went well" even when the gateway
  returned a non-2xx with an error message. Verify in Immy (session status and detected software), never
  in the chat. When testing: the chat sign-in identity decides which contact and tenant the gateway
  searches, so keep the test computer in one test tenant under the test person; PSA duplicate-merge rules
  can fold repeat test tickets together and dispatch rules can assign them to real techs, so vary the app
  and exclude the test company; pick a retest app that isn't already detected on the machine.
- **Autodesk Access updates without admin:** set `HKLM\SOFTWARE\Autodesk\ODIS`
  `AllowSystemContextInstall` = `"1"` (REG_SZ). Updates then install without an admin prompt (pilot
  verified). The "keep it updated" auto-update opt-in at the end of an update still asks for admin; that's
  a separate setting.
- **Run API calls from `pwsh` (PowerShell 7+), not legacy `powershell.exe` (5.1).** Windows PowerShell
  5.1 can hang indefinitely on `ConvertTo-Json -Depth 20` for otherwise trivial objects — the request
  never leaves the machine. The same payload runs immediately in `pwsh`. If a GET-mutate-POST script
  "hangs" with no error, check which binary is running before debugging the network.
