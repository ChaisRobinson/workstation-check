# Run with PowerShell. These tests use synthetic readings only.
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$base = Split-Path -Parent $PSScriptRoot
$scriptPath = Join-Path $base 'Get-WorkstationCheck.ps1'
$measure = Join-Path $base 'Measure-Workstation.ps1'
$healthy = @{
    DiskGiB = 100
    DiskFreeGiB = 15
    MemoryGiB = 10
    MemoryFreeGiB = 1
    UptimeHours = 167.99
    ServicingRestart = $false
    UpdateRestart = $false
}
$script:passed = 0
function Confirm-Result([bool] $Condition, [string] $Name) {
    if (!$Condition) { throw "FAIL  $Name" }
    $script:passed++
    Write-Output "PASS  $Name"
}
function Get-TestResult([hashtable] $Changes) {
    $snapshot = $healthy.Clone()
    foreach ($key in $Changes.Keys) { $snapshot[$key] = $Changes[$key] }
    & $measure -Snapshot $snapshot
}
$r = Get-TestResult @{}
Confirm-Result ($r.Checks.Count -eq 4 -and $r.Status -eq 'OK') 'Disk and memory at their exact thresholds pass'
$r = Get-TestResult @{DiskFreeGiB = 14.99; MemoryFreeGiB = 0.99; UptimeHours = 168}
Confirm-Result ($r.ReviewCount -eq 3 -and $r.UnknownCount -eq 0) 'Low capacity and seven days uptime'
$r = Get-TestResult @{DiskFreeGiB = 0; MemoryFreeGiB = 0; UptimeHours = 0}
Confirm-Result ($r.ReviewCount -eq 2 -and $r.UnknownCount -eq 0) 'Zero remaining capacity is a valid measurement'
$r = & $measure -Snapshot @{}
Confirm-Result ($r.Status -eq 'Incomplete' -and $r.UnknownCount -eq 4) 'Missing readings never become a pass'
$r = Get-TestResult @{MemoryGiB = 0; DiskFreeGiB = 101; UptimeHours = -1}
Confirm-Result ($r.UnknownCount -eq 3) 'Reject impossible readings'
$r = Get-TestResult @{MemoryFreeGiB = [double]::NaN; DiskGiB = [double]::PositiveInfinity; UptimeHours = '72'}
Confirm-Result ($r.UnknownCount -eq 3) 'Reject nonfinite values and text'
$r = Get-TestResult @{UpdateRestart = $null}
Confirm-Result ($r.Status -eq 'Incomplete' -and $r.UnknownCount -eq 1) 'One unreadable flag leaves the restart check unknown'
$r = Get-TestResult @{UpdateRestart = $true; ServicingRestart = $null; DiskGiB = $null}
Confirm-Result ($r.Status -eq 'Review' -and $r.ReviewCount -eq 1 -and $r.UnknownCount -eq 1) 'A set flag remains actionable when another reading is unavailable'
$r = Get-TestResult @{ServicingRestart = 'False'}
Confirm-Result ($r.UnknownCount -eq 1) 'Only Boolean restart flags are accepted'
$r = & $scriptPath -Demo -Format Json | ConvertFrom-Json
Confirm-Result ($r.Source -eq 'Demo' -and $r.ReviewCount -eq 2 -and $r.Checks.Count -eq 4) 'Fictional demo survives JSON conversion'
Confirm-Result (($r.PSObject.Properties.Name -join ',') -eq 'Source,Status,ReviewCount,UnknownCount,Checks' -and
    ($r.Checks[0].PSObject.Properties.Name -join ',') -eq 'Name,State,Reading,NextStep') 'Output contains only report fields'
$lines = & $scriptPath -Demo
Confirm-Result ($lines[0] -match 'Demo' -and ($lines -match '->').Count -eq 2) 'Ticket text labels sample data and shows next steps'
Write-Output "$script:passed tests passed."
