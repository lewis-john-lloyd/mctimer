# mctimer

A daily time limit for Minecraft: Java Edition on a child's Windows 11 and macOS accounts. The clock runs
only while the game does. After an hour of play the child hears a spoken warning and sees a dialog telling
them to save and quit; fifteen minutes later the game is closed and, by default, the account is logged
off for the rest of the day. Everything else on the machine keeps working until then.

- `windows/`: `MCTimer.ps1` (the watcher, run as SYSTEM by a scheduled task) and `Install-MCTimer.ps1`
- `macos/`: `mctimer.sh` (the watcher, run as root by launchd) and `install-mctimer.sh`

Each machine keeps its own hour for now. A shared daily budget across machines, kept in a small Apps
Script tally, is the next piece ([docs/architecture.md](docs/architecture.md)).

Start with:

- [docs/architecture.md](docs/architecture.md): the pieces, what runs where, and the daily state
- [docs/decisions.md](docs/decisions.md): what was decided, why, and what it costs
- [docs/safety.md](docs/safety.md): how this public repo stays free of the family's data, and the timer's
  known gaps
- [docs/development.md](docs/development.md): setup, the hooks, CI and releases

## Install

On Windows, from an elevated PowerShell in `windows/`:

```
powershell -ExecutionPolicy Bypass -File .\Install-MCTimer.ps1 -ChildUser alex
```

On macOS, from Terminal in `macos/`:

```
sudo bash install-mctimer.sh alex
```

`alex` is the child's account name (`whoami` on Windows, after the backslash; `ls /Users` on macOS). The
account must be a Standard user. Both installers take the warning and grace minutes and a lockdown mode
(`LogOffForDay`, `LogOff` or `GameOnly`); a quick test is `-WarnMinutes 1 -GraceMinutes 3` on Windows and
`alex 1 3` on macOS. `-Reset` / `--reset` gives a fresh hour for today, and `-Uninstall` / `--uninstall`
removes everything. Install from a release tag the owner chose, not from `main`.

## Rules for this public repo

The family never goes in it: no names, account or machine names, logs or screenshots from a real machine,
and never the tally's address or token. Fixtures are made up, and the hooks and CI check every commit
([docs/safety.md](docs/safety.md)).
