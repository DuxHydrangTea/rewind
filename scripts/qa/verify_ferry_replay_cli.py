#!/usr/bin/env python3
"""Check eight real Ga Đổi Bến tapes with the pinned, read-only release CLI."""
import argparse
import hashlib
import os
import re
from pathlib import Path
import struct
import subprocess
import sys
import tempfile

sys.dont_write_bytecode = True


def identity(path):
    st = path.stat()
    return st.st_ino, st.st_mtime_ns, st.st_ctime_ns, hashlib.sha256(path.read_bytes()).digest()


def check(package, game):
    sys.path.insert(0, str(package / "scripts"))
    from rewind_replay_verify import fnv64

    build = (package / "VERSION").read_text(encoding="ascii").strip()
    tag = re.fullmatch(r"rewind-lan-([1-9][0-9]{0,3})", build)
    assert tag and int(tag[1]) >= 21, build
    sha = hashlib.sha256(game.read_bytes()).hexdigest()
    with tempfile.TemporaryDirectory(prefix="rewind-ferry-cli-", dir="/tmp") as temp:
        lab = Path(temp)
        profile = lab / "profile-never-consult"
        profile.mkdir()
        marker = profile / "opaque-local-file"
        marker.write_bytes(b"canary: untouched")
        native_env = {"HOME": str(lab), "REWIND_SAVE_DIR": "", "XDG_CONFIG_HOME": str(lab / "no-config")}
        caller_env = {
            "HOME": str(profile), "REWIND_SAVE_DIR": str(profile), "XDG_CONFIG_HOME": str(profile),
            "XDG_DATA_HOME": str(profile), "DISPLAY": ":32767", "WAYLAND_DISPLAY": "does-not-exist",
        }
        sources = {marker: identity(marker)}
        finishes = set()

        def verify(path, status=None, pin=sha):
            result = subprocess.run(
                [sys.executable, "-B", package / "scripts" / "rewind_replay_verify.py",
                 path, "--build", build, "--expect-binary", pin],
                env=caller_env, cwd=lab, stdin=subprocess.DEVNULL,
                capture_output=True, timeout=45, check=False)
            if status is None:
                assert result.returncode == 0 and result.stdout.startswith(
                    f"VERIFIED {build} / FERRY / read-only local replay\n".encode("ascii")), result
            else:
                assert result.returncode == 2 and result.stderr.startswith(status + b": "), result
                assert not result.stdout and os.fsencode(temp) not in result.stderr, result
            return result.stdout

        for mode in ("solo", "duo"):
            for i in range(1, 5):
                path = lab / f"{mode}-{i}.rewind"
                native = subprocess.run(
                    [game, "--fixture-ferry", path, str(i), "--" + mode],
                    env=native_env, cwd=lab, stdin=subprocess.DEVNULL,
                    capture_output=True, timeout=30, check=True)
                sources[path] = identity(path)
                wire = path.read_bytes()
                assert wire[:4] == b"RWF1" and wire[4] == i and wire[5] == (mode == "duo")
                assert any(b >> 6 for b in wire[104:]) == (mode == "duo")
                ticks = struct.unpack_from("<I", wire, 20)[0]
                output = verify(path)
                assert f"ROOM {800+i} / {mode.upper()} / {ticks} active ticks\n".encode("ascii") in output
                digest = native.stdout.strip()
                assert output.splitlines()[-1] == digest and digest not in finishes, (output, native)
                finishes.add(digest)

        # Reseal innocuous, local copies to distinguish the envelope,
        # exact berth/role, native-terminal proof, and binary authorization.
        before = (lab / "solo-3.rewind").read_bytes()
        for label, at, mask, status in (
                ("layout", 40, 1, b"SCOPE_MISMATCH"),
                ("order", 48, 1, b"SCOPE_MISMATCH"),
                ("role", 5, 1, b"SCOPE_MISMATCH"),
                ("terminal", 24, 1, b"INVALID_PROOF"),
                ("operator", 104, 64, b"MALFORMED"),
                ("abi", 6, 8, b"UNSUPPORTED_VERSION")):
            changed = bytearray(before)
            changed[at] ^= mask
            struct.pack_into("<Q", changed, 32, fnv64(changed[:32], changed[40:]))
            path = lab / (label + ".rewind")
            path.write_bytes(changed)
            sources[path] = identity(path)
            verify(path, status)
        verify(lab / "duo-3.rewind", b"BUILD_REFUSED", pin="0"*64)
        assert sorted(profile.iterdir()) == [marker]
        assert sources == {path: identity(path) for path in sources}
        assert not (lab / "no-config").exists()
    print("PASS Ga Doi Ben replay CLI: eight real pinned proofs, exact role/berth/finish refusal, no source or profile writes")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--package", required=True, type=Path)
    parser.add_argument("--game", required=True, type=Path)
    args = parser.parse_args()
    check(args.package.resolve(strict=True), args.game.resolve(strict=True))
