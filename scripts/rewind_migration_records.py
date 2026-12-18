"""Opt-in Campaign PB reconstruction. Never opens source paths or writes files."""
import os
from pathlib import Path
import re
import struct
import subprocess
from time import monotonic

MODES = ("standard", "assist", "hard")
ROOMS = 5
_PACKET = 40 + 144_000
_MAX_ENTRIES = 4096
_MAX_CANDIDATES = 32
_MAX_BYTES = 4 * 1024 * 1024
_MAX_SECONDS = 12
_EXPORT = re.compile(r"room-([1-5])-([0-2])-([0-9a-f]{16})-(0[1-9]|[1-9][0-9])\.rewind")
_LANE = re.compile(r"r4-m([0-2])-([0-9a-f]{16})-lane([01])\.rewind")
_NATIVE_ERRORS = {
    b"MALFORMED", b"UNSUPPORTED_VERSION", b"HASH_OR_LAYOUT_MISMATCH", b"UNAVAILABLE",
}
_TRACK_SIZE = 16 + 4096 * 4 + 4


def _row(mode, action, reason, room=None, **details):
    assert action in ("copy", "skip")
    row = {"family": "campaign-best", "mode": mode, "action": action, "reason": reason}
    if room is not None:
        row["room"] = room
    return row | details


def _candidates(mode, stop, list_dir):
    buckets = [[] for _ in range(stop)]
    warnings = []
    seen = 0
    for family in ("replays", "timelines"):
        try:
            for leaf in list_dir(family):
                seen += 1
                if seen > _MAX_ENTRIES:
                    return None, [_row(MODES[mode], "skip", "DIRECTORY_ENTRY_CAP")]
                if type(leaf) is not str or len(leaf) > 48 or not leaf.isascii():
                    continue
                if family == "replays":
                    m = _EXPORT.fullmatch(leaf)
                    if m and int(m[2]) == mode and int(m[1]) <= stop:
                        buckets[int(m[1]) - 1].append((f"{family}/{leaf}", m[3], None))
                elif stop >= 4:
                    m = _LANE.fullmatch(leaf)
                    if m and int(m[1]) == mode:
                        buckets[3].append((f"{family}/{leaf}", m[2], m[3]))
        except FileNotFoundError:
            pass
        except (OSError, ValueError, RuntimeError):
            warnings.append(_row(MODES[mode], "skip", "SOURCE_REPLAY_INVENTORY_UNAVAILABLE"))
    return [sorted(set(items)) for items in buckets], warnings


def _pose_track(binary, mode, room, leaf_key, route, wire, timeout):
    if not 40 < len(wire) <= _PACKET:
        return 0, b"", "MALFORMED"
    digest_at = 24 if route is None else 8
    if f"{int.from_bytes(wire[digest_at:digest_at + 8], 'little'):016x}" != leaf_key:
        return 0, b"", "FILENAME_SCOPE_MISMATCH"
    if isinstance(binary, int):
        executable, fds = f"/proc/self/fd/{binary}", (binary,)
    else:
        executable, fds = str(Path(binary).absolute()), ()
    argv = [executable, "--migrate-campaign-best", mode, str(room)]
    if route is not None:
        argv.append(route)
    try:
        p = subprocess.run(argv, input=wire, capture_output=True, pass_fds=fds,
                           env={"PATH": os.defpath, "REWIND_SAVE_DIR": ""},
                           timeout=min(3, timeout), check=False)
    except (OSError, subprocess.TimeoutExpired):
        return 0, b"", "NATIVE_VERIFIER_UNAVAILABLE"
    problem = p.stderr.strip()
    if p.returncode != 0:
        return 0, b"", problem.decode("ascii") if problem in _NATIVE_ERRORS else "NATIVE_VERIFIER_UNAVAILABLE"
    if len(p.stdout) != _TRACK_SIZE:
        return 0, b"", "NATIVE_VERIFIER_UNAVAILABLE"
    magic, ticks, _, _, _, slot = struct.unpack_from("<IIIHBB", p.stdout)
    if magic != 0x32574452 or slot != (room - 1) * 3 + MODES.index(mode) or not 0 < ticks <= 144_000:
        return 0, b"", "NATIVE_VERIFIER_UNAVAILABLE"
    return ticks, p.stdout, "VERIFIED_NATIVE_INPUT"


def best_payloads(mode, stage, enabled, binary, read, list_dir):
    """Return new native tracks and redacted plan/report rows for 0-based stage.

    read(relative_name, max_bytes) and list_dir(relative_dir) are supplied by
    the shell's descriptor-anchored source profile reader. Only same-mode
    native room outputs from the contiguous verified prefix can be staged.
    """
    if mode not in MODES or type(stage) is not int or not 0 <= stage < ROOMS:
        raise ValueError("Select a canonical Campaign difficulty and room.")
    if not enabled:
        return {}, [_row(mode, "skip", "NOT_SELECTED")]

    stop = stage + 1
    deadline = monotonic() + _MAX_SECONDS
    output = {}
    rooms, report = _candidates(MODES.index(mode), stop, list_dir)
    if rooms is None:
        return output, report

    tested = used = 0
    prefix = True
    for index, candidates in enumerate(rooms):
        room = index + 1
        if not prefix:
            report.append(_row(mode, "skip", "EARLIER_ROOM_NOT_PROVEN", room))
            continue
        if not candidates:
            report.append(_row(mode, "skip", "NO_EXACT_INPUT_REPLAY", room))
            prefix = False
            continue

        errors = {}
        best = None
        exhausted = False
        for rel, key, route in candidates:
            if tested >= _MAX_CANDIDATES or used + _PACKET > _MAX_BYTES or monotonic() >= deadline:
                report.append(_row(mode, "skip", "VERIFICATION_BUDGET", room))
                exhausted = True
                break
            tested += 1
            try:
                data = read(rel, _PACKET)
            except (OSError, ValueError, RuntimeError):
                errors["UNAVAILABLE"] = errors.get("UNAVAILABLE", 0) + 1
                continue
            if type(data) is not bytes or len(data) > _PACKET:
                errors["MALFORMED"] = errors.get("MALFORMED", 0) + 1
                continue
            used += len(data)
            remaining = deadline - monotonic()
            if remaining <= 0:
                report.append(_row(mode, "skip", "VERIFICATION_BUDGET", room))
                exhausted = True
                break
            ticks, track, status = _pose_track(binary, mode, room, key, route, data, remaining)
            if ticks:
                if best is None or ticks < best[0]:
                    best = (ticks, track)
            else:
                errors[status] = errors.get(status, 0) + 1
        for reason, count in sorted(errors.items()):
            report.append(_row(mode, "skip", reason, room, count=count))
        if best is None or exhausted:
            prefix = False
            if not exhausted:
                report.append(_row(mode, "skip", "NO_VERIFIED_FINISH", room))
            continue
        output[f"record-v3-{index * 3 + MODES.index(mode)}.bin"] = best[1]
        report.append(_row(mode, "copy", "VERIFIED_NATIVE_INPUT", room, ticks=best[0]))
    return output, report
