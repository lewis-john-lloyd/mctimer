<#
  MCTimer.ps1
  Daily play limit for Minecraft: Java Edition on one Windows account.
  The clock only runs while the child's Java Minecraft process is running.

  Modes
    Watch   Runs as SYSTEM (scheduled task MCTimer-Watch). Tracks play time, warns, enforces.
    Notify  Runs in the child's session (task MCTimer-Notify, started by Watch). Speaks and shows the notice.

  Install with Install-MCTimer.ps1. Don't run Watch mode by hand.
#>
param(
    [ValidateSet('Watch', 'Notify')]
    [string]$Mode = 'Watch',
    [string]$ChildUser,
    [double]$WarnMinutes = 60,
    [double]$GraceMinutes = 15,
    [double]$FinalWarnMinutes = 2,
    [ValidateSet('LogOffForDay', 'LogOff', 'GameOnly')]
    [string]$Lockdown = 'LogOffForDay',
    [int]$PollSeconds = 15,
    # Tests point this at a scratch folder; the installed tasks use the default.
    [string]$Root = 'C:\ProgramData\MCTimer'
)

$StateFile  = Join-Path $Root 'state.json'
$NoticeFile = Join-Path $Root 'notice.txt'
$LogFile    = Join-Path $Root 'mctimer.log'
$NotifyTask = 'MCTimer-Notify'

# =====================================================================
# Notify mode: runs as the child. Speaks the notice (audible even over a
# fullscreen game) and shows a topmost message box.
# =====================================================================
if ($Mode -eq 'Notify') {
    $text = Get-Content -LiteralPath $NoticeFile -Raw -ErrorAction SilentlyContinue
    if (-not $text) { exit }
    $text = $text.Trim()

    Add-Type -AssemblyName System.Speech
    Add-Type -AssemblyName System.Windows.Forms

    $voice = New-Object System.Speech.Synthesis.SpeechSynthesizer
    $voice.Volume = 100
    [void]$voice.SpeakAsync($text)

    [void][System.Windows.Forms.MessageBox]::Show(
        $text, 'Minecraft timer',
        [System.Windows.Forms.MessageBoxButtons]::OK,
        [System.Windows.Forms.MessageBoxIcon]::Warning,
        [System.Windows.Forms.MessageBoxDefaultButton]::Button1,
        [System.Windows.Forms.MessageBoxOptions]::DefaultDesktopOnly)

    while ($voice.State -eq [System.Speech.Synthesis.SynthesizerState]::Speaking) {
        Start-Sleep -Milliseconds 200
    }
    exit
}

# =====================================================================
# Watch mode: runs as SYSTEM, so a Standard user can't kill or edit it.
# =====================================================================
if (-not $ChildUser) { throw 'ChildUser is required in Watch mode.' }
$ErrorActionPreference = 'Stop'

Add-Type -Namespace MCTimer -Name Wts -MemberDefinition @'
[DllImport("wtsapi32.dll", SetLastError = true)]
public static extern bool WTSLogoffSession(IntPtr hServer, int sessionId, bool bWait);
'@

function Add-LogLine([string]$Message) {
    Add-Content -LiteralPath $LogFile -Value ('{0:yyyy-MM-dd HH:mm:ss}  {1}' -f (Get-Date), $Message)
}

function Get-Today { (Get-Date).ToString('yyyy-MM-dd') }

function New-State {
    [pscustomobject]@{
        Date        = Get-Today
        PlaySeconds = 0.0
        WarnedAt    = $null
        FinalWarned = $false
        LockedOut   = $false
    }
}

function Read-State {
    $s = $null
    try { $s = Get-Content -LiteralPath $StateFile -Raw | ConvertFrom-Json } catch { $s = $null }
    if (-not $s -or $s.Date -ne (Get-Today)) { $s = New-State }
    $s
}

function Save-State($State) {
    $State | ConvertTo-Json | Set-Content -LiteralPath $StateFile -Encoding UTF8
}

# Java Edition runs as java/javaw (or a renamed copy) with Minecraft game
# arguments on its command line. The native Minecraft Launcher, and things
# like Notepad opening a file in .minecraft, don't match.
function Get-ChildMinecraft {
    $procs = Get-CimInstance Win32_Process -Filter "CommandLine LIKE '%minecraft%'" -ErrorAction SilentlyContinue |
        Where-Object { $_.CommandLine -match 'net\.minecraft|--gameDir|--assetIndex' }
    foreach ($p in $procs) {
        $owner = Invoke-CimMethod -InputObject $p -MethodName GetOwner -ErrorAction SilentlyContinue
        if ($owner -and $owner.User -ieq $ChildUser) { $p }
    }
}

function Stop-Minecraft($Procs) {
    foreach ($p in $Procs) { Stop-Process -Id $p.ProcessId -Force -ErrorAction SilentlyContinue }
}

function Get-ChildSessionIds {
    Get-Process -IncludeUserName -ErrorAction SilentlyContinue |
        Where-Object { $_.SessionId -gt 0 -and $_.UserName -and ($_.UserName -split '\\')[-1] -ieq $ChildUser } |
        Select-Object -ExpandProperty SessionId -Unique
}

function Send-Notice([string]$Text) {
    Set-Content -LiteralPath $NoticeFile -Value $Text -Encoding UTF8
    try { Start-ScheduledTask -TaskName $NotifyTask } catch { Add-LogLine "Notify task failed: $($_.Exception.Message)" }
    Add-LogLine "NOTICE: $Text"
}

function Invoke-ChildLogoff([string]$Text) {
    $ids = @(Get-ChildSessionIds)
    if (-not $ids.Count) { return }
    Send-Notice $Text
    Start-Sleep -Seconds 10
    foreach ($id in $ids) {
        $ok = [MCTimer.Wts]::WTSLogoffSession([IntPtr]::Zero, [int]$id, $false)
        Add-LogLine "Logoff session $id for $ChildUser -> $ok"
    }
}

Add-LogLine "Watcher started: user=$ChildUser warn=${WarnMinutes}m grace=${GraceMinutes}m lockdown=$Lockdown"
$state   = Read-State
$lastUtc = [datetime]::UtcNow

while ($true) {
    Start-Sleep -Seconds $PollSeconds
    try {
        $now     = Get-Date
        $nowUtc  = [datetime]::UtcNow
        # Cap each step so sleep/hibernate gaps don't count as play time.
        $step    = [math]::Min(($nowUtc - $lastUtc).TotalSeconds, 2 * $PollSeconds)
        $lastUtc = $nowUtc

        if ($state.Date -ne (Get-Today)) {
            $state = New-State
            Add-LogLine 'New day: counters reset'
        }

        $mc = @(Get-ChildMinecraft)

        # Already locked out today: kill Minecraft on sight, and optionally
        # keep the account logged off for the rest of the day.
        if ($state.LockedOut) {
            if ($mc.Count) {
                Stop-Minecraft $mc
                Send-Notice 'Minecraft is done for today.'
            }
            if ($Lockdown -eq 'LogOffForDay') {
                Invoke-ChildLogoff 'Computer time is over for today. Logging off.'
            }
            continue
        }

        # The clock only runs while Java Edition is running.
        if ($mc.Count) { $state.PlaySeconds += $step }

        if (-not $state.WarnedAt -and $state.PlaySeconds -ge $WarnMinutes * 60) {
            $state.WarnedAt = $now.ToString('o')
            Send-Notice "Minecraft time is up. Save your world and quit now. Lockdown in $GraceMinutes minutes."
        }

        # After the warning, the grace period is wall-clock time.
        if ($state.WarnedAt) {
            $remaining = ([datetime]$state.WarnedAt).AddMinutes($GraceMinutes) - $now

            if (-not $state.FinalWarned -and $GraceMinutes -gt $FinalWarnMinutes -and
                $remaining.TotalMinutes -le $FinalWarnMinutes -and $mc.Count) {
                $state.FinalWarned = $true
                Send-Notice "$FinalWarnMinutes minutes left. Save and quit Minecraft now."
            }

            if ($remaining.TotalSeconds -le 0) {
                $state.LockedOut = $true
                Save-State $state
                Add-LogLine 'Lockdown'
                Stop-Minecraft $mc
                if ($Lockdown -ne 'GameOnly') {
                    Invoke-ChildLogoff 'Time is up. Logging off now.'
                }
                elseif ($mc.Count) {
                    Send-Notice 'Minecraft is done for today.'
                }
            }
        }

        Save-State $state
    }
    catch {
        Add-LogLine "Error: $($_.Exception.Message)"
    }
}
