# Decisions

Why the timer is built the way it is, for the choices the code alone doesn't explain. Each says what was
decided, why, and what it costs. A new decision goes at the end; one that is reversed stays, marked as
replaced, with a pointer to the one that replaced it.

## 1. Scripts the system already has, not an app

**Decided.** The timer is a PowerShell script on Windows and a bash script on macOS, each with an
installer. Nothing is compiled and nothing is installed but the scripts, a scheduled task or launchd
daemon, and their folder.

**Why.** Windows PowerShell 5.1 and bash 3.2 ship with every Windows 11 and macOS machine, so there is no
runtime to install or keep updated, and the whole timer can be read in a few minutes before it is
installed.

**Cost.** Two scripts in two languages do the same job, so every change is made twice. A test holds their
settings, defaults and lockdown modes together.

## 2. Microsoft Family Safety and Screen Time stay the backstop, not the timer

**Decided.** The timer doesn't use Family Safety's app limits or macOS Screen Time. They can still be set
up beside it.

**Why.** Java Edition runs as `java` or `javaw`, which both of them track badly or not at all, and neither
can say "save and quit" in words before the limit. Both are also hard to inspect when they stop working.

**Cost.** The timer has to do its own enforcement, and its own tamper resistance.

## 3. Minecraft is found by its game arguments, not its process name

**Decided.** A process counts as Minecraft when the child's account owns it and its command line carries
the game's own arguments (`net.minecraft`, `--gameDir` or `--assetIndex`).

**Why.** Java Edition's process is a Java runtime under any of several launchers, and a renamed `java`
would get past a check on the name. The game's arguments are there whichever launcher starts it.

**Cost.** Only Java Edition is covered. Bedrock (Windows only) needs Family Safety or a check of its own.
A launcher that hid the game's arguments would get past it.

## 4. The clock counts play; the grace period counts the wall clock

**Decided.** The hour is time spent with Minecraft running, summed across the day. The fifteen minutes after
the warning run on the wall clock, whether or not the game is still open.

**Why.** Quitting and relaunching must not reset the hour, and once warned, the child should not be able
to stretch the grace period by quitting and coming back.

**Cost.** A child who quits at the warning and later wants the computer for something else is still logged
off when the grace period ends, unless the mode is `GameOnly`.

## 5. The watcher runs as SYSTEM or root, and owns its state

**Decided.** The watcher runs as SYSTEM (a scheduled task) or root (a launchd daemon). Its script, settings,
state and log live in a folder only SYSTEM and Administrators, or root, can write. Notices run in the
child's session, started by the watcher.

**Why.** A Standard user can't stop, edit or reset any of it, so the limit holds without hiding anything.

**Cost.** The child's account must be a Standard user, and an administrator's password is the whole of
the protection. Any process the child runs can still be read by them, the notifier included, so a notice
can be dismissed or killed; the lockdown doesn't depend on it.

## 6. Notices are spoken as well as shown

**Decided.** Each notice is spoken aloud and shown in a dialog on top of other windows.

**Why.** A fullscreen game hides toast notifications, and on Windows it suppresses them, so a dialog alone
can go unseen. A voice is heard over the game.

**Cost.** Speakers or headphones must be on. A notice can't be made to show over an exclusive-fullscreen
game on every machine.

## 7. Three lockdown modes, logged off for the day by default

**Decided.** At the end of the grace period the watcher can log the child off for the rest of the day
(`LogOffForDay`, the default), log them off once (`LogOff`), or only close the game (`GameOnly`). In every
mode Minecraft is closed whenever it starts until midnight.

**Why.** The limit was asked for as the computer locking down after an hour and fifteen minutes, but a
family may want the machine left usable for homework.

**Cost.** The game is closed outright, so anything since its last autosave is lost if the child ignored
both notices.

## 8. A public repo that does not rely on being secret

**Decided.** The repo is public, with the same guards as the owner's other public repos: hooks and CI that
refuse the family's data, actions pinned to commits, a read-only CI token, and release tags only the owner
can create.

**Why.** Rulesets that protect tags are free on public repos. The timer is meant to hold up when the child
reads it, so its strength is in who can write what, not in the code being hidden.

**Cost.** Every known gap is readable by the child, so a gap that matters has to be fixed rather than left
quiet (docs/safety.md lists them).

## 9. Each machine installs a tag the owner chose, and never updates itself

**Decided.** A machine runs the release the owner installed on it. There is no self-update.

**Why.** The watcher runs as SYSTEM or root on a child's machine, so a release that updated itself would
let anything that can push a tag run code there. Installing by hand from a reviewed tag keeps a person
between a change and the machine.

**Cost.** Every release has to be installed on each machine by hand.
