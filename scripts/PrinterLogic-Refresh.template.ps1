<#
.SYNOPSIS
  Refresh the PrinterLogic (Vasion) client, or report its HomeURL.

.DESCRIPTION
  Minimal SYSTEM-safe script for Immy (also fine in a local admin PowerShell).
  It locates PrinterInstallerClient.exe and either:

    - Refresh (default): runs the vendor refresh command and logs the result
    - Get: reports config.ini HomeURL and last write time, then exits

  This does not install, uninstall, or re-register the client. It does not
  accept or print authorization codes. After a refresh, use
  verify-autodeploy.ps1 to confirm printers landed.

  Generic template: safe to run as an Immy ad-hoc System script or in a local admin PowerShell.

.PARAMETER Mode
  Refresh (default) or Get.

.PARAMETER ClientExe
  Optional full path to PrinterInstallerClient.exe. If omitted, the script
  looks under the standard Printer Properties Pro install folders,
  including the bin subdirectory.

.PARAMETER Silent
  Use the vendor silentrefresh argument instead of refresh.

.OUTPUTS
  A single JSON object on stdout. Exit code is the client exit code on
  Refresh (0 or 3010 are treated as success), or 0 on a successful Get.
  2 = exe not found, 3 = config.ini missing (Get mode), 1 = other error.
#>
[CmdletBinding()]
param(
  [ValidateSet('Refresh', 'Get')]
  [string]$Mode = 'Refresh',

  [string]$ClientExe,

  [switch]$Silent
)

Set-StrictMode -Off
$ErrorActionPreference = 'Continue'

function Protect-Line([string]$s) {
  if ([string]::IsNullOrEmpty($s)) { return $s }
  $t = [regex]::Replace(
    $s,
    '(?i)(auth(?:orization)?(?:\s*(?:code|token))?|token|password|secret|AUTHORIZATION_CODE|AuthCode)\s*[=:]\s*\S+',
    '$1=[REDACTED]'
  )
  if ($t.Length -gt 400) { $t = $t.Substring(0, 400) + '...' }
  return $t
}

function Find-ClientExe {
  if ($ClientExe) {
    if (Test-Path -LiteralPath $ClientExe) { return $ClientExe }
    throw "ClientExe not found: $ClientExe"
  }
  $roots = @(
    'C:\Program Files (x86)\Printer Properties Pro\Printer Installer Client',
    'C:\Program Files\Printer Properties Pro\Printer Installer Client'
  )
  $preferred = @(
    'C:\Program Files (x86)\Printer Properties Pro\Printer Installer Client\PrinterInstallerClient.exe',
    'C:\Program Files (x86)\Printer Properties Pro\Printer Installer Client\bin\PrinterInstallerClient.exe',
    'C:\Program Files\Printer Properties Pro\Printer Installer Client\PrinterInstallerClient.exe',
    'C:\Program Files\Printer Properties Pro\Printer Installer Client\bin\PrinterInstallerClient.exe'
  )
  foreach ($p in $preferred) {
    if (Test-Path -LiteralPath $p) { return $p }
  }
  foreach ($root in $roots) {
    if (-not (Test-Path -LiteralPath $root)) { continue }
    $hit = Get-ChildItem -LiteralPath $root -Filter 'PrinterInstallerClient.exe' -Recurse -ErrorAction SilentlyContinue |
      Where-Object { $_.FullName -notmatch '\\idp\\' } |
      Select-Object -First 1
    if ($hit) { return $hit.FullName }
  }
  return $null
}

function Get-IniInfo {
  $candidates = @(
    'C:\Program Files (x86)\Printer Properties Pro\Printer Installer Client\config.ini',
    'C:\Program Files\Printer Properties Pro\Printer Installer Client\config.ini'
  )
  $path = $candidates | Where-Object { Test-Path -LiteralPath $_ } | Select-Object -First 1
  if (-not $path) {
    return [ordered]@{ path = $candidates[0]; exists = $false }
  }
  $item = Get-Item -LiteralPath $path
  $homeUrl = $null
  Get-Content -LiteralPath $path -ErrorAction SilentlyContinue | ForEach-Object {
    $line = $_.Trim()
    if (-not $line -or $line[0] -in '#', ';', '[') { return }
    $eq = $line.IndexOf('=')
    if ($eq -lt 1) { return }
    $k = $line.Substring(0, $eq).Trim()
    $v = $line.Substring($eq + 1).Trim()
    if ($k -eq 'HOMEURL' -or $k -eq 'HomeURL') { $homeUrl = $v }
  }
  return [ordered]@{
    path         = $path
    exists       = $true
    lastWriteUtc = $item.LastWriteTimeUtc.ToString('o')
    HomeURL      = $homeUrl
  }
}

$out = [ordered]@{
  computerName = $env:COMPUTERNAME
  whoami       = [Security.Principal.WindowsIdentity]::GetCurrent().Name
  mode         = $Mode
  atUtc        = [DateTime]::UtcNow.ToString('o')
  exePath      = $null
  configIni    = (Get-IniInfo)
}

$exe = $null
try { $exe = Find-ClientExe } catch {
  $out.error = $_.Exception.Message
  $out | ConvertTo-Json -Depth 6 -Compress
  exit 2
}
$out.exePath = $exe

if ($Mode -eq 'Get') {
  if (-not $out.configIni.exists) {
    $out.error = 'config.ini not found'
    $out | ConvertTo-Json -Depth 6 -Compress
    exit 3
  }
  $out | ConvertTo-Json -Depth 6 -Compress
  exit 0
}

if (-not $exe) {
  $out.error = 'PrinterInstallerClient.exe not found under the standard install folders'
  $out | ConvertTo-Json -Depth 6 -Compress
  exit 2
}

$arg = $(if ($Silent) { 'silentrefresh' } else { 'refresh' })
$out.command = "`"$exe`" $arg"
$stdoutFile = [System.IO.Path]::GetTempFileName()
$stderrFile = [System.IO.Path]::GetTempFileName()
try {
  $out.startedUtc = [DateTime]::UtcNow.ToString('o')
  $p = Start-Process -FilePath $exe -ArgumentList $arg -Wait -PassThru -NoNewWindow `
    -RedirectStandardOutput $stdoutFile -RedirectStandardError $stderrFile
  $out.endedUtc = [DateTime]::UtcNow.ToString('o')
  $out.exitCode = $p.ExitCode
  $out.stdout = Protect-Line (Get-Content -LiteralPath $stdoutFile -Raw -ErrorAction SilentlyContinue)
  $out.stderr = Protect-Line (Get-Content -LiteralPath $stderrFile -Raw -ErrorAction SilentlyContinue)
  $out.configIniAfter = Get-IniInfo
} catch {
  $out.error = $_.Exception.Message
  $out.endedUtc = [DateTime]::UtcNow.ToString('o')
  $out | ConvertTo-Json -Depth 6 -Compress
  exit 1
} finally {
  Remove-Item -LiteralPath $stdoutFile, $stderrFile -ErrorAction SilentlyContinue
}

$out | ConvertTo-Json -Depth 6 -Compress
$code = 1
if ($null -ne $out.exitCode -and ($out.exitCode -eq 0 -or $out.exitCode -eq 3010)) { $code = [int]$out.exitCode }
elseif ($null -ne $out.exitCode) { $code = [int]$out.exitCode }
exit $code
