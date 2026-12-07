# Software packaging runbook (Local software)

Package one Windows title as **Local** Immy software (detection, dynamic versions, silent install,
uninstall, and a download installer when needed), prove it on a lab computer, then assign it only to the
intended target.

Anything marked **UNVERIFIED** should be checked against a live session before you rely on it.

## 0. Fill in for this title

Fill every row from a live Immy read before you create software or assign anything.

| Field | This title |
|---|---|
| App name (ARP DisplayName) | |
| Vendor / source | |
| Official installer URL | |
| Installer type (MSI / EXE / Install4j / MSIX) | |
| Lab computer (name, Immy id, tenant) | |
| Production target (name, Immy id, tenant) | |
| Who said go, and when | |

## 1. Hard rules

1. **Dupe, change, prove, then replace.** Don't edit a production Local software record in place to try a
   package. Create new Local scripts and a new Local software item, prove them on the lab computer, and
   only then point a target at them (or replace the original in place after that proof). See SKILL.md
   "Safe iteration on live Immy content".
2. **Lab first, always.** Prove install, detection, uninstall, and reinstall on a designated lab computer
   in the MSP's own tenant before any Required assignment on a client machine.
3. **Watch for duplicate lab records.** A lab hostname can exist twice (for example a stale, unlicensed,
   offline record). Confirm the tenant, the computer id, and that it's online before enqueueing.
4. **MSP-authored software stays Local.** Don't publish to the Global catalog unless a human explicitly
   asks for a community publish. Search both Global and Local catalogs first so you don't duplicate an
   existing title.
5. **One target after the lab passes.** Production assignments are computer-targeted (or another
   explicitly approved scope), never a whole tenant or "all workstations", unless a human named that
   scope.
6. **No secrets in scripts, tickets, chat, or docs.** Installer URLs are fine. Passwords, app ids that act
   as keys, authorization codes, and tokens are not.
7. **Throttle the Immy API** (about 1.5 s per call; honor 429 / Retry-After).

## 2. Patterns to copy (don't freestyle)

Copy a live Local title that already does what you need. Use **string enum names** on create/update
payloads; integer mappings are easy to get wrong.

| Piece | Pattern | Why |
|---|---|---|
| Dynamic versions, stable direct EXE/MSI URL | `Get-DynamicVersionFromInstallerURL '<url>'` | Preferred helper for a stable installer URL. Smoke it until it returns at least one `Version` + `Url` **before** setting `useDynamicVersions = true`. |
| Install (when dynamic versions is on) | System-context PowerShell that runs Immy's `$InstallerFile` with silent flags | When DV is on, Immy downloads the file and sets `$InstallerFile`. Don't hardcode the download URL again. |
| Detection for a short ARP name | `softwareTableName = '(?i)^<name>$'`, `softwareTableNameSearchMode = Regex`, `detectionMethod = SoftwareTable` | Anchored regex avoids substring hits. |
| Detection where ARP can lie | EXE `Test-Path` / file version (custom detection script) | Advertised or ghost installs keep the ARP DisplayName; see SKILL.md "False present / Pass". |
| Uninstall (generic) | Metascript `Detect-Software` then `Uninstall-Software -DisplayName $SoftwareName` | Don't reuse an "Uninstall MSI By UpgradeCode" script unless the app is actually an MSI with an upgrade code. |
| Download installer (slow or cut vendor downloads) | System context, `$URL` to `$InstallerFile`, resumable HTTP Range chunks with retries, size from `Content-Range`, Authenticode check | Immy's built-in download is one BITS connection plus a WebClient fallback with a ~100 s timeout. See `scripts/Download-Installer-Resumable.template.ps1`. |
| Upgrade strategy | `UninstallInstall` | Safer for installers that don't reliably upgrade in place (including some Install4j EXEs). |

**Script create** (`POST /api/v1/scripts/local`): required `name` and `action`. Send
`scriptLanguage = PowerShell`, `ownerTenantId = <mspOwnerTenantId>`, and:

- Install: `scriptCategory = SoftwareVersionAction`, `scriptExecutionContext = System`
- Uninstall: `scriptCategory = SoftwareVersionAction`, `scriptExecutionContext = Metascript` when using
  `Uninstall-Software` / `Detect-Software`; `System` if calling an uninstaller EXE directly
- Dynamic versions: `scriptCategory = DynamicVersions`; copy `scriptExecutionContext` from an existing
  working DV script (observed integer `4`; string payloads may use a read-only metascript context name)
- Download installer (only when needed): `scriptCategory = DownloadInstaller`,
  `scriptExecutionContext = System`, `timeout = 3600`

**Software create** (`POST /api/v1/software/local`): link those script ids, set detection, set
`useDynamicVersions = true` only after the versions script smokes, choose the upgrade strategy, set
`ownerTenantId = <mspOwnerTenantId>`.

**Visibility:** when a title shouldn't be visible to every tenant, set `visibleToAllTenants = false` and
`authorizedViewerTenants` to only the client tenant that will use it. Keep the MSP owner tenant so the
lab computer can still run it. Confirm with `GET /api/v1/software/local/{id}/authorization` (the create
response may not echo visibility).

## 3. Procedure

### 3.1 Search first
Search Global and Local software (names, `softwareTableName`, notes) and Local/Global scripts. If a good
title already exists, use it. Inventory detections are not a package: you can't assign an ARP row.

### 3.2 Choose the installer and version source
Prefer a stable vendor URL. For dynamic versions:
1. Write a DV script that calls `Get-DynamicVersionFromInstallerURL` on that URL.
2. Smoke-test it (Script Editor or an equivalent read-only run) until you get at least one version object
   with `Version` and `Url`.
3. If the helper can't read a version from the file (some unversioned EXEs), resolve a comparable
   version from a vendor manifest or media listing, normalize it to dotted numeric form, and return it
   with `New-DynamicVersion -Url $Url -Version $Version`. Never call the helper and then
   `return @{ Versions = @() }`.
4. Detection must report a version that compares to that DV value. If ARP `DisplayVersion` is messy
   (non-numeric labels like `desktop`), normalize it or read the EXE file version so `LatestVersion`
   doesn't no-op or loop.

Only then set `useDynamicVersions = true`. The install script must use `$InstallerFile`.

If the lab session fails in the download step (BITS `TransientError - The connection was closed
prematurely`, then `DownloadFile ... The operation has timed out`), the install script never ran. Don't
rerun the same session. Measure the vendor host from the lab computer (a small `Range` request),
compare with another host, and add a Download Installer script.

### 3.3 Write install and uninstall

**Install (System):** start `$InstallerFile` with the vendor's silent flags, wait, write the exit code.
For Install4j, use `-q` plus all-users / install-dir flags if supported (`-VinstallFor=all`,
`-Vsys.installationDir="C:\Program Files\<app>"`, `-Dinstall4j.suppressStdout=true`). **Quote any install
path that has a space** (`Start-Process -ArgumentList @(...)` joins with spaces and adds no quotes).
After the lab install, check the ARP `InstallLocation`, not just the version. If silent install fails,
capture the installer log, retry once with the documented flags, then stop and report. Don't keep
experimenting on a client PC.

**Uninstall:** vendor uninstaller first, then ARP, then the generic helper, then verify:
1. If an Install4j `uninstall.exe` (or equivalent) exists in the install directory, run it with `-q`.
2. Else use the ARP `QuietUninstallString`, or `UninstallString` plus silent flags.
3. Else `Uninstall-Software -DisplayName`.
4. Verify: no matching ARP row, and the EXE / Start-menu shortcut are gone.

### 3.4 Create the Local software item
Link install, uninstall, and DV scripts. Set detection. Leave `hidden = false` unless there's a reason.
Set visibility as in section 2.

### 3.5 Lab test (lab computer only)
Confirm the lab computer is online in the MSP tenant and that you aren't targeting a duplicate record or
a client PC. Then, in order:
1. Ad-hoc install (`POST /api/v1/run-immy-service-new`, one computer, `maintenanceType = LocalSoftware`,
   `desiredSoftwareState = LatestVersion`, `rebootPreference = Suppress`). Record the session id.
2. Verify on the device: EXE present, ARP entry (name + comparable version), Start-menu shortcut.
3. Ad-hoc uninstall (`desiredSoftwareState = NotPresent`). Verify removal.
4. Reinstall once so the production run isn't the first install.

If the lab computer isn't online after a short wait, report back. Don't skip the lab and go to a client
PC.

### 3.6 Assign the production target
Only after the lab install and uninstall both succeed, create a Required assignment to the named
computer only (`targetType = Computer`, `target = <id>`, `targetEnforcement = Required`,
`desiredSoftwareState = LatestVersion`, `onboardingOnly = false`). Read the assignment back and confirm
the target id. Then run it and verify the same checks on that device. Record software id, assignment id,
session id, result, and local time.

## 4. API reminders
- Send string enums on writes.
- After **202** from `run-immy-service-new`, find the session with `/api/v1/maintenance-sessions/dx`
  filtered to that `computerId`, newest `createdDate`. Poll `GET /api/v1/maintenance-sessions/{id}`
  (`sessionStatus`: 0 Passed, 1 Running, 2 Failed) and `/api/v1/maintenance-actions/dx` for that session
  only.
- Read back software, authorization, assignment target, and the live device (EXE / ARP / shortcut). An
  assignment is not proof of a successful install.
