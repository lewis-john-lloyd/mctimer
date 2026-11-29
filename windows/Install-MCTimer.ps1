<#
  Install-MCTimer.ps1
  Run from an elevated PowerShell in the folder that holds MCTimer.ps1.

  Install:     powershell -ExecutionPolicy Bypass -File .\Install-MCTimer.ps1 -ChildUser kidname
  Quick test:  ... -ChildUser kidname -WarnMinutes 1 -GraceMinutes 3
  Fresh hour:  ... -Reset        (clears today's counter, e.g. to grant more time)
  Remove:      ... -Uninstall

  -Lockdown options:
    LogOffForDay  (default) kill Minecraft, log him off, and log him off again
                  if he signs back in before midnight
    LogOff        kill Minecraft and log him off once; he can sign back in,
                  but Minecraft is killed on launch for the rest of the day
    GameOnly      kill Minecraft only; it's killed on launch for the rest of the day
#>
#Requires -RunAsAdministrator
[CmdletBinding(DefaultParameterSetName = 'Install')]
param(
    [Parameter(Mandatory, ParameterSetName = 'Install')]
    [string]$ChildUser,
    [Parameter(ParameterSetName = 'Install')]
    [int]$WarnMinutes = 60,
    [Parameter(ParameterSetName = 'Install')]
    [int]$GraceMinutes = 15,
    [Parameter(ParameterSetName = 'Install')]
    [ValidateSet('LogOffForDay', 'LogOff', 'GameOnly')]
    [string]$Lockdown = 'LogOffForDay',
    [Parameter(Mandatory, ParameterSetName = 'Reset')]
    [switch]$Reset,
    [Parameter(Mandatory, ParameterSetName = 'Uninstall')]
    [switch]$Uninstall
)

$ErrorActionPreference = 'Stop'
$Root       = 'C:\ProgramData\MCTimer'
$Script     = Join-Path $Root 'MCTimer.ps1'
$WatchTask  = 'MCTimer-Watch'
$NotifyTask = 'MCTimer-Notify'
$PS         = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'

if ($Uninstall) {
    foreach ($t in $WatchTask, $NotifyTask) {
        Stop-ScheduledTask -TaskName $t -ErrorAction SilentlyContinue
        Unregister-ScheduledTask -TaskName $t -Confirm:$false -ErrorAction SilentlyContinue
    }
    Remove-Item -LiteralPath $Root -Recurse -Force -ErrorAction SilentlyContinue
    'MCTimer removed.'
    return
}

if ($Reset) {
    Stop-ScheduledTask -TaskName $WatchTask
    Remove-Item -LiteralPath (Join-Path $Root 'state.json') -Force -ErrorAction SilentlyContinue
    Start-ScheduledTask -TaskName $WatchTask
    "Today's timer reset."
    return
}

# --- Check the child account ---
if (-not (Get-LocalUser -Name $ChildUser -ErrorAction SilentlyContinue)) {
    throw "No local account named '$ChildUser'. Sign in as your son, run 'whoami', and use the part after the backslash."
}
try {
    $admins = Get-LocalGroupMember -SID 'S-1-5-32-544' | ForEach-Object { ($_.Name -split '\\')[-1] }
    if ($admins -contains $ChildUser) {
        Write-Warning "$ChildUser is an administrator and could remove this. Make the account a Standard user."
    }
}
catch {
    Write-Warning 'Could not read the Administrators group. Check by hand that the account is a Standard user.'
}

# --- Files: SYSTEM and Administrators full control, Users read-only ---
Stop-ScheduledTask -TaskName $WatchTask -ErrorAction SilentlyContinue
New-Item -ItemType Directory -Path $Root -Force | Out-Null
& icacls.exe $Root /inheritance:r /grant:r '*S-1-5-18:(OI)(CI)F' '*S-1-5-32-544:(OI)(CI)F' '*S-1-5-32-545:(OI)(CI)RX' | Out-Null
if ($LASTEXITCODE) { throw 'icacls failed setting folder permissions.' }
Copy-Item -LiteralPath (Join-Path $PSScriptRoot 'MCTimer.ps1') -Destination $Script -Force
& icacls.exe "$Root\*" /reset | Out-Null

# --- Watcher: SYSTEM, starts at boot and at every logon ---
$watchArgs = '-NoProfile -ExecutionPolicy Bypass -File "{0}" -Mode Watch -ChildUser "{1}" -WarnMinutes {2} -GraceMinutes {3} -Lockdown {4}' -f `
    $Script, $ChildUser, $WarnMinutes, $GraceMinutes, $Lockdown
$watchSettings = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -StartWhenAvailable `
    -ExecutionTimeLimit ([TimeSpan]::Zero) -MultipleInstances IgnoreNew `
    -RestartCount 999 -RestartInterval (New-TimeSpan -Minutes 1)
Register-ScheduledTask -TaskName $WatchTask -Force `
    -Action    (New-ScheduledTaskAction -Execute $PS -Argument $watchArgs) `
    -Trigger   @((New-ScheduledTaskTrigger -AtStartup), (New-ScheduledTaskTrigger -AtLogOn)) `
    -Principal (New-ScheduledTaskPrincipal -UserId 'SYSTEM' -LogonType ServiceAccount -RunLevel Highest) `
    -Settings  $watchSettings | Out-Null

# --- Notifier: runs as the child, on demand only (the watcher starts it) ---
$notifyArgs = '-NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File "{0}" -Mode Notify' -f $Script
$notifySettings = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries `
    -MultipleInstances Parallel -ExecutionTimeLimit (New-TimeSpan -Minutes 5)
Register-ScheduledTask -TaskName $NotifyTask -Force `
    -Action    (New-ScheduledTaskAction -Execute $PS -Argument $notifyArgs) `
    -Principal (New-ScheduledTaskPrincipal -UserId "$env:COMPUTERNAME\$ChildUser" -LogonType Interactive -RunLevel Limited) `
    -Settings  $notifySettings | Out-Null

Start-ScheduledTask -TaskName $WatchTask
"Installed. Watching Java Edition for '$ChildUser': warning after $WarnMinutes min of play, lockdown $GraceMinutes min later ($Lockdown)."
"Log: $Root\mctimer.log"
