#!/usr/bin/env python3
"""Exercise PB migration against separately generated, actual old Campaign inputs.

Run: python3 -B scripts/qa/test_rewind_migration_records.py GAME OLD10_DIR OLD11_DIR
Each input directory contains old game-generated room-1 and room-4 .rewind tapes.
No real profile directories, graphics, or network are used.
"""
import os
from pathlib import Path
import struct
import subprocess
import sys
import tempfile

sys.path.insert(0,str(Path(__file__).resolve().parents[1]))
from rewind_migration_records import best_payloads

ENV = {"PATH": os.defpath, "REWIND_SAVE_DIR": ""}


def fnv(data, seed=0xCBF29CE484222325):
    for byte in data:
        seed = ((seed ^ byte) * 0x100000001B3) & ((1 << 64) - 1)
    return seed


def rehash(wire):
    return wire[:32] + struct.pack("<Q", fnv(wire[:32] + wire[40:])) + wire[40:]


def cmd(game, room, wire, *extra, mode="standard"):
    return subprocess.run([game, "--migrate-campaign-best", mode, str(room), *extra],
                          env=ENV, input=wire, capture_output=True, timeout=5, check=False)


def main(game, old10, old11):
    room1 = [next(path.glob("room-1-0-*.rewind")).read_bytes() for path in (old10, old11)]
    low = next(old11.glob("room-4-0-*.rewind")).read_bytes()
    tracks = [cmd(game, 1, data) for data in room1]
    assert all(run.returncode == 0 for run in tracks), [p.stderr for p in tracks]
    track = tracks[0].stdout
    assert track == tracks[1].stdout and track[:4] == b"RDW2" and track[15] == 0
    ticks = struct.unpack_from("<I", track, 4)[0]
    assert ticks == struct.unpack_from("<I", room1[0], 20)[0] and ticks > 0
    audit = subprocess.run([game, "--audit-profile-item", "track", "0"], env=ENV, input=track,
                           capture_output=True, timeout=5, check=True)
    assert audit.stdout.strip() == b"VERIFIED"
    assert cmd(game, 4, low, "0").returncode == 0
    assert cmd(game, 4, low, "1").stderr.strip() == b"HASH_OR_LAYOUT_MISMATCH"
    assert cmd(game, 1, room1[0], mode="assist").returncode == 2

    actual = room1[1]
    short = actual[:-1]
    short = short[:20] + struct.pack("<I", len(short) - 40) + short[24:]
    forged = actual[:24] + (123).to_bytes(8, "little") + actual[32:]
    future = actual[:8] + (123).to_bytes(8, "little") + actual[16:]
    tests = (
        (track, b"HASH_OR_LAYOUT_MISMATCH"),   # valid stats are not a proof
        (rehash(short), b"HASH_OR_LAYOUT_MISMATCH"),
        (rehash(forged), b"HASH_OR_LAYOUT_MISMATCH"),
        (rehash(future), b"UNSUPPORTED_VERSION"),
        (rehash(actual[:40] + b"\x40" + actual[41:]), b"MALFORMED"),
        (actual[:-1], b"MALFORMED"),
        (bytes(144_041), b"MALFORMED"),
    )
    for data, reason in tests:
        got = cmd(game, 1, data)
        assert (got.returncode, got.stdout, got.stderr.strip()) == (2, b"", reason), got
    print(f"PASS #25: LAN10/LAN11 actual inputs rebuild the same {ticks}-tick PB; "
          "forged terminal, unfinished run, wrong route/mode, invalid word, and oversized input refused.")

    def name(room, no, wire):
        return f"room-{room}-0-{int.from_bytes(wire[24:32], 'little'):016x}-{no:02d}.rewind"

    with tempfile.TemporaryDirectory(prefix="rewind-record-source-") as tmp:
        source = Path(tmp)
        (source / "replays").mkdir()
        real = source / "replays" / name(1, 1, actual)
        bad = source / "replays" / name(1, 2, forged)
        gaps = source / "replays" / name(4, 1, low)
        raw = source / "record-v3-0.bin"
        opaque = source / "replays" / "PRIVATE-NICKNAME.txt"
        conflicting = source / "replays" / name(1, 3, actual).replace("room-1-0-", "room-1-1-")
        for path, data in ((real, actual), (bad, rehash(forged)), (gaps, low),
                           (raw, track), (opaque, b"PRIVATE-CONTENTS"), (conflicting, actual)):
            path.write_bytes(data)
        before = {p: (p.stat().st_mtime_ns, p.read_bytes()) for p in source.rglob("*") if p.is_file()}
        calls = []

        def listing(rel):
            calls.append(("list", rel))
            return list(p.name for p in (source / rel).iterdir())

        def read(rel, maximum):
            calls.append(("read", rel))
            assert (source / rel).stat().st_size <= maximum
            return (source / rel).read_bytes()

        out, report = best_payloads("standard", 3, False, game, read, listing)
        assert out == {} and calls == [] and report[0]["reason"] == "NOT_SELECTED"
        print("PASS #24: default neither enumerates nor reads replay/PB families, emits no PB file.")

        # Exercise the real inherited descriptor path used by a numbered install.
        fd = os.open(game, os.O_RDONLY | os.O_CLOEXEC)
        try:
            out, report = best_payloads("standard", 3, True, fd, read, listing)
        finally:
            os.close(fd)
        assert out == {"record-v3-0.bin": track}
        assert {item for tag, item in calls if tag == "read"} == {
            str(real.relative_to(source)), str(bad.relative_to(source))
        }
        assert [row["room"] for row in report if row["action"] == "copy"] == [1]
        assert any(row["reason"] == "EARLIER_ROOM_NOT_PROVEN" and row["room"] == 4 for row in report)
        assert all(path.stat().st_mtime_ns == stamp and path.read_bytes() == data
                   for path, (stamp, data) in before.items())
        print("PASS #26: later Room4 clear cannot jump across missing Room2/3 records; source and other modes untouched.")

        leaked = str(report)
        assert str(source) not in leaked and "PRIVATE" not in leaked and ".rewind" not in leaked
        assert "HASH_OR_LAYOUT_MISMATCH" in leaked and "VERIFIED_NATIVE_INPUT" in leaked
        for no in range(4, 43):
            (source / "replays" / name(1, no, actual)).write_bytes(actual)
        calls.clear()
        out, report = best_payloads("standard", 0, True, game, read, listing)
        assert not out and sum(tag == "read" for tag, _ in calls) == 32
        assert any(row["reason"] == "VERIFICATION_BUDGET" for row in report)
        print("PASS #27: local bounded decision report (32 attempts max) exposes scope/reasons, not names, paths or raw input.")


if __name__ == "__main__":
    if len(sys.argv) != 4:
        raise SystemExit(__doc__)
    main(Path(sys.argv[1]).resolve(strict=True), Path(sys.argv[2]), Path(sys.argv[3]))
