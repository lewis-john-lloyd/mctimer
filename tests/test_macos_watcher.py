"""macos/mctimer.sh end to end: a stand-in Minecraft process, a few seconds of play, the warning, the lockdown,
and the game closed again when it comes back. Runs on macOS and Linux (no launchctl there, so no notices are
shown and no one is logged out; the log still records each notice)."""

import getpass
import os
import shutil
import subprocess
import sys
import time
from pathlib import Path

import pytest

ROOT = Path(__file__).resolve().parents[1]
WATCHER = ROOT / "macos" / "mctimer.sh"

pytestmark = pytest.mark.skipif(sys.platform == "win32" or not shutil.which("bash"), reason="needs bash and ps")


def fake_minecraft(*extra):
    """A process whose command line carries Minecraft: Java Edition's game arguments."""
    code = "import time; time.sleep(600)"
    args = ["net.minecraft.client.main.Main", "--gameDir", "/tmp/example", *extra]
    return subprocess.Popen([sys.executable, "-c", code, *args])


def wait_for(condition, seconds, what, log):
    deadline = time.monotonic() + seconds
    while time.monotonic() < deadline:
        if condition():
            return
        time.sleep(0.25)
    raise AssertionError(f"timed out waiting for {what}\n{log.read_text() if log.exists() else '(no log)'}")


@pytest.fixture
def watcher(tmp_path):
    """Start the watcher on a scratch folder, counting the current user's processes, in GameOnly mode."""
    procs = []

    def start(**settings):
        config = {"CHILD_USER": getpass.getuser(), "LOCKDOWN": "GameOnly", "POLL": 1, **settings}
        (tmp_path / "config").write_text("".join(f'{k}="{v}"\n' for k, v in config.items()))
        env = {**os.environ, "MCTIMER_ROOT": str(tmp_path)}
        procs.append(subprocess.Popen(["bash", str(WATCHER)], env=env))
        log = tmp_path / "mctimer.log"
        wait_for(lambda: log.exists() and "Watcher started" in log.read_text(), 10, "the watcher to start", log)
        return log

    yield start
    for proc in procs:
        proc.kill()
        proc.wait()


def test_the_clock_runs_only_while_minecraft_does_and_the_lockdown_holds(watcher, tmp_path):
    log = watcher(WARN_SECONDS=3, GRACE_SECONDS=4)
    time.sleep(4)
    assert "NOTICE" not in log.read_text(), "warned before Minecraft ran"

    game = fake_minecraft()
    try:
        wait_for(lambda: "Minecraft time is up" in log.read_text(), 15, "the warning", log)
        wait_for(lambda: game.poll() is not None, 20, "the lockdown to close Minecraft", log)
        assert "Lockdown" in log.read_text()

        again = fake_minecraft()
        wait_for(lambda: again.poll() is not None, 10, "a relaunch to be closed", log)
        assert (tmp_path / "state").read_text().split()[-1] == "1"  # locked out
    finally:
        for proc in (game,):
            if proc.poll() is None:
                proc.kill()


def test_a_process_without_minecraft_arguments_is_left_alone(watcher):
    log = watcher(WARN_SECONDS=1, GRACE_SECONDS=1)
    other = subprocess.Popen([sys.executable, "-c", "import time; time.sleep(600)", "minecraft-notes.txt"])
    try:
        time.sleep(5)
        assert other.poll() is None
        assert "NOTICE" not in log.read_text()
    finally:
        other.kill()
        other.wait()
