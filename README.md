# Workstation Check

A read-only PowerShell tool for the first few minutes of a Windows support call. It turns four local checks into a short ticket summary with a suggested next step for anything that needs review.

## Run the demo

Download the repository with **Code → Download ZIP** and extract it. Open PowerShell in the extracted folder and run `.\Get-WorkstationCheck.ps1 -Demo`. The demo uses fictional readings and skips system queries.

```text
WORKSTATION CHECK  /  Demo  /  Review
2 to review, 0 unknown

Review     System drive    24 of 256 GiB free (9.38%)
           -> Review storage usage with the user before removing files.
OK         Memory          6 of 16 GiB free (37.5%)
OK         Uptime          53 hours
Review     Restart flags   At least one flag set
           -> Review Windows Update and coordinate a restart with the user.
```

The example shows a PC with a nearly full system drive and a pending restart. Start by asking when the slowdown began. Check storage use and update status before proposing changes.

## Check a Windows PC

Keep both scripts together. Run these from a standard Windows PowerShell 5.1 or PowerShell 7 session, subject to your organization's script policy.

```powershell
# Print a support summary
.\Get-WorkstationCheck.ps1

# Return structured JSON to the pipeline
.\Get-WorkstationCheck.ps1 -Format Json

# List just the readings that need investigation
$report = .\Get-WorkstationCheck.ps1 -Format Object
$report.Checks | Where-Object State -ne 'OK'
```

| Check | Review when | Source |
| --- | --- | --- |
| System drive | Less than 15% free | System drive capacity from Get-PSDrive |
| Physical memory | Less than 10% free | Free and total visible memory from Win32_OperatingSystem |
| Uptime | At least 168 hours | Last OS boot time |
| Restart flags | Either flag is set | Windows Update and Component Based Servicing registry keys |

These are triage thresholds. Memory pressure can be temporary, uptime can reflect Fast Startup and other software can request a restart independently. **Unknown** means a reading is unavailable or invalid. If there are unknowns and no review items, the summary is **Incomplete**. A review item takes priority in the summary, and the unknown count stays visible.

The tool reads local values and prints to the pipeline. It does not restart the PC, modify the registry, remove files or send data anywhere. Output excludes names, network addresses, serial numbers and installed software.

## Test the rules

Run `.\test\Run-Tests.ps1`. The tests use synthetic snapshots and require no additional modules. They cover exact thresholds, missing and invalid readings, a partially readable restart state, and text and JSON output.

[Get-WorkstationCheck.ps1](Get-WorkstationCheck.ps1) collects and formats the data. [Measure-Workstation.ps1](Measure-Workstation.ps1) evaluates it separately so the rules can be tested without querying a real PC.
