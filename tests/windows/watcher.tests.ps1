# windows/MCTimer.ps1 end to end, run by CI on a Windows runner: a stand-in Minecraft process, a few seconds
# of play, the warning, the lockdown, and the game closed again when it comes back. GameOnly mode, so no one
# is logged off; the notify task isn't installed, so notices are only logged.
$ErrorActionPreference = 'Stop'
$repo = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
$root = Join-Path ([IO.Path]::GetTempPath()) ('mctimer-test-' + [guid]::NewGuid())
New-Item -ItemType Directory -Path $root | Out-Null
$log = Join-Path $root 'mctimer.log'

function Start-FakeMinecraft {
    # A process whose command line carries Minecraft: Java Edition's game arguments.
    Start-Process -FilePath powershell.exe -PassThru -WindowStyle Hidden -ArgumentList @(
        '-NoProfile', '-Command', '"Start-Sleep 600 # net.minecraft.client.main.Main --gameDir example"')
}

function Test-Log([string]$Text) {
    (Test-Path -LiteralPath $log) -and ((Get-Content -LiteralPath $log -Raw) -like "*$Text*")
}

function Wait-Until([scriptblock]$Condition, [int]$Seconds, [string]$What) {
    $deadline = (Get-Date).AddSeconds($Seconds)
    while ((Get-Date) -lt $deadline) {
        if (& $Condition) { return }
        Start-Sleep -Milliseconds 500
    }
    $text = if (Test-Path -LiteralPath $log) { Get-Content -LiteralPath $log -Raw } else { '(no log)' }
    throw "Timed out waiting for $What`n$text"
}

$watcher = Start-Process -FilePath powershell.exe -PassThru -WindowStyle Hidden -ArgumentList @(
    '-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', "`"$repo\windows\MCTimer.ps1`"",
    '-Mode', 'Watch', '-ChildUser', $env:USERNAME, '-Root', "`"$root`"",
    '-WarnMinutes', '0.05', '-GraceMinutes', '0.1', '-PollSeconds', '1', '-Lockdown', 'GameOnly')
$games = @()
try {
    Wait-Until { Test-Log 'Watcher started' } 60 'the watcher to start'
    Start-Sleep -Seconds 4
    if (Test-Log 'NOTICE') { throw 'Warned before Minecraft ran' }

    $games += Start-FakeMinecraft
    Wait-Until { Test-Log 'Minecraft time is up' } 30 'the warning'
    Wait-Until { $games[0].HasExited } 30 'the lockdown to close Minecraft'
    if (-not (Test-Log 'Lockdown')) { throw 'No lockdown logged' }

    $games += Start-FakeMinecraft
    Wait-Until { $games[1].HasExited } 15 'a relaunch to be closed'
    $state = Get-Content -LiteralPath (Join-Path $root 'state.json') -Raw | ConvertFrom-Json
    if (-not $state.LockedOut) { throw 'State is not locked out' }
    'PASS: windows watcher'
}
finally {
    Stop-Process -Id $watcher.Id -Force -ErrorAction SilentlyContinue
    foreach ($g in $games) { Stop-Process -Id $g.Id -Force -ErrorAction SilentlyContinue }
    if (Test-Path -LiteralPath $log) { Get-Content -LiteralPath $log }
    Remove-Item -LiteralPath $root -Recurse -Force -ErrorAction SilentlyContinue
}
