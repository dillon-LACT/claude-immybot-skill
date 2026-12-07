# Reset Windows (wipe) via an Immy provisioning package

Destructive. One device per run, explicit human go that names the device.

## Hard rules
1. **One device only.** Never target more than one computer. Never use a tag, filter, tenant-wide
   target, or "All Computers" deployment.
2. **Only the device the human named.** If the name, Immy id, and serial don't all match, stop.
3. **Explicit go, naming the device:** "Wipe <name>, Immy id <id>, serial <serial>? This erases
   everything on it." Proceed only after a clear yes for that device.
4. **Never print or store secrets:** Immy API credentials, local admin passwords, Wi-Fi keys, BitLocker
   recovery keys. Refer to where they live.
5. **Run the task once.** Never re-run the provisioning-package (PPKG) task because it "looks stuck".
   Check the session first.
6. **Read-only until the go.** Everything before starting the session is a read or a read-only device
   script.

## Preconditions
- **Identify the device:** name, Immy id, serial, tenant.
- **Device state in Immy:** online, `excludeFromMaintenance` (it blocks ad-hoc runs too; change only
  with an OK and restore afterward).
- **Live read-only check on the device (System):** BitLocker status on each volume, domain/Entra join
  state, logged-on user, Wi-Fi profiles.
- **Data is safe:** ask the human; don't guess.
- **Record the computer name and the client's naming convention** before the wipe. A Reset Windows PPKG
  always comes back as a random `DESKTOP-XXXXXXX`. Immy's provisioning-package API has no computer-name
  or name-template field.

## Power and sleep
Immy's "Disable hibernation" option alone did **not** keep a device from sleeping and dropping offline.
Put power first in the PPKG, before Wi-Fi, the admin account, the agent install, or anything else:
```
powercfg /change standby-timeout-ac 0
powercfg /change standby-timeout-dc 0
powercfg /change hibernate-timeout-ac 0
powercfg /change hibernate-timeout-dc 0
powercfg /change monitor-timeout-ac 0
powercfg /change monitor-timeout-dc 0
powercfg /change disk-timeout-ac 0
powercfg /change disk-timeout-dc 0
powercfg /h off
```
**The PPKG step isn't enough on its own.** After the reset, Windows setup can re-apply its built-in
sleep package at OOBE, and an onboarding **Power Options** deployment can activate a different power
scheme, leaving the `/change` values on the old scheme. Also re-run power as an ad-hoc **System** script
on the **new** Immy record (the post-wipe id): at its first check-in, and again right after the tenant's
Power Options deployment applies. Write the same zeros into the *current* scheme and activate it:
```
powercfg /setacvalueindex SCHEME_CURRENT SUB_SLEEP STANDBYIDLE 0
powercfg /setdcvalueindex SCHEME_CURRENT SUB_SLEEP STANDBYIDLE 0
powercfg /setacvalueindex SCHEME_CURRENT SUB_SLEEP HIBERNATEIDLE 0
powercfg /setdcvalueindex SCHEME_CURRENT SUB_SLEEP HIBERNATEIDLE 0
powercfg /setacvalueindex SCHEME_CURRENT SUB_VIDEO VIDEOIDLE 0
powercfg /setdcvalueindex SCHEME_CURRENT SUB_VIDEO VIDEOIDLE 0
powercfg /setacvalueindex SCHEME_CURRENT SUB_DISK DISKIDLE 0
powercfg /setdcvalueindex SCHEME_CURRENT SUB_DISK DISKIDLE 0
powercfg /setactive SCHEME_CURRENT
```
Prove it with `powercfg /q` and `powercfg /a`. Don't declare power "done" from a PPKG Success line.

**Offline after first check-in isn't always sleep.** Onboarding can reboot-loop on a pending
ComponentBasedServicing (CBS) reboot. Check the session log before assuming sleep.

## Wi-Fi
Before building, run a read-only Immy script on the device (`netsh wlan show interfaces`,
`netsh wlan show profiles`) to get the connected SSID and auth type. Read the key only into the package
build, never into chat, notes, tickets, or plain files. If the device is wired with no Wi-Fi, record
"no Wi-Fi, Ethernet only" and build without Wi-Fi.

## PPKG for the tenant
Local media has no `tenantId` field, so packages can't be filtered by tenant. Don't reuse another
client's package or a technician's personal package. Use only a package built for this tenant and
verified.

## Monitor and verify
- "Suppress reboots during business hours" ON during business hours stalls the reset. Turn it OFF for
  the wipe run.
- **The Immy id changes after the wipe.** Track the device by serial.
- Laptops that go to sleep look offline and Immy can't wake them (no wake API). Keep the device on AC
  with sleep off for staging.
- Use one runner per device and guard against starting the task twice.
- Numeric enums in the API don't map the way you'd guess. Use string values.
- After the new record is online, set the computer name to match the client's convention (the client's
  naming task if its template produces the right name, otherwise a serial-checked `Rename-Computer`),
  then verify in Immy and the RMM.

## BitLocker recovery key escrow
Read-only status first. Never print the key. Don't enable BitLocker unless asked. Wrap the key off the
device (no plaintext in Immy output). Store it as a restricted Credentials record in the password vault
on the correct device configuration, and hash-verify the read-back. Stock Immy BitLocker retrieval
scripts print the key and must not be used for this.
