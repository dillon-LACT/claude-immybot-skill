# Entering-client local admin safety and managed-admin password rotation

Applies when a brand-new client, or existing devices of an existing client, enter Immy. Enrollment can
activate broad baseline tasks, including ones that change local Administrators membership or rotate a
managed local admin password.

## Before enforcing "Remove Unwanted Admin Accounts"
- Capture the **actual** local Administrators membership and the interactive user's identity/SID, and
  verify the client's policy. The Immy primary person, a stale last-user value, and a task
  acknowledgment are **not** proof.
- Get explicit approval for retained accounts and narrowly scoped exceptions. Preserve a verified
  break-glass administrator. Pilot one representative PC.
- If rights or policy are unverified, hold **only** the removal for the entering cohort while other
  approved onboarding continues. Don't grant all users admin, and don't disable the baseline globally.
- Prove the **effective winning assignment**, not just a saved exclusion flag, and verify endpoint
  membership after the change. Record the exception owner and a revisit date. An exclusion flag alone
  may not override an inherited task; use verified no-action precedence when necessary, without running
  the destructive task as a test.

## Custom managed-admin password rotation
A custom managed local-admin rotation (an Immy task that rotates a managed local admin account and
escrows the password to the MSP documentation/password vault) is a desired standard for **eligible**
clients. It is not automatic enrollment coverage, and it is **not** Microsoft Windows LAPS.

Review the current implementation before use. Checks:
- Client mapping: the task parameter that names the vault organization must be a **verified vault
  organization id**, never the Immy tenant id. If that parameter is optional, don't rely on a default.
- Managed account name and SID; credential-to-device association.
- API and local privileges of the account used to write to the vault.
- Competing LAPS (Microsoft Windows LAPS or another rotation) and service dependencies.
- Explicit exceptions.

Watch for these implementation gaps (each is a safety gap until fixed, not a proven safeguard):
- Changing the password **before** escrowing it to the vault, with no explicit escrow recovery or
  rollback.
- No login / read-back validation after rotation.
- Not ensuring an existing account is enabled and in Administrators.
- Ignoring an expiration parameter.
- Hard-coding the credential username stored in the vault.

No fleet default and no rotation until surgical remediation, per-client mapping, and an authorized
pilot prove correct escrow plus secure retrieval, login, and admin success, without exposing passwords.
Keep **saved configuration**, **effective runtime selection**, and **endpoint success** distinct.

Never print passwords, recovery keys, or tokens in script output, notes, chat, or docs.
