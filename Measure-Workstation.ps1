# Transform a snapshot into a ticket summary. No system queries run here.
[CmdletBinding()]
param(
    [Parameter(Mandatory)] [hashtable] $Snapshot,
    [ValidateSet('Demo', 'Local', 'Test')] [string] $Source = 'Test'
)
Set-StrictMode -Version Latest

function Test-Measurement {
    param($Value)
    if ($Value -isnot [int] -and $Value -isnot [long] -and $Value -isnot [double] -and
        $Value -isnot [uint32] -and $Value -isnot [uint64] -and $Value -isnot [decimal]) {
        return $false
    }
    return ($Value -ge 0 -and [double]$Value -lt [double]::PositiveInfinity)
}

function New-Check {
    param([string] $Name, [string] $State, [string] $Reading, [string] $NextStep = '')
    [pscustomobject][ordered]@{
        Name = $Name
        State = $State
        Reading = $Reading
        NextStep = $NextStep
    }
}

function Measure-Capacity {
    param($Name, $Free, $Total, $Minimum, $Advice)
    if (!(Test-Measurement $Free) -or !(Test-Measurement $Total) -or
        $Total -eq 0 -or $Free -gt $Total) {
        return New-Check $Name Unknown 'Unavailable' 'Confirm the reading in Windows.'
    }
    $percent = $Free / $Total * 100
    $reading = '{0:0.##} of {1:0.##} GiB free ({2:0.##}%)' -f $Free, $Total, $percent
    if ($percent -lt $Minimum) {
        return New-Check $Name Review $reading $Advice
    }
    New-Check $Name OK $reading
}

$checks = @(
    Measure-Capacity 'System drive' $Snapshot['DiskFreeGiB'] $Snapshot['DiskGiB'] 15 'Review storage usage with the user before removing files.'
    Measure-Capacity 'Memory' $Snapshot['MemoryFreeGiB'] $Snapshot['MemoryGiB'] 10 'Check Task Manager during the slowdown and compare with an idle reading.'

    $hours = $Snapshot['UptimeHours']
    if (!(Test-Measurement $hours)) {
        New-Check 'Uptime' Unknown 'Unavailable' 'Check uptime in Task Manager.'
    } elseif ($hours -ge 168) {
        New-Check 'Uptime' Review ('{0:0.#} hours' -f $hours) 'Ask when the last restart occurred. Long uptime alone is not a fault.'
    } else {
        New-Check 'Uptime' OK ('{0:0.#} hours' -f $hours)
    }

    $markers = @($Snapshot['ServicingRestart'], $Snapshot['UpdateRestart'])
    $known = @($markers | Where-Object { $_ -is [bool] })
    if ($known -contains $true) {
        New-Check 'Restart flags' Review 'At least one flag set' 'Review Windows Update and coordinate a restart with the user.'
    } elseif ($known.Count -lt 2) {
        New-Check 'Restart flags' Unknown 'Incomplete' 'Confirm restart status in Windows Update.'
    } else {
        New-Check 'Restart flags' OK 'Neither flag set'
    }
)

$review = @($checks | Where-Object State -eq 'Review').Count
$unknown = @($checks | Where-Object State -eq 'Unknown').Count
[pscustomobject][ordered]@{
    Source = $Source
    Status = if ($review) { 'Review' } elseif ($unknown) { 'Incomplete' } else { 'OK' }
    ReviewCount = $review
    UnknownCount = $unknown
    Checks = $checks
}
