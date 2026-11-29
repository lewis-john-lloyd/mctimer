# Development

## Setup

```
python3 -m venv .venv
.venv/bin/pip install -r requirements-dev.txt
git config core.hooksPath .githooks
```

Then build the private denylist (CLAUDE.md, "Before every push"). Without it, commits stop.

## Checks

The same checks run in three places:

- **pre-commit and commit-msg hooks**: the staged changes and the message, against the leak patterns and
  the denylist.
- **pre-push hook**: every commit being pushed, again, then the leak guard over the whole checkout, Ruff
  and the tests.
- **CI** (`.github/workflows/ci.yml`), on three runners:
  - Ubuntu: the leak guard, Ruff, shellcheck on `macos/`, and the tests, the macOS watcher's run included
    (it works with Linux's `ps`).
  - macOS: the watcher's run against macOS's own `ps` and bash 3.2.
  - Windows: both scripts parse in Windows PowerShell 5.1 (what the tasks run), PSScriptAnalyzer
    (`PSScriptAnalyzerSettings.psd1`), and the watcher's run (`tests/windows/watcher.tests.ps1`).

  CI has no denylist; that check only runs on the owner's machines.

The watcher runs use a scratch folder (`-Root` on Windows, `MCTIMER_ROOT` on macOS), the current user as
the child, `GameOnly` mode and limits of a few seconds, and a stand-in process whose command line carries
Minecraft's game arguments. They check that the clock waits for the game, the warning comes, the lockdown
closes the game, and a relaunch is closed too. Logoff, the dialog and the voice need a desktop session, so
they are checked by hand with the installers' quick-test settings.

To run them by hand:

```
.venv/bin/python tools/leak_guard.py
.venv/bin/python -m ruff check tests tools
.venv/bin/python -m ruff format --check tests tools
shellcheck macos/*.sh
.venv/bin/python -m pytest -q
```

## Releases

Ordinary commits leave the version alone. A release is a tag the owner creates, and a machine is installed
from a tag (decision 9). Versions are semantic before 1.0: minor for anything new to use (a setting, a
lockdown mode, a platform, the shared tally), patch for fixes, hardening, tooling and docs. A release that
changes the state file's layout says so in its notes, since an installed watcher must start a fresh day
from an old one.
