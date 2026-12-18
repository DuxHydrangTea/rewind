#!/usr/bin/env python3
"""Byte and native terminal parity using genuine archived gameplay controls."""
import argparse
import hashlib
from pathlib import Path
import re
import subprocess
import tempfile

UPPER_SHA = "0cda91e274fd9cf58717ad51e053d08d4d51c4c0381f6114d9d63e6a5aa430bc"
LAN21_SHA = "1189c9f9824ead0bd12cae132e8f12c136e8e22ea7bb80ffa54290849029912b"
DIGEST = re.compile(rb"(?m)^REPLAY_DIGEST ([0-9a-f]{16})$")
HERE = Path(__file__).resolve().parent


def call(binary, *args, env):
    proc = subprocess.run([binary, *args], env=env, cwd=env["HOME"], stdin=subprocess.DEVNULL,
                          capture_output=True, timeout=30, check=False)
    assert proc.returncode == 0, proc
    return proc.stdout


def terminal(stdout):
    matches = DIGEST.findall(stdout)
    assert len(matches) == 1, stdout
    return matches[0]


def signature(path):
    info = path.stat()
    return info.st_ino, info.st_mtime_ns, info.st_ctime_ns, hashlib.sha256(path.read_bytes()).hexdigest()


def cases():
    yield "campaign-low", "--fixture-replay", ()
    yield "campaign-high", "--fixture-replay", ("high",)
    for mode in ("solo", "duo"):
        for room in range(1, 5):
            yield f"ferry-{mode}-{room}", "--fixture-ferry", (str(room), "--"+mode)
    for room in range(1, 6):
        yield f"momentum-{room}", "--fixture-momentum", (str(room),)
    for room in range(1, 8):
        yield f"afterimage-{room}", "--fixture-trace", (str(room),)


def compare(game, baseline, alternate):
    assert hashlib.sha256(baseline.read_bytes()).hexdigest() == LAN21_SHA, "Use archived LAN21."
    with tempfile.TemporaryDirectory(prefix="rewind-coach-replay-", dir="/tmp") as path:
        lab = Path(path)
        home, save, old, new = (lab / child for child in ("home", "save", "old", "new"))
        for directory in (home, save, old, new):
            directory.mkdir(mode=0o700)
        marker = save / "untouched-old-profile"
        marker.write_bytes(b"Opaque legacy fixture. Do not touch.")
        original_profile = signature(marker)
        env = {
            "HOME": str(home), "REWIND_SAVE_DIR": str(save),
            "XDG_CONFIG_HOME": str(lab / "config"), "XDG_DATA_HOME": str(lab / "data"),
        }
        authorized = {}
        for name, fixture, extra in cases():
            previous, current = old / name, new / name
            before = terminal(call(baseline, fixture, previous, *extra, env=env))
            authorized[previous] = signature(previous)
            assert terminal(call(game, "--verify-replay", previous, env=env)) == before, name
            assert terminal(call(game, fixture, current, *extra, env=env)) == before, name
            assert current.read_bytes() == previous.read_bytes(), name
            print(f"PASS {name} identical bytes and native terminal {before.decode()}")
        fixture = alternate.read_bytes()
        if alternate.suffix == ".hex":
            fixture = bytes.fromhex(fixture.decode("ascii"))
        assert fixture[:4] == b"RWM1" and len(fixture) == 104+635
        assert hashlib.sha256(fixture).hexdigest() == UPPER_SHA
        prior_alt = old / "momentum-3-upper"
        prior_alt.write_bytes(fixture)
        authorized[prior_alt] = signature(prior_alt)
        assert terminal(call(game, "--verify-replay", prior_alt, env=env)) == terminal(
            call(baseline, "--verify-replay", prior_alt, env=env))
        assert authorized == {p: signature(p) for p in authorized}
        assert list(save.iterdir()) == [marker] and signature(marker) == original_profile
        assert not (lab / "config").exists() and not (lab / "data").exists()
    print("PASS archived parity: 8 RWF1, 6 RWM1 (including the 635-tick upper route), 7 RWD1 and 2 RWP1; source and profile untouched")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--game", type=Path, required=True)
    parser.add_argument("--baseline", type=Path, required=True)
    parser.add_argument("--momentum-alt", type=Path, default=HERE / "rwm703-upper.hex")
    a = parser.parse_args()
    compare(*(p.resolve(strict=True) for p in (a.game, a.baseline, a.momentum_alt)))
