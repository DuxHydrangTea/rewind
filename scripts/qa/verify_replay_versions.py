#!/usr/bin/env python3
"""Local regression using native numbered releases and exclusively private profiles."""
import hashlib
import os
from pathlib import Path
import re
import subprocess
import sys
import tempfile

sys.dont_write_bytecode = True
ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "scripts"))
import rewind_replay_verify as verify


def digest_line(result):
    found = re.findall(rb"^REPLAY_DIGEST ([0-9a-f]{16})$", result.stdout, flags=re.M)
    assert len(found) == 1, result
    return found[0]


def seal(data):
    if data[:4] == b"RPR1":
        data[80:112] = hashlib.sha256(data[:80] + data[112:]).digest()
    else:
        data[32:40] = verify.fnv64(data[:32], data[40:]).to_bytes(8, "little")
    return data


def identity(path):
    i = path.stat()
    return (i.st_ino, i.st_mtime_ns, i.st_ctime_ns, hashlib.sha256(path.read_bytes()).hexdigest())


def main():
    with tempfile.TemporaryDirectory(prefix="rewind-verify-fixtures-", dir="/tmp") as name:
        lab = Path(name)
        profile = lab / "do-not-touch"
        profile.mkdir()
        marker = profile / "opaque-local-item"
        marker.write_bytes(b"unchanged private fixture")
        pin = ROOT / "dist" / "rewind-lan-17"
        pin_sha = hashlib.sha256(pin.read_bytes()).hexdigest()
        child = {"HOME": name, "REWIND_SAVE_DIR": "", "XDG_CONFIG_HOME": str(lab / "cfg")}
        caller = {
            **child, "HOME": str(profile), "REWIND_SAVE_DIR": str(profile),
            "XDG_CONFIG_HOME": str(profile), "XDG_DATA_HOME": str(profile),
            "DISPLAY": ":32767", "WAYLAND_DISPLAY": "cannot-open-a-window",
        }

        def native(build, *args):
            return subprocess.run([ROOT / "dist" / f"rewind-lan-{build}", *args], env=child,
                                  cwd=lab, capture_output=True, timeout=20, check=True)

        def command(build, tape, *args, status=None):
            p = subprocess.run([sys.executable, "-B", ROOT / "scripts" / "rewind_replay_verify.py",
                                tape, "--build", f"rewind-lan-{build}", *args], env=caller,
                               cwd=lab, capture_output=True, timeout=45, check=False)
            if status is None:
                assert p.returncode == 0 and p.stdout.startswith(f"VERIFIED rewind-lan-{build}".encode()), p
                return digest_line(p)
            assert p.returncode == 2 and p.stderr.startswith(status.encode() + b": "), p
            assert not p.stdout and os.fsencode(name) not in p.stderr, p
            return None

        files = {}
        for build, fixture, kind in ((2, "--fixture-replay", "campaign"),
                                     (11, "--fixture-cable", "cable"),
                                     (16, "--fixture-trace", "trace")):
            tape = lab / (kind + ".rewind")
            native_digest = digest_line(native(build, fixture, tape))
            files[tape] = identity(tape)
            assert command(build, tape) == native_digest

        pack = lab / "optical.rpk"
        tape = lab / "optical.rewind"
        native(17, "--fixture-echo-links", pack)
        pack_digest = digest_line(native(17, "--fixture-echo-links-replay", tape))
        assert command(17, tape, "--pack", pack, "--expect-binary", pin_sha) == pack_digest
        files.update({pack: identity(pack), tape: identity(tape), marker: identity(marker)})
        command(17, tape, status="PACK_REQUIRED")
        command(16, tape, "--pack", pack, status="UNSUPPORTED_VERSION")
        command(11, lab / "trace.rewind", status="UNSUPPORTED_VERSION")
        wrong_pack = lab / "lien-khu.rpk"
        native(17, "--fixture-lien-khu", wrong_pack)
        files[wrong_pack] = identity(wrong_pack)
        command(17, tape, "--pack", wrong_pack, status="SCOPE_MISMATCH")
        command(17, tape, "--pack", pack, "--expect-binary", "0" * 64, status="BUILD_REFUSED")
        print("PASS #20: four exact installed build/tag replays, #21: no implicit Pack/build/profile")

        clean = (lab / "trace.rewind").read_bytes()
        wrong_stamp, wrong_word, wrong_checksum, wrong_terminal = (bytearray(clean) for _ in range(4))
        wrong_stamp[6] = 9
        wrong_word[-1] = 3
        wrong_checksum[-1] ^= 1
        wrong_terminal[24] ^= 1
        tests = (
            ("truncated", clean[:-1], "MALFORMED"),
            ("checksum", wrong_checksum, "MALFORMED"),
            ("input-word", seal(wrong_word), "MALFORMED"),
            ("abi", seal(wrong_stamp), "UNSUPPORTED_VERSION"),
            ("terminal", seal(wrong_terminal), "INVALID_PROOF"),
        )
        for label, wire, status in tests:
            invalid = lab / (label + ".rewind")
            invalid.write_bytes(wire)
            files[invalid] = identity(invalid)
            command(16, invalid, status=status)
        pack_terminal = bytearray(tape.read_bytes())
        pack_terminal[72] ^= 1
        fault = lab / "optical-terminal.rewind"
        fault.write_bytes(seal(pack_terminal))
        files[fault] = identity(fault)
        command(17, fault, "--pack", pack, status="INVALID_PROOF")
        symlink = lab / "link.rewind"
        symlink.symlink_to(tape)
        command(17, symlink, "--pack", pack, status="SOURCE_REFUSED")
        symlink_parent = lab / "linked-dir"
        symlink_parent.symlink_to(profile, target_is_directory=True)
        command(17, symlink_parent / marker.name, status="SOURCE_REFUSED")
        fifo = lab / "fifo.rewind"
        os.mkfifo(fifo)
        command(17, fifo, status="SOURCE_REFUSED")
        assert [item.name for item in profile.iterdir()] == [marker.name]
        assert files == {f: identity(f) for f in files}
        print("PASS #22: malformed/unsupported/invalid proof distinguished; #23 source bytes, inode, mtime and ctime unchanged")


if __name__ == "__main__":
    main()
