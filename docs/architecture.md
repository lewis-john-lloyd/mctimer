# How it fits together

The pieces, what runs where, and the daily state. The reasons behind these choices are in
[decisions.md](decisions.md).

## The pieces

Each machine runs one watcher with the system's own rights, and shows notices in the child's session.

| | Windows 11 | macOS |
|---|---|---|
| Watcher | `MCTimer.ps1 -Mode Watch`, scheduled task `MCTimer-Watch` as SYSTEM, at boot and at every logon | `mctimer.sh`, launchd daemon `com.mctimer.watch` as root, kept alive |
| Notices | `MCTimer.ps1 -Mode Notify`, task `MCTimer-Notify` as the child, started on demand by the watcher | `launchctl asuser` running `say` and `osascript` as the child |
| Logoff | `WTSLogoffSession` on each of the child's sessions | `launchctl bootout gui/<uid>`, then `loginwindow` killed if the session is still there |
| Files | `C:\ProgramData\MCTimer`: SYSTEM and Administrators write, Users read | `/Library/MCTimer`: root writes, everyone reads |

Every 15 seconds the watcher looks for the child's Minecraft: a process owned by the child's account whose
command line carries the game's arguments (`net.minecraft`, `--gameDir` or `--assetIndex`). That finds Java
Edition under the official launcher, Prism, CurseForge and modded installs, and under a renamed `java`; the
launcher itself, and an editor with a file from `.minecraft` open, don't count.

## The day

```mermaid
flowchart LR
    play["Playing: the clock runs<br/>while Minecraft does"] -- "60 min of play" --> warned["Warned: spoken notice and dialog,<br/>a 15 min wall-clock grace"]
    warned -- "2 min left, still playing" --> final["Final notice"]
    final --> locked
    warned -- "grace over" --> locked["Locked out: game closed,<br/>closed on sight until midnight"]
    locked -- "LogOffForDay" --> off["Logged off, and again at any<br/>logon until midnight"]
    locked -- "midnight" --> play
```

The lockdown modes:

- `LogOffForDay` (the default): close Minecraft, log the child off, and log them off again at any logon
  before midnight.
- `LogOff`: close Minecraft and log the child off once; they can sign back in, but Minecraft is closed
  whenever it starts until midnight.
- `GameOnly`: close Minecraft only; it is closed whenever it starts until midnight.

## The daily state

The watcher keeps the day in its folder, written only by SYSTEM or root, and holds it in memory between
polls:

- the date it belongs to (a new date starts a fresh day),
- seconds played today,
- when the warning was given (the grace period counts from there),
- whether the final notice was given,
- whether the day is locked out.

A poll counts at most two poll intervals of play, so a machine that slept or hibernated doesn't count the
gap. The log beside it (`mctimer.log`) records each start, notice, lockdown and logoff.

## Next: one budget across machines

Each machine has its own hour today, so an hour on one and an hour on the other is two hours. The plan is a
small tally on Apps Script with a Google Sheet behind it:

- Each watcher sends its own play time for the day about once a minute while Minecraft runs. The tally
  keeps one figure per machine per day, takes only a larger one (so a figure can't be lowered), and returns
  the day's total.
- The tally records when the total first passes the warning, so every machine counts the same grace period
  and locks out at the same moment. Only the tally can lock or unlock a day.
- The owner grants extra time by editing a cell in the Sheet.
- A machine that can't reach the tally keeps counting on its own, adding the last total it heard; a strict
  setting can close the game when the tally has been out of reach for a few minutes.
- The tally's address and token stay on each machine in a file only SYSTEM or root can read, and in the
  owner's Drive; never in the repo.
