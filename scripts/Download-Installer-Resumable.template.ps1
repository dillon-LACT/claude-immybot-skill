# Resumable Download Installer for ImmyBot: System context (runs on the agent).
# Why: some vendor media servers serve certain networks very slowly and cut single connections
# after several minutes, so Immy's built-in BITS job (one connection) dies partway and its WebClient fallback
# times out after 100 s. This downloads in resumable 8 MB HTTP Range chunks with retries, so a
# slow or cut connection only costs the current chunk.
# Uses the Immy DownloadInstaller variables $URL / $InstallerFile / $InstallerFolder.
$ErrorActionPreference = 'Stop'
$source = $URL
if (-not $source) { $source = $InstallerUrl }
if (-not $source) { throw 'No installer URL on this version (URL empty).' }
if (-not $InstallerFile) { throw 'InstallerFile was not provided.' }
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
$folder = Split-Path -Parent $InstallerFile
New-Item -ItemType Directory -Path $folder -Force | Out-Null

function Get-RemoteLength([string]$u) {
    # HEAD from some networks comes back without Content-Length, so read the total from a 1 KB range's Content-Range.
    $req = [Net.HttpWebRequest]::Create($u)
    $req.AddRange([int64]0, [int64]1023); $req.Timeout = 120000; $req.AllowAutoRedirect = $true
    $resp = $req.GetResponse()
    try {
        $cr = $resp.Headers['Content-Range']
        if ([int]$resp.StatusCode -eq 206 -and $cr -match '/(\d+)$') { return [int64]$Matches[1] }
        throw "Server did not honor a range request (HTTP $([int]$resp.StatusCode), Content-Range '$cr')."
    } finally { $resp.Close() }
}

$total = Get-RemoteLength $source
if ($total -le 0) { throw "Could not read the installer size ($total)." }
Write-Host "Remote size: $total bytes"

if ((Test-Path -LiteralPath $InstallerFile) -and ((Get-Item -LiteralPath $InstallerFile).Length -eq $total)) {
    Write-Host 'Installer already present with the expected size; skipping download.'
    return
}

$part = "$InstallerFile.part"
$have = 0
if (Test-Path -LiteralPath $part) { $have = (Get-Item -LiteralPath $part).Length }
if ($have -gt $total) { Remove-Item -LiteralPath $part -Force; $have = 0 }
if ($have -gt 0) { Write-Host "Resuming from $have bytes" }

$chunk = 8MB
$maxFailures = 12
$failures = 0
$sw = [Diagnostics.Stopwatch]::StartNew()
while ($have -lt $total) {
    $end = [Math]::Min($have + $chunk, $total) - 1
    try {
        $req = [Net.HttpWebRequest]::Create($source)
        $req.Method = 'GET'
        $req.AddRange([int64]$have, [int64]$end)
        $req.Timeout = 600000
        $req.ReadWriteTimeout = 600000
        $req.AllowAutoRedirect = $true
        $resp = $req.GetResponse()
        try {
            $code = [int]$resp.StatusCode
            if ($code -ne 206) { throw "Expected HTTP 206 for a range request, got $code." }
            $in = $resp.GetResponseStream()
            $out = [IO.File]::Open($part, [IO.FileMode]::Append, [IO.FileAccess]::Write)
            try {
                $buf = New-Object byte[] 262144
                while (($n = $in.Read($buf, 0, $buf.Length)) -gt 0) { $out.Write($buf, 0, $n) }
            } finally { $out.Close(); $in.Close() }
        } finally { $resp.Close() }
        $newHave = (Get-Item -LiteralPath $part).Length
        if ($newHave -le $have) { throw 'No bytes received for this chunk.' }
        $have = $newHave
        $failures = 0
        $pct = [Math]::Round(100.0 * $have / $total, 1)
        $kbps = [Math]::Round(($have / 1KB) / [Math]::Max($sw.Elapsed.TotalSeconds, 1), 0)
        Write-Host "Downloaded $have / $total ($pct%), ~$kbps KB/s, $([int]$sw.Elapsed.TotalSeconds)s"
    } catch {
        $failures++
        if (Test-Path -LiteralPath $part) { $have = (Get-Item -LiteralPath $part).Length }
        Write-Warning "Chunk at $have failed ($failures/$maxFailures): $($_.Exception.Message)"
        if ($failures -ge $maxFailures) { throw "Download failed after $maxFailures consecutive chunk errors at $have / $total bytes." }
        Start-Sleep -Seconds ([Math]::Min(5 * $failures, 30))
    }
}

if ((Get-Item -LiteralPath $part).Length -ne $total) { throw 'Downloaded size does not match the server size.' }
Move-Item -LiteralPath $part -Destination $InstallerFile -Force
$sig = Get-AuthenticodeSignature -LiteralPath $InstallerFile
Write-Host "Download complete: $total bytes in $([int]$sw.Elapsed.TotalSeconds)s. Signature: $($sig.Status) $($sig.SignerCertificate.Subject)"
if ($sig.Status -in @('HashMismatch', 'NotTrusted', 'Incompatible')) {
    Remove-Item -LiteralPath $InstallerFile -Force
    throw "Installer signature check failed: $($sig.Status)"
}
