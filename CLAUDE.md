# Working in this repo

This repo is public. The family never goes in it: no names of the people in the household, no Windows or
macOS account names, no machine names, no Wi-Fi names, no screenshots or logs from a real machine, and
never the shared tally's Apps Script address, deployment ID or token. Fixtures and examples are made up.

The timer is built for one family's machines, but nothing in the code is about a particular child or
machine. Their real settings live on each machine and in the owner's Drive, never in a default, a comment,
a test or a commit message.

The code must not rely on being secret. Anyone, the child included, can read it, so a limit holds because
of who can write what (SYSTEM and root own the watcher and its state), not because a gap is hidden. A known
gap is written down in `docs/safety.md` and fixed, not left out.

## Made-up vocabulary

Examples, tests, docstrings and commit messages use only these, even when the example is about a real
situation. Never copy a name, a path or a log line from a real machine or the conversation.

- People: `alex` (the child whose play is limited), `sam` (a parent), and `partner`.
- Accounts: `alex` on both platforms. Machines: `example-pc`, `example-mac`. Network: `example-wifi`.
- The tally: `https://script.example.com/tally` and the token `example-token`, only in tests.

## Before every push

1. The hooks must be on: `git config core.hooksPath .githooks` (pre-commit and commit-msg check each
   commit, pre-push checks the push). Never commit or push with `--no-verify`.
2. The denylist must exist at `~/.config/mctimer/denylist.txt`. In a fresh session, build it before the
   first commit: download `mctimer-denylist-words.txt` from the owner's Drive, then
   `python tools/denylist.py --words mctimer-denylist-words.txt > ~/.config/mctimer/denylist.txt`. The
   words file and the denylist stay outside the repo.
3. When a guard reports a real value, change it to a made-up one and amend the commit. A real value is
   never marked `leak-guard: allow`. When a word that belongs on the list isn't there, add it to the Drive
   words file.
4. Real values seen while debugging (a log from a real machine, an account name, the tally's address) stay
   out of comments, docstrings, tests and commit messages.

## Working on the scripts

- Both platforms behave the same: the same settings, defaults, lockdown modes and notices.
  `tests/test_repo_rules.py` holds them together, so a change to one platform is a change to both.
- The scripts are plain ASCII (Windows PowerShell 5.1 misreads anything else) and the shell scripts keep LF
  line ends.
- A test that runs the macOS watcher as the current user kills any of that user's processes whose command
  line carries Minecraft's game arguments, the shell running a command that mentions them included. Keep
  those strings out of the commands you run while it is running.

## Decisions

Design choices are recorded in `docs/decisions.md` as Decided, Why and Cost. A new decision goes at the end;
one that is reversed stays, marked as replaced, with a pointer to the one that replaced it.

## Style

No em dashes in code, docs or messages (a test checks).
