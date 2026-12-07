# Read-only remote checks, stress-test logging, and quiet file retrieval via Immy

Use Immy ad-hoc scripts (System context) for setup, checks, logging, and pulling files. Use the Immy
Remote Control screen only for what needs a GUI. Remote typing through Immy remote is laggy, drops
characters, and mangles pasted blocks.

## Ad-hoc scripts: getting and reading results
- Run with `POST /api/v1/scripts/run` and `scriptExecutionContext = System` (or the ad-hoc metascript
  route with `Invoke-ImmyCommand`).
- Confirm the computer is online in Immy first.
- Results come from `/api/v1/adhoc-script-runs/dx`, sorted by `createdAt`. It lists only the latest ~100
  runs across **all** computers, so your run can be buried when another machine is active. Print a unique
  marker line and match on it; filter by computer id.
- The queue can stall (accepted, never runs). Don't re-post blindly (that starts duplicates). Wait a few
  minutes, then try `run-adhoc-metascript` / `Invoke-ImmyCommand`.
- Keep scripts small. Output that includes secrets (keys, passwords, tokens) is kept in Immy's ad-hoc run
  history, so never have a script print them.
- Never print the connect script's client secret or any token.

## Stress-test logging (compare two machines on the same footing)
Goal: compare a machine under suspicion against a reference or spare machine with the same files, same
versions, and the same logging. Results are a signal, not proof; say so in the report.

Before testing:
- Same files on both machines, copied to a local folder that isn't cloud-synced. Use a copy; never move
  or edit originals on a shared drive. Force cloud placeholders to download fully first.
- Same software and driver versions: pull inventories from the Immy API (read-only) for both machines
  and diff OS/OEM updates, graphics driver, and app versions.
- On AC power, nobody else working on the machine, user informed. Note hardware differences (GPU, RAM,
  CPU).

Logging (start it from Immy, one small script per logger, hidden detached SYSTEM processes):
- Create a working folder, write the counter file first and verify it, then
  `Start-Process -WindowStyle Hidden` typeperf (`-cf <counters>.txt -si 2 -o <program>_usage.csv -f CSV -y`)
  and nvidia-smi
  (`--query-gpu=timestamp,temperature.gpu,utilization.gpu,power.draw,clocks.gr,memory.used --format=csv -l 2 -f <program>_gpu.csv`).
- Counters: `\Processor(_Total)\% Processor Time`, `\Memory\Available MBytes`,
  `\GPU Engine(*engtype_3D)\Utilization Percentage`, `\PhysicalDisk(_Total)\% Disk Time`.
- Fresh per-program file names so each run has its own CSVs.
- Ctrl+C often doesn't work over remote. Stop loggers with
  `Stop-Process -Name typeperf,nvidia-smi` via an Immy script and verify nothing is left running.
- Verify every log has real data (row count, non-empty values) before the next run.
- nvidia-smi CSVs can have glitch rows (`[Unknown Error]`, bogus power/clock values). Filter them before
  computing peaks and say so. typeperf's first row is blank; that's normal.
- A sensor logger that survives a sudden shutdown (for example HWiNFO) is useful for thermals. Its CSV
  is very wide: read with `Import-Csv` and pick columns by name, not position.

Protocol per program: close everything (confirm with a process list via Immy), cool down ~15 minutes
(note idle CPU temp), start fresh loggers and confirm data, run the workload and record load time and
dialogs, close the app, stop loggers, copy logs, verify, cool down.

Safety: stop a test around 100 C CPU (or 95 C GPU), or when fans stay maxed and the machine throttles.
Decide the limit before starting. If idle already sits near 90 C, don't start the heavy test; that is the
finding. No cold boots in remote sessions (you may not get the machine back).

Read-only health checks via Immy (System scripts):
- WHEA-Logger: ID 17 = corrected; 18/19/20 = fatal/uncorrected hardware errors.
- Kernel-Power 41 (unexpected power loss), 109, 142, 187; event 6008 (unexpected shutdown);
  Kernel-Processor-Power 37 (CPU speed limited by firmware). Compare timestamps to when users saw
  shutdowns.
- Inventory: model, BIOS version, power plan, uptime, machine age.

## Quiet file retrieval via the Immy API (no remote session)
Remote Control / the Immy terminal can't hand files out. Pull logs through the Immy API instead; nothing
shows on the user's screen.
- Keep each run small: one CSV or a few MB. First list files and sizes, then pull each file:
```powershell
Get-ChildItem C:\StressTest -File | Select Name,Length
$z="$env:TEMP\st-part.zip"; Compress-Archive C:\StressTest\<file>.csv $z -Force
[Convert]::ToBase64String([IO.File]::ReadAllBytes($z)); Remove-Item $z
```
- Large files: base64 and print in byte ranges (for example 3 MB chunks with an offset), reassemble in
  order (`[IO.File]::WriteAllBytes` from the joined base64), and verify with the size or a SHA256 printed
  on the remote.
- Read-only: no UI, no deleting source files (only the temp zip), no installs, no reboot.

## Example: refreshing a print-management client (PrinterLogic / Vasion)
`scripts/PrinterLogic-Refresh.template.ps1` is a minimal SYSTEM-safe script to run as an Immy ad-hoc
script. The print client checks in at most every 4 hours, so after changing an IP range, a printer, or
registration you can force a refresh instead of waiting.
- `Refresh` (default): locates `PrinterInstallerClient.exe`, runs the vendor `refresh` command, and
  prints one JSON object (exe path, exit code, redacted stdout/stderr, HomeURL before and after).
- `-Silent`: uses the vendor `silentrefresh` argument.
- `-Mode Get`: reports `config.ini` HomeURL and last write time only; makes no change.
- **A refresh doesn't re-register a client that still holds an old authorization token.** Re-register or
  reinstall with the current authorization code, then refresh.
- Deployment parameters such as `AuthCode` are secrets: never print or commit them.
