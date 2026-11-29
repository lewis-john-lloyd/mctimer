"""Rules about the repo itself: CI's supply chain, the hooks, the house style, and the scripts agreeing."""

import re
import subprocess
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
WORKFLOWS = sorted((ROOT / ".github" / "workflows").glob("*.yml"))
HOOKS = ("pre-commit", "commit-msg", "pre-push")
EM_DASH = "\u2014"
SCRIPTS = {
    "windows watcher": ROOT / "windows" / "MCTimer.ps1",
    "windows installer": ROOT / "windows" / "Install-MCTimer.ps1",
    "macos watcher": ROOT / "macos" / "mctimer.sh",
    "macos installer": ROOT / "macos" / "install-mctimer.sh",
}
LOCKDOWN_MODES = {"LogOffForDay", "LogOff", "GameOnly"}


def tracked():
    out = subprocess.run(["git", "-C", str(ROOT), "ls-files"], capture_output=True, text=True, check=True).stdout
    return [ROOT / line for line in out.splitlines() if line]


def test_every_action_is_pinned_to_a_commit_and_the_token_only_reads():
    assert WORKFLOWS
    for path in WORKFLOWS:
        text = path.read_text()
        uses = re.findall(r"uses:\s*(\S+)", text)
        assert uses and all(re.fullmatch(r"[\w.-]+/[\w.-]+@[0-9a-f]{40}", u) for u in uses), (path.name, uses)
        assert re.search(r"(?m)^permissions:\n\s+contents: read\s*$", text), path.name


def test_every_hook_runs_the_push_guard():
    for name in HOOKS:
        text = (ROOT / ".githooks" / name).read_text()
        assert text.startswith("#!/bin/sh") and "tools/push_guard.py" in text, name


def test_no_em_dashes_in_tracked_text():
    found = []
    for path in tracked():
        try:
            text = path.read_text(encoding="utf-8")
        except (UnicodeDecodeError, FileNotFoundError, IsADirectoryError):
            continue
        if EM_DASH in text:
            found.append(str(path.relative_to(ROOT)))
    assert not found, found


def test_the_scripts_are_plain_ascii():
    # Windows PowerShell 5.1 reads a file without a byte order mark as the system code page, so anything
    # beyond ASCII in a message would come out garbled.
    for name, path in SCRIPTS.items():
        assert path.read_bytes().isascii(), name


def test_shell_scripts_keep_lf_line_ends():
    assert "*.sh text eol=lf" in (ROOT / ".gitattributes").read_text()
    for path in (ROOT / "macos").glob("*.sh"):
        assert b"\r" not in path.read_bytes(), path.name


def test_every_script_knows_the_same_lockdown_modes():
    for name, path in SCRIPTS.items():
        found = set(re.findall(r"\b(LogOffForDay|LogOff|GameOnly)\b", path.read_text()))
        assert found == LOCKDOWN_MODES, (name, found)


def test_the_platforms_share_their_defaults():
    win = (ROOT / "windows" / "MCTimer.ps1").read_text()
    mac = (ROOT / "macos" / "mctimer.sh").read_text()
    for setting, minutes in (("Warn", 60), ("Grace", 15), ("FinalWarn", 2)):
        assert re.search(rf"\${setting}Minutes = {minutes}\b", win), setting
        snake = re.sub(r"(?<!^)(?=[A-Z])", "_", setting).upper()
        assert re.search(rf"(?m)^{snake}_MINUTES={minutes}\b", mac), setting
    assert "$Lockdown = 'LogOffForDay'" in win and "LOCKDOWN=LogOffForDay" in mac
