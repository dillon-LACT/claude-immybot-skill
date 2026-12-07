# Configure-BranchCacheDisabled
# ImmyBot Config Task (MaintenanceTaskSetter, scriptCategory = 3)
# Execution context: System   |   PS 5.1 safe (no ??/ternary/?.)
#
# Desired state: BranchCache DISABLED and the PeerDistSvc (BranchCache) service
# stopped + startup type Disabled. On remediation (set) it also flushes the
# local BranchCache cache.
#
# Wire all three of testScriptId / getScriptId / setScriptId at this one script;
# it branches on the implicit $method variable ("test" | "get" | "set").
# No task parameters are needed (desired state is fixed).

function Test-BCCmdlets {
    return [bool](Get-Command Get-BCStatus -ErrorAction SilentlyContinue)
}

function Get-BCServiceStartMode {
    $s = Get-CimInstance Win32_Service -Filter "Name='PeerDistSvc'" -ErrorAction SilentlyContinue
    if ($s) { return $s.StartMode } else { return 'NotPresent' }
}

function Get-BranchCacheEnabled {
    # Returns $true / $false / $null (null = could not determine)
    if (Test-BCCmdlets) {
        try {
            $status = Get-BCStatus -ErrorAction Stop
            return [bool]$status.BranchCacheIsEnabled
        } catch {
            Write-Warning "Get-BCStatus failed: $($_.Exception.Message)"
        }
    }
    $svc = Get-Service -Name PeerDistSvc -ErrorAction SilentlyContinue
    if ($svc) {
        if ($svc.Status -eq 'Running') { return $true }
        if ((Get-BCServiceStartMode) -eq 'Disabled') { return $false }
    }
    $netsh = (netsh branchcache show status 2>$null) -join "`n"
    if ($netsh -match 'Service Mode\s*=\s*Disabled') { return $false }
    if ($netsh -match 'Service Mode\s*=\s*(Local|Distributed|Hosted)') { return $true }
    return $null
}

function Get-BranchCacheDesiredStateMet {
    # Desired = BranchCache disabled AND service not running AND startup Disabled (or service absent)
    if ((Get-BranchCacheEnabled) -ne $false) { return $false }
    $svc = Get-Service -Name PeerDistSvc -ErrorAction SilentlyContinue
    if ($svc -and $svc.Status -eq 'Running') { return $false }
    $startMode = Get-BCServiceStartMode
    if ($startMode -ne 'Disabled' -and $startMode -ne 'NotPresent') { return $false }
    return $true
}

function Disable-BranchCacheFully {
    $disabled = $false
    if (Get-Command Disable-BranchCache -ErrorAction SilentlyContinue) {
        try {
            Disable-BranchCache -Force -ErrorAction Stop
            $disabled = $true
            Write-Host "Disable-BranchCache succeeded."
        } catch {
            Write-Warning "Disable-BranchCache failed: $($_.Exception.Message)"
        }
    }
    if (-not $disabled) {
        Write-Host "Falling back to netsh to set BranchCache service mode = DISABLED."
        netsh branchcache set service mode=DISABLED | Out-Null
    }
    # Belt-and-suspenders: keep the service from re-enabling it
    Set-Service  -Name PeerDistSvc -StartupType Disabled -ErrorAction SilentlyContinue
    Stop-Service -Name PeerDistSvc -Force -ErrorAction SilentlyContinue
}

function Clear-BranchCacheCache {
    $cleared = $false
    if (Get-Command Clear-BCCache -ErrorAction SilentlyContinue) {
        try {
            Clear-BCCache -Force -ErrorAction Stop
            $cleared = $true
            Write-Host "Clear-BCCache succeeded."
        } catch {
            Write-Warning "Clear-BCCache failed: $($_.Exception.Message)"
        }
    }
    if (-not $cleared) {
        Write-Host "Falling back to netsh branchcache flush."
        netsh branchcache flush | Out-Null
    }
}

switch ($method) {
    "get" {
        $enabled = Get-BranchCacheEnabled
        $svc     = Get-Service -Name PeerDistSvc -ErrorAction SilentlyContinue
        if ($svc) { $svcStatus = [string]$svc.Status } else { $svcStatus = 'NotPresent' }
        $startMode = Get-BCServiceStartMode
        if ($enabled -eq $true)      { $state = 'Enabled' }
        elseif ($enabled -eq $false) { $state = 'Disabled' }
        else {
            # Couldn't determine state - surface the raw netsh output so the "why" is visible
            $unknownStatus = (netsh branchcache show status 2>$null | Where-Object { $_ -match '\S' }) -join '; '
            if ([string]::IsNullOrWhiteSpace($unknownStatus)) { $unknownStatus = 'no netsh output' }
            $state = "Unknown: $unknownStatus"
        }
        return "BranchCache: $state (Service: $svcStatus, StartType: $startMode)"
    }
    "set" {
        if ((Get-BranchCacheEnabled) -eq $true) {
            Write-Host "BranchCache is enabled - disabling."
            Disable-BranchCacheFully
        } else {
            Write-Host "BranchCache not reporting as enabled - ensuring service is stopped/disabled."
            Set-Service  -Name PeerDistSvc -StartupType Disabled -ErrorAction SilentlyContinue
            Stop-Service -Name PeerDistSvc -Force -ErrorAction SilentlyContinue
        }
        Write-Host "Flushing BranchCache cache."
        Clear-BranchCacheCache
        return
    }
    "test" {
        return (Get-BranchCacheDesiredStateMet)
    }
}
