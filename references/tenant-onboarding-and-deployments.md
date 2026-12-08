# Tenant onboarding + present-software deployments

Evidence labels used below:

| Label | Meaning |
|---|---|
| `Verified by live Swagger` | Confirmed against `https://yourcompany.immy.bot/swagger/v1/swagger.json` |
| `Verified by read-back/API test` | Called live and inspected the response |
| `Observed` | Done on a pilot customer during a live session |
| `Unresolved — do not operationalize` | Hypothesis only |

Do **not** copy raw agent install scripts, tokens, or `taskParameterValues` into this file, Slack, or board notes.

---

## Goal

For a customer that already has devices in the MSP RMM:

1. Create an Immy tenant
2. Enroll those devices into Immy **without** kicking maintenance / onboarding sessions
3. Read inventory (prefer existing; refresh only when approved)
4. Propose significant apps that already exist in Immy (Global/Local)
5. Create **tenant-scoped** deployments (`LatestVersion` keep-updated-and-install, or `UpdateIfFound` update-only-where-present)
6. Do **not** enqueue fleet maintenance sessions unless the operator explicitly asks

---

## Hard gates (Codex-folded)

### Identity invariant (before any customer-scoped mutation)

Display and confirm:

`{ Immy tenant name + id, provider-link name + id, RMM customer/site name + immutable id, expected device count }` + a small hostname sample.

Abort on mismatch, ambiguity, duplicate tenant name, or unexpected count.

### Approval posture

Ask before **every** mutating step: create/activate tenant, generate/apply enroll script, inventory refresh that executes on endpoints, each deployment batch, any session. Read-only discovery is fine without approval.

Each deployment approval must be a **manifest**:

`{ tenant name/id, software name/id/database type, desired-state fields + plain-language behavior, target type/id, matching device count, future-device inheritance, schedule/session consequence, parameters with secrets redacted }`

Approval applies only to that manifest. Re-read the saved assignment after create; stop the batch on mismatch.

### No sessions on enroll

**Preferred path: Datto RMM integration** — `Observed` on a pilot customer:

1. Ensure **Datto RMM** provider-link is present and enabled (look up Datto RMM provider-link id on your instance).
2. Create/activate the Immy tenant.
3. Link the Datto site/client to that Immy tenant (`POST .../provider-links/{id}/clients/link-to-tenant`, or Immy UI / Datto integration UI). Confirm the identity tuple: Datto `externalClientId` + Immy `tenantId`.
4. Let Datto→Immy agent sync bring devices in. Do **not** kick onboarding sessions as part of linking. Verify computers land under the correct `tenantId` with no unintended maintenance sessions.
5. Manual PowerShell agent install scripts are a **fallback only** (broken/disabled RMM link, non-Datto customer, or operator explicitly asks).

**Pilot link (`Observed`):** confirm Datto `externalClientId` ↔ Immy `linkedToTenantId` for the customer before proceeding.

**Fallback — ImmyBot Agent install script** (`Verified by live Swagger` + `Verified by read-back/API test`):

- The ImmyBot Agent provider-link does **not** support `POST .../powershell-install-script` (NotSupported). Use:

  `POST /api/v1/provider-links/{immyBotAgentProviderLinkId}/agents/powershell-install-script-with-onboarding`

  with `onboardingOptions.automaticallyOnboard = false` (and follow-up email off).

- Never persist the raw script body into the skill. Save only to an operator-local path outside git if needed.
- Pilot: enroll **one** confirmed device first → verify `tenantId` + no maintenance session / not `NeedsOnboarding` → separate approval for the rest.
- Session checks: before enroll, immediately after apply, after first agent check-in, and after the next relevant schedule boundary.

### Desired software states (do not conflate)

`Verified by live Swagger` — `DesiredSoftwareState`:

| Enum | Int | Plain language (working) |
|---|---|---|
| `LatestVersion` | 5 | Keep on latest; will install if missing |
| `UpdateIfFound` | 7 | Update only where already detected / applicable — **not** the same as LatestVersion |
| `AnyVersion` | 2 | Present at any version |
| `NotPresent` | 1 | Uninstall / ensure absent |
| `NoAction` | 6 | Detect only / no enforce |

`Verified by read-back/API test`: existing MSP assignments heavily use `desiredSoftwareState` 5 and 7. Tenant-scoped software deployments commonly use **`targetType = AllForTenant` (21)** with `tenantId` set, `onboardingOnly = false`, `targetEnforcement = Required` (1).

---

## Phase checklist

### 0 — Context (read-only)

1. Pull Thread / board ask for customer legal name + RMM pointers.
2. Confirm no duplicate Immy tenant name/slug.
3. List provider-links; note which are `disabled`.
4. Skim only the routes needed for the next approved step (tenants, provider-links agents/clients, software-from-inventory, target-assignments).

### 1 — Create tenant

`Verified by live Swagger` + `Observed`:

`POST /api/v1/tenants` body (`CreateTenantRequestBody`):

```json
{
  "name": "<customer>",
  "slug": "CODE",
  "ownerTenantId": <mspOwnerTenantId>,
  "isMsp": false,
  "principalId": null,
  "partnerPrincipalId": null,
  "parentTenantId": null,
  "limitToDomains": null
}
```

Naming convention observed across the instance: `"Display Name (CODE)"` with matching slug.

- `ownerTenantId` is the MSP tenant id on your instance (`isMsp: true`) — look it up via `GET /api/v1/tenants` before create — `Verified by read-back/API test`.
- Duplicate names fail — `Verified by live Swagger` description.
- After create: `PATCH /api/v1/tenants/activate/{id}` so the tenant can participate in maintenance later — `Verified by live Swagger` + `Observed` (POST returns 405; PATCH works).
- Creating a tenant does **not** auto-link Azure (`azureTenantLink: null` unless `principalId` provided).

**Pilot result (`Observed`):** confirm created tenant id/name/slug/`ownerTenantId`, then activate.

### 2 — Link Datto RMM client (preferred) / fallback install script

**Preferred — Datto RMM (`Observed`):**

1. `GET /api/v1/provider-links/{dattoRmmProviderLinkId}/clients` — find the Datto site (`externalClientId`, name).
2. Link to the Immy tenant if not already linked:
   - `POST /api/v1/provider-links/{dattoRmmProviderLinkId}/clients/link-to-tenant` with `{ "clientIds": ["<dattoExternalClientId>"], "tenantId": <immyTenantId> }`
   - Or use Immy/Datto UI (what was used for the pilot).
3. Optional: `POST .../clients/link-to-new-tenant` creates a tenant from a Datto client in one step (`externalClientId`, optional `tenantName`) — useful when the Immy tenant does not exist yet.
4. Confirm read-back: client row shows `linkedToTenantId` = Immy tenant id.
5. Wait for / trigger agent sync as the operator prefers; verify computers under that tenant **without** onboarding sessions.

**Datto dynamic install script — required site variables:**

For the MSP Datto RMM **ongoing Immy install policy** (dynamic script), extract from that
tenant’s Immy agent `msiexec` command the MSI properties `ID=` and `KEY=` and enter them as
Datto **site variables** `immyID` and `immyKey`. The policy will not land agents for that site
until those are set. Treat `KEY` as a secret. Confirm a pilot device checks into the right tenant.

**Fallback — manual agent script:** after create/activate, ImmyBot Agent client appears at
`GET /api/v1/provider-links/{immyBotAgentProviderLinkId}/clients` (`externalClientId == linkedToTenantId == "<tenantId>"`). Generate non-auto-onboard script per Hard gates. Confirm other RMM provider-links are enabled before relying on them.

**Computer list gotcha (`Verified by read-back/API test`):** `GET /api/v1/computers?tenantId=X` may return an unfiltered fleet. Always filter client-side: `Where-Object { $_.tenantId -eq $tenantId }`.

### 3 — Inventory

Prefer:

`GET /api/v1/tenants/software-from-inventory/{tenantId}`

`Verified by live Swagger` + smoke-tested: returns rows with `displayName`, optional `globalSoftwareId` / `globalSoftwareName`, `computerId`, `computerName`, `dateDetectedUtc`.

Rules:

1. Prefer reading existing inventory before any refresh job.
2. If a refresh is required, classify mechanism (read request vs endpoint script vs RMM job vs maintenance session), show scope/side effects, get separate approval.
3. Completeness threshold before shortlisting: expected vs checked-in count, inventory age, offline/failed list, explicit exceptions.
4. Significant-app heuristics: business-critical, security-sensitive, frequently updated, broadly installed. Exclude drivers/runtimes/OEM/user-specific tools unless explicitly approved.
5. Match Immy catalog by **software id + database type**, not display name alone.

### 4 — Create tenant-scoped deployments

Prefer Immy UI “present software → create deployments” for the first verified path; API after the saved shape is known.

API create (`Verified by live Swagger`):

`POST /api/v1/target-assignments` with `CreateLocalTargetAssignmentPayload`.

Working template for tenant-wide software (`Verified by read-back/API test` of existing assignments):

```json
{
  "maintenanceIdentifier": "<softwareIdAsString>",
  "maintenanceType": "GlobalSoftware",
  "targetType": "AllForTenant",
  "targetCategory": "Computer",
  "tenantId": <customerTenantId>,
  "desiredSoftwareState": "UpdateIfFound",
  "targetEnforcement": "Required",
  "onboardingOnly": false,
  "excluded": false,
  "propagateToChildTenants": false
}
```

Use `"LatestVersion"` instead of `"UpdateIfFound"` when the operator wants install-if-missing + keep updated.

Before create: document whether saving the assignment attaches to an existing schedule / applies on next maintenance / affects future check-ins. Creating an assignment is **not** the same as `run-immy-service-new`, but it can still cause future sessions when schedules exist — treat as mutation with schedule/session consequence in the manifest.

After create: `GET /api/v1/target-assignments/{id}` (or UI) and compare every approved field; query for new sessions.

Optional helpers (`Verified by live Swagger` only — not yet deep-tested here):  
`POST /api/v1/target-assignments/tenant-target-preview`, `target-preview`.

### 5 — Tracking contract

- **Thread** = operational source of truth (tenant id, enroll reconciliation, exceptions, deployment manifests).
- **Internal status board** = status/time + concise outcome on the parent card.
- **Slack work-log** = sanitized reusable-playbook summary only after the operator confirms post-worthy.

---

## Azure tenant link, user sync, and primary person

Use this when an Immy tenant's Azure link is the wrong type (for example `azureTenantType = 3`,
Standalone), has no consent, or user sync fails (for example "One or more permission scopes need to be
provided"). The normal shape for a client is **Customer (type 2) under the MSP's partner tenant**.

Azure tenant types in Immy: `1` = Partner, `2` = Customer (normal for clients), `3` = Standalone.

### Prerequisites
- An **active GDAP relationship** between the MSP partner tenant and the client. Check with
  `GET /api/v1/azure/partner-tenant-customers/<partner-azure-tenant-id>`: the client's entry should show
  a `gdapRelationships` item with `status: "Active"`.
- **A client admin session for consent.** A client Global Admin (or Privileged Role / Cloud App Admin)
  signs in, ideally in an incognito window. The MSP tech doesn't enroll MFA, reset passwords, or sign in
  as the client.
- Owner approval for the relink: it's a tenant-wide change.
- Immy API access with `azure_operations:update_contract_links` and `azure_operations:sync_contracts`.
- Never put secrets, tokens, or consent URLs in chat, tickets, or git.

### 1. Read and back up the current link
```
GET /api/v1/tenants/<immyTenantId>
GET /api/v1/azure-errors/for-tenant/<clientAzureTenantId>/dx
GET /api/v1/computers/<computerId>        # the computer whose primary person you'll set
```
Note `azureTenantLink.azureTenant.azureTenantType`, `partnerPrincipalId`, `consentDetails`,
`lastGetUsersSyncResult`, `shouldLimitDomains`, `limitToDomains`. Compare with one or two healthy
clients: type `2`, `partnerPrincipalId` = partner tenant, `consentDetails.consentDateUtc` set,
`attemptFailedErrorId: null`, `shouldLimitDomains: false`.

### 2. Relink as a partner customer (one write)
```
POST /api/v1/tenants/update-azure-tenant-link
{
  "tenantId": <immyTenantId>,
  "principalId": "<clientAzureTenantId>",
  "partnerPrincipalId": "<partnerAzureTenantId>",
  "limitToDomains": [],
  "removeSyncedUsers": false,
  "unlinkCustomers": false,
  "removeCustomersSyncedUsers": false
}
```
| Field | Meaning |
|---|---|
| `tenantId` | Immy tenant to update. |
| `principalId` | Client's Azure tenant ID. `null` **unlinks**, so don't send null. |
| `partnerPrincipalId` | MSP partner tenant ID. This makes the link type 2 (Customer). |
| `limitToDomains` | Domain filter for synced users. **Leave empty** (see gotcha below). |
| `removeSyncedUsers` | When true *and unlinking*, deletes previously synced persons. Keep false. |
| `unlinkCustomers` | When true on a partner tenant, unlinks every customer under it. **Always false.** |
| `removeCustomersSyncedUsers` | With `unlinkCustomers`, deletes those customers' persons. **Always false.** |

Read the tenant back: expect `azureTenantType: 2` and the partner ID set. Immy runs a tenant-info sync
right away; before consent it fails with "Current authenticated context is not valid for this
request...". That's expected.

### 3. Admin consent for the MSP's custom Immy app
If the partner's permission level is `3` (CustomAppRegistration), Immy uses the partner tenant's custom
app registration:
```
GET /api/v1/auth/get-azure-tenant-auth-details/<partnerAzureTenantId>
# -> selectedPermissionLevel, customAppRegAppId (the secret is never returned)
```
Build the consent URL the same way Immy's UI does for its "Consent (custom)" button on the tenant's
Azure tab:
```
https://login.microsoftonline.com/<clientAzureTenantId>/v2.0/adminconsent
  ?client_id=<customAppId>
  &scope=<customAppId>/.default
  &redirect_uri=https://<your-instance>.immy.bot/consent-callback
  &state={"flow":"manual-tenant-admin-consent","appType":"Custom","immybotTenantId":<immyTenantId>}
```
Put it on one line, keep it in a private file, and hand it to whoever drives the client admin session.
The client admin reviews the listed permissions and clicks **Accept**. Success redirects to the
callback with `admin_consent=True`.

### 4. Callback login quirk: record the consent
The callback page asks for an **Immy** login. If nobody signs in there (normal when the client admin is
driving), Immy never records the consent and `consentDetails` stays null. Make the same call the
callback page makes:
```
POST /api/v1/azure/tenant-consented
{ "tenantPrincipalId": "<clientAzureTenantId>", "appType": 1 }   # 1 = Custom, 0 = Backend
```
Expect `200`. Read the tenant back and confirm `consentDetails.consentedWith: 1` and `consentDateUtc`
set. Only call this **after** Microsoft showed `admin_consent=True`: it records consent, it doesn't
grant it.

### 5. Sync tenant details, then users (this client only)
```
POST /api/v1/azure/sync-details-from-azure-tenants
{ "tenantPrincipalIds": ["<clientAzureTenantId>"], "allPartnerTenants": false }

POST /api/v1/azure/sync-users-from-azure-tenants
{ "tenantPrincipalIds": ["<clientAzureTenantId>"], "allPartnerTenants": false }
```
- The user sync should return `wasSuccessful: true`, `numUsersSynced: N`.
- **Don't** use `POST /api/v1/syncs/azure-user-sync`: it syncs every tenant.
- Don't set `allPartnerTenants: true`, and don't pass the partner tenant ID.

**Gotcha: "No unfiltered tenant found for the Azure tenant".** If the link has
`shouldLimitDomains: true`, the user sync fails with this message. Immy needs at least one Immy tenant
linked to that Azure tenant with **no** domain filter. Fix: run step 2 again with `limitToDomains: []`
(all flags false), then sync users again, and leave the limit off.

### 6. Set the primary person on a computer
```
GET /api/v1/persons?tenantId=<immyTenantId>      # match on emailAddress; azurePrincipalId set = synced
POST /api/v1/computers/<computerId>/update-primary-person
{ "primaryPersonId": <personId> }
```
> **Warning:** the field is `primaryPersonId`. Sending `{"personId": ...}` returns **204 with no error
> and changes nothing**, and can *clear* an existing primary person. A correct call returns **200 with
> the person record**. Always read the computer back. Don't create persons by hand.
> Workgroup PCs with local sign-ins won't get a primary person automatically; set it by hand.

### 7. Verify
- Tenant read-back: `azureTenantType: 2`, `partnerPrincipalId` = partner, `consentDetails.consentDateUtc`
  set, `lastGetUsersSyncResult.attemptFailedErrorId: null`, `shouldLimitDomains: false`.
- `GET /api/v1/tenants/<immyTenantId>/azure-groups?search=a` returns 200 (proves Graph access). An empty
  `search` gives a 500 OData error, which is not a failure.
- The computer shows `primaryPersonId` = the intended person.

**Stop and report** (don't work around) if GDAP isn't Active, no client admin is available, consent
errors at Microsoft, or the user sync fails with anything other than the domain-limit message after the
limit is off. Don't use preconsent or switch consent types unless the owner approves.

**Caution after sync:** once persons are synced, any **person-targeted** or **Azure-group-targeted**
deployment, task, or schedule for that tenant will reach them. Check the tenant's assignments before
adding person or group targets. Shared, service, and admin mailboxes also come in as persons.

### 8. Moving a computer to another tenant
```
POST /api/v1/computers/change-tenant
{ "targetTenantId": <immyTenantId>, "computersToMove": [<computerId>] }
# -> 200 { "success": true }
```
- Save the full computer record (`GET /api/v1/computers/<computerId>`) to a JSON file first, so you can
  put it back exactly (tenant and primary person).
- A move doesn't start a maintenance session by itself.
- An integration app whose Immy role lacks this permission gets a 403. Nothing changes, so check the
  read-back instead of assuming the move happened.
- Set the primary person again after a move if the old one belonged to the old tenant.
- Don't move a test computer back and forth between tests. Pick one tenant and person and leave it.

### Primary person is sticky (last logged-on user is not)
- Once a primary person is set, Immy doesn't re-pick or overwrite it. "Last logged-on user" is
  inventory and changes on its own; the primary doesn't.
- The only thing likely to change it is your own automation (a script, task, or integration that calls
  `update-primary-person`). Check for those before you build a sync, so two writers don't fight.
- **Prove it on a pilot:** set the primary, run a maintenance session with **reboots suppressed**
  (inventory scripts run at the top of every session), then read the computer back and confirm
  `primaryPersonId` didn't move.

---

## Google Workspace clients: matching persons to computers

Immy's native person sync is Azure / Entra only and is built into the backend. Custom dynamic
integrations have no documented person-sync capability, so at Google Workspace clients persons have to
come from your own API job (an external workflow engine for now; a proper Immy integration is the
longer-term fix).

**The stale-primary problem.** Computers at Google clients often carry old AD / Entra identities
(for example `lastnamef@ad.<domain>`) instead of the user's Google address, so email lookups miss.

**Matching rule (keep it simple):**
1. Take each computer's **last signed-in user**: the old AD / Entra account, the GCPW registry user map,
   or the RMM's last-user field.
2. Map it to the real Google address.
3. Set that as the Immy **primary person**. Since the primary is sticky, this is a one-time write per
   computer, not a fight with inventory.
4. Anything unmatched or ambiguous goes to a **review list**, never an automatic write.

**Filter out non-people before matching:**
- Skip: unlicensed, suspended, or archived accounts; no sign-in for 90+ days; role-style addresses
  (`info@`, `scanner@`, `admin@`); service OUs; accounts with no real first and last name.
- Send to review instead of skipping: borderline cases, active members of a shared-accounts OU, Google
  admins, and anyone with recent Windows activity.

**Many devices per person.** One user can have three or four machines. That's fine for primaries. For
"which machine do I install on", prefer the most recently used one and ask when it's unclear.

**Rollout:** start report-only (one row per active computer: last user, mapped Google address, match
method, current primary, proposed action), then a small pilot that sets primaries and proves they stick
(see above), then the rest.

**Notes:**
- Reading Google device data needs the `cloud-identity.devices.readonly` scope on your delegated
  service account.
- Some RMMs can't write a device description through the API. Use a UDF / custom field for the user if
  you also want it there.
- If your documentation platform syncs configurations from the PSA, set the contact in the PSA, not
  the documentation platform.

---

## Sticky facts (per MSP instance — keep private; do not commit real ids)

Look these up on your tenant before first use (`GET /api/v1/tenants`, `/api/v1/provider-links`):

| Fact | How to find |
|---|---|
| Immy base | `IMMYBOT_BASE_URL` / connect script |
| MSP `ownerTenantId` | tenant with `isMsp: true` |
| Datto RMM provider-link id (preferred enroll) | provider-links list (name match) |
| ImmyBot Agent provider-link id (fallback install scripts) | provider-links list |
| Other RMM provider-links | confirm enabled/disabled before relying on them |
| Fallback non-onboarding install | `powershell-install-script-with-onboarding` + `automaticallyOnboard:false` |
| Tenant deploy target | typically `AllForTenant` + `tenantId` |
| Keep updated / install missing | `LatestVersion` (5) |
| Update only if found | `UpdateIfFound` (7) |

---

## What not to do

- Do not invent RMM provider script paths until verified.
- Do not store install script bodies, registration tokens, or cleartext deployment parameters in skill/chat/Slack/board.
- Do not treat a single UI observation as a universal Immy guarantee — label evidence.
- Do not enqueue maintenance sessions as part of enroll or as an automatic follow-on to deployment creation.
- Do not use display-name-only software matching for deployments.

