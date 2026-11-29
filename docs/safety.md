# Safety and privacy

How the public repo stays free of the family's data, how the timer holds up against the child it limits,
the gaps it has, and where the data lives.

## Rules for this public repo

- No family data: no names, no Windows or macOS account names, no machine or network names, no logs or
  screenshots from a real machine, and never the tally's Apps Script address, deployment ID or token.
- Test fixtures under `tests/fixtures/` are synthetic: the made-up vocabulary in CLAUDE.md.
- `tools/leak_guard.py` enforces the pattern rules in CI and as part of the hooks, Apps Script addresses
  among them. A deliberate exception is marked on its line with `leak-guard: allow`, and a real value is
  never one.
- `tools/push_guard.py` runs on every commit and push (see [Before pushing](#before-pushing)) and also
  checks against a private list of the family's real values.

## How the timer holds up

The child can read every line of this repo, so the timer must hold up when they know how it works:

- **They can't stop it.** The watcher runs as SYSTEM or root. A Standard user can't end that process,
  disable its task or daemon, or change its script, settings or state, which live in a folder only SYSTEM
  and Administrators (or root) can write.
- **They can't reset the day.** Today's play time is in that folder. Logging off, restarting, or changing
  the clock (which takes an administrator) doesn't clear it.
- **Renaming doesn't hide the game.** Minecraft is found by its game arguments, not its process name.
- **The administrator password is the protection.** An administrator can remove all of it, which is how
  the owner uninstalls it. The child's account must be a Standard user, and they must not know an
  administrator's password.

## Known gaps

Written down here because the child can read the code anyway; a gap that matters gets fixed.

- **Each machine has its own hour.** An hour on the PC and an hour on the Mac is two hours, until the
  shared tally lands ([architecture.md](architecture.md)).
- **A notice can be missed.** The dialog can be dismissed or killed (it runs as the child), and the voice
  needs sound on. The lockdown doesn't depend on either.
- **Only Java Edition is watched.** Bedrock on Windows, and a launcher that hid the game's arguments, get
  past it.
- **The game is closed outright.** Anything since the last autosave is lost if both notices are ignored.
- **Another account.** Play on an account the watcher isn't set for isn't counted. The child should have no
  other account, and no one else's password.

## Repo controls

- Only the owner creates release tags, and a machine is installed from a tag, so nothing reaches a machine
  without the owner reviewing the diff (`/compare/<old tag>...<new tag>`). A tag ruleset on GitHub
  (Settings, Rules, Rulesets: target tags matching `v*`, restrict creations, updates and deletions, with
  only the repository admin role allowed to bypass) makes that a control rather than a convention.
- A machine never updates itself (decision 9).
- CI's token can only read the repo, and every action it uses is pinned to a commit, not a tag that could
  be moved (`tests/test_repo_rules.py` holds both). To update an action, look up the commit its new tag
  points to (`git ls-remote --tags https://github.com/actions/<name>`).

## Where the data lives

Nothing about the family is in this repo.

- **On each machine**, in the timer's folder (`C:\ProgramData\MCTimer` or `/Library/MCTimer`): the child's
  account name in the task or the config, today's state, and the log. Uninstalling removes the folder.
- **In the owner's Drive**: the denylist words file, and once the shared tally lands, its Sheet and its
  address and token.

## Before pushing

This repo is public, so hooks check for family data before it can leave the machine. Turn them on once per
clone with `git config core.hooksPath .githooks`. The pre-commit and commit-msg hooks run the text checks on
the staged changes and the message (`push_guard.py --staged`, `--message`), so a value is caught before it
is in a commit; the pre-push hook runs everything again as the backstop, then the leak guard over the whole
checkout, Ruff and the tests.

Binary files (screenshots, photos, PDFs, archives) are refused outright unless `tests/fixtures/BINARIES`
lists them by hash as made-up fixtures (`tests/fixtures/`) or the repo's own images (`assets/`). A listed
image is refused if it carries EXIF or XMP, and a listed PDF's text is checked like any other file.

The private denylist (`~/.config/mctimer/denylist.txt`) holds the words that identify the family or open
the tally: names, account and machine names, network names, and the tally's deployment ID and token.
`tools/denylist.py` builds it from a words file kept in the owner's Drive. A word matches whole, with "_"
counted as a break (so a file named for it is caught), after invisible characters are dropped and wide
letters folded; file names are checked like lines. A name inside a GitHub address is not checked, since it
is public. Without a denylist the commit or push stops (`MCTIMER_NO_DENYLIST=1` skips that check;
`MCTIMER_PUSH_QUICK=1` skips the tests).
