#!/usr/bin/env python3
"""Native manual save: SIGKILL precisely after staging/fsync, before rename."""
import argparse
import os
from pathlib import Path
import select
import subprocess
import tempfile


def run():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--game", required=True, type=Path)
    args = parser.parse_args()
    game = args.game.resolve()
    with tempfile.TemporaryDirectory(prefix="rewind-interrupt-", dir="/tmp") as temp:
        profile = Path(temp)
        (profile / "lab-token").write_bytes(b"disposable QA")
        (profile / "workshop-dummy").write_bytes(b"unrelated bytes")
        env = dict(os.environ, REWIND_SAVE_DIR="", XDG_CONFIG_HOME=str(profile / "unused"))
        cmd = [str(game), "--fixture-suspend-interrupt", temp]
        check = lambda *xs: subprocess.check_output([str(game), *map(str, xs)], env=env, cwd=profile)
        seen = {}
        for phase in ("seed", "stage"):
            seen[phase] = check(*cmd[1:], phase).strip()
        assert seen["seed"] != seen["stage"]
        owned = profile / "campaign-suspend"
        mode = owned / "standard"
        latest, previous = mode / "latest.suspend", mode / "previous.suspend"
        saved = {path: (path.read_bytes(), path.stat().st_ino, path.stat().st_mtime_ns)
                 for path in (latest, previous, profile / "workshop-dummy", profile / "lab-token")}
        proc = subprocess.Popen([*cmd, "stop"], cwd=profile, env=env, stdout=subprocess.PIPE,
                                stderr=subprocess.PIPE)
        try:
            readable, _, _ = select.select([proc.stdout], [], [], 8)
            assert readable and proc.stdout.readline().strip() == b"WRITTEN_AND_FSYNCED_BEFORE_RENAME"
            staging = list(owned.glob(".incoming-*/next"))
            assert len(staging) == 1 and staging[0].read_bytes() != saved[latest][0]
            proc.kill()
            assert proc.wait(5) == -9
        finally:
            if proc.poll() is None:
                proc.kill()
                proc.wait(5)
            proc.communicate()
        for path, (contents, ino, stamp) in saved.items():
            assert (path.read_bytes(), path.stat().st_ino, path.stat().st_mtime_ns) == (contents, ino, stamp), path
        assert check("--verify-suspend", latest, "standard").split()[:2] == seen["stage"].split()
        assert check("--verify-suspend", previous, "standard").split()[:2] == seen["seed"].split()
        retried = check(*cmd[1:], "retry").strip()
        assert retried != seen["stage"]
        assert check("--verify-suspend", latest, "standard").split()[:2] == retried.split()
        assert previous.read_bytes() == saved[latest][0]
        assert not (profile / "unused").exists()
        assert set(p.name for p in mode.iterdir()) == {"latest.suspend", "previous.suspend"}
        print("PASS L10 #28: SIGKILL after fsync, before rename; prior two bytes/inodes unchanged, exact retry")


if __name__ == "__main__":
    run()
