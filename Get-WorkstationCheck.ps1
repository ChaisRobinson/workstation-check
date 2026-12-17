<#
.SYNOPSIS
Generate a read-only Windows support summary, or run a fictional example.
.EXAMPLE
.\Get-WorkstationCheck.ps1 -Demo
.EXAMPLE
.\Get-WorkstationCheck.ps1 -Format Json
#>
[CmdletBinding()]
param(
    [switch] $Demo,
    [ValidateSet('Text','Json','Object')] [string] $Format = 'Text'
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

function Get-RestartMarker {
    param([string] $Path)
    try { Test-Path -LiteralPath $Path -ErrorAction Stop }
    catch { return $null }
}

function Get-LocalSnapshot {
    $data = @{}
    try {
        $os = Get-CimInstance -ClassName Win32_OperatingSystem -Property LastBootUpTime,FreePhysicalMemory,TotalVisibleMemorySize
        if ($null -ne $os.LastBootUpTime) {
            $data.UptimeHours = ((Get-Date) - $os.LastBootUpTime).TotalHours
        }
        # CIM reports both memory counters in KiB.
        if ($null -ne $os.FreePhysicalMemory -and $null -ne $os.TotalVisibleMemorySize) {
            $data.MemoryFreeGiB = $os.FreePhysicalMemory / 1MB
            $data.MemoryGiB = $os.TotalVisibleMemorySize / 1MB
        }
    } catch { Write-Verbose 'OS measurements unavailable.' }
    try {
        if ($env:SystemDrive -notmatch '^[a-zA-Z]:$') { throw 'No local drive letter.' }
        $drive = Get-PSDrive -Name $env:SystemDrive.TrimEnd(':') -PSProvider FileSystem
        $free = $drive.Free
        $used = $drive.Used
        if ($null -ne $free -and $null -ne $used) {
            $data.DiskFreeGiB = $free / 1GB
            $data.DiskGiB = ($free + $used) / 1GB
        }
    } catch { Write-Verbose 'System drive readings unavailable.' }
    $data.ServicingRestart = Get-RestartMarker 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Component Based Servicing\RebootPending'
    $data.UpdateRestart = Get-RestartMarker 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\WindowsUpdate\Auto Update\RebootRequired'
    return $data
}

if ($Demo) {
    $source = 'Demo'
    $snapshot = @{
        DiskGiB = 256
        DiskFreeGiB = 24
        MemoryGiB = 16
        MemoryFreeGiB = 6
        UptimeHours = 53
        ServicingRestart = $false
        UpdateRestart = $true
    }
} else {
    if ([Environment]::OSVersion.Platform -ne [PlatformID]::Win32NT) {
        throw 'Local collection runs on Windows. Use -Demo for a sample report.'
    }
    $source = 'Local'
    $snapshot = Get-LocalSnapshot
}

$report = & (Join-Path $PSScriptRoot 'Measure-Workstation.ps1') -Snapshot $snapshot -Source $source
switch ($Format) {
    'Json'   { $report | ConvertTo-Json -Depth 5 }
    'Object' { $report }
    'Text' {
        'WORKSTATION CHECK  /  {0}  /  {1}' -f $report.Source, $report.Status
        '{0} to review, {1} unknown' -f $report.ReviewCount, $report.UnknownCount
        ''
        foreach ($check in $report.Checks) {
            '{0,-10} {1,-15} {2}' -f $check.State, $check.Name, $check.Reading
            if ($check.NextStep) { '           -> ' + $check.NextStep }
        }
    }
}
