"""Read-only inventory and verifier for explicitly managed Rewind profile families."""
from dataclasses import dataclass
from pathlib import Path
import os
import re
import subprocess
from time import monotonic
from typing import Callable, Iterable

_HEX = r"[0-9a-f]{16}"
_RUN = re.compile(r"room-(\d{1,3})-([0-2])-(" + _HEX + r")-(0[1-9]|[1-9]\d)\.rewind")
_TRACK = re.compile(r"(record-v[23]|notes-v2)-(0|[1-9]|1[0-4])\.bin(\.bak)?")
_BOOKMARK = re.compile(r"bookmarks-v1-" + _HEX + r"\.bin")
_TIMELINE = re.compile(r"r4-m([0-2])-(" + _HEX + r")-lane([01])\.rewind")
_STATION_ARCHIVE = re.compile(r"pb-m([0-2])-(" + _HEX + r")\.rewind")
_RESULT_PROOF = re.compile(r"result-(201|202|203|299)-(" + _HEX + r")-(0[1-9]|[1-9]\d)\.rewind")
_PACK_KEY = re.compile(r"[0-9a-f]{64}")
_PACK_ROOM = re.compile(r"room-([1-7])-(" + _HEX + r")")
_PACK_ENGINE = re.compile(r"engine-(" + _HEX + r")")
_PACK_PB = re.compile(r"pb-m([0-2])\.rewind")
_PACK_SUMMARY = re.compile(r"route-(0[1-9]|[1-9]\d)\.rewind")
_STATION = re.compile(r"room-(10[1-7])")
_TIDE = re.compile(r"room-(30[1-7])")
_RHYTHM = re.compile(r"room-(40[1-7])")
_CABLE = re.compile(r"room-(50[1-7])")
_TRACE = re.compile(r"room-(60[1-7])")
_FERRY = re.compile(r"room-(80[1-4])")
_MOMENTUM = re.compile(r"room-(70[1-5])")
_CHALLENGE = re.compile(r"id-(201|202|203|299)")
_SET = re.compile(r"interface-v([1-4])\.bin")
CATEGORIES = ("archives", "replays", "settings", "stats")
FILE_MAX = 40 + 64 + 8192 + 144_000
MAX_ENTRIES = 4096
AUDIT_BYTES_MAX = 16 * 1024 * 1024
AUDIT_FILES_MAX = 512
AUDIT_SECONDS_MAX = 30
_RESULT_CODES = {
    "VERIFIED", "STRUCTURE_ONLY", "MALFORMED", "UNSUPPORTED_VERSION",
    "HASH_OR_LAYOUT_MISMATCH", "UNAVAILABLE",
}


@dataclass(frozen=True)
class Scope:
    category: str
    kind: str
    slot: str = "0"
    backup: bool = False


def _scope(rel: str) -> Scope | None:
    if not isinstance(rel, str) or not rel.isascii() or not 1 <= len(rel) <= 240:
        return None
    parts = rel.split("/")
    if any(p in ("", ".", "..") for p in parts):
        return None
    if parts[0] == "pack-runs" and len(parts) >= 4 and _PACK_KEY.fullmatch(parts[1]):
        key = parts[1]
        if len(parts) == 4 and parts[2] == "summaries" and _PACK_SUMMARY.fullmatch(parts[3]):
            return Scope("replays", "pack-replay", f"{key}:end:-:-:-:-")
        if len(parts) not in (5, 6):
            return None
        room, engine = _PACK_ROOM.fullmatch(parts[2]), _PACK_ENGINE.fullmatch(parts[3])
        if not room or not engine:
            return None
        if len(parts) == 5 and (pb := _PACK_PB.fullmatch(parts[4])):
            return Scope("archives", "pack-replay", f"{key}:{room[1]}:{room[2]}:{engine[1]}:{pb[1]}:-")
        if len(parts) == 6 and parts[4] == "replays" and (match := _RUN.fullmatch(parts[5])):
            if room[1] == match[1]:
                return Scope("replays", "pack-replay",
                             f"{key}:{room[1]}:{room[2]}:{engine[1]}:{match[2]}:{match[3]}")
        return None
    if parts[0] in ("xuong-quan-tinh", "ga-doi-ben"):
        if len(parts) != 5 or parts[3] != "replays":
            return None
        family, pattern = ("f", _FERRY) if parts[0] == "ga-doi-ben" else ("m", _MOMENTUM)
        room = pattern.fullmatch(parts[1])
        engine = re.fullmatch(r"layout-(" + _HEX + r")", parts[2])
        tape = _RUN.fullmatch(parts[4])
        if not room or not engine or not tape or room[1] != tape[1] or tape[2] not in ("0", "1") or (family == "m" and tape[2] != "0"):
            return None
        return Scope("replays", "replay", f"{family}:{room[1]}:{tape[2]}:{tape[3]}:{engine[1]}:-")
    station = ""
    layout_version = ""
    station_scope = "s"
    practice = parts[0] == "practice"
    if practice:
        parts = parts[1:]
    elif parts[0] == "ga-gio" and len(parts) >= 3 and (room := _STATION.fullmatch(parts[1])):
        station = room[1]
        parts = parts[2:]
    elif parts[0] in ("tram-thuy-trieu", "dai-nhip", "ga-cap", "dau-vong") and len(parts) >= 4:
        station_scope, allowed = {"tram-thuy-trieu": ("t", _TIDE),
                                  "dai-nhip": ("r", _RHYTHM),
                                  "ga-cap": ("l", _CABLE),
                                  "dau-vong": ("d", _TRACE)}[parts[0]]
        room = allowed.fullmatch(parts[1])
        layout = re.fullmatch(r"layout-(" + _HEX + r")", parts[2])
        if not room or not layout:
            return None
        station, layout_version = room[1], layout[1]
        parts = parts[3:]
    elif parts[0] == "challenges" and len(parts) >= 4:
        cid = _CHALLENGE.fullmatch(parts[1])
        key = parts[2]
        if not cid or not re.fullmatch(_HEX, key):
            return None
        rest = parts[3:]
        if rest == ["attempts-v1.bin"]:
            return Scope("stats", "challenge", key)
        if len(rest) == 1 and _BOOKMARK.fullmatch(rest[0]):
            return Scope("stats", "bookmark", rest[0][13:-4])
        if len(rest) == 2 and rest[0] == "exports" and (match := _RESULT_PROOF.fullmatch(rest[1])):
            if match[1] == cid[1]:
                return Scope("replays", "replay", f"h:{cid[1]}:-:{match[2]}:-:-")
        return None
    if len(parts) == 1:
        name = parts[0]
        if rel == name:
            if settings := _SET.fullmatch(name):
                return Scope("settings", "settings", settings[1])
            if name == "journey-index-v1.bin":
                return Scope("stats", "journey")
        if track := _TRACK.fullmatch(name):
            prefix, slot, sidecar = track.groups()
            if station and (int(slot) > 2 or prefix == "record-v2"):
                return None
            if sidecar and prefix == "record-v2":
                return None
            return Scope("stats", "notes" if prefix == "notes-v2" else "track", slot, bool(sidecar))
        if _BOOKMARK.fullmatch(name):
            return Scope("stats", "bookmark", name[13:-4])
    if len(parts) == 2:
        family, name = parts
        scope = station_scope if station else "p" if practice else "c"
        if family == "timelines" and not station and (match := _TIMELINE.fullmatch(name)):
            return Scope("archives", "replay", f"{scope}:4:{match[1]}:-:{match[2]}:{match[3]}")
        if family == "archive" and station and (match := _STATION_ARCHIVE.fullmatch(name)):
            if layout_version and layout_version != match[2]:
                return None
            return Scope("archives", "replay", f"{scope}:{station}:{match[1]}:-:{match[2]}:-")
        if family == "replays" and (match := _RUN.fullmatch(name)):
            if match[1] == station or not station and match[1] in ("1", "2", "3", "4", "5"):
                return Scope("replays", "replay", f"{scope}:{match[1]}:{match[2]}:{match[3]}:{layout_version or '-'}:-")
    return None


def classify_path(rel: str) -> str | None:
    scope = _scope(rel)
    return scope.category if scope else None


def is_backup_sidecar(rel: str) -> bool:
    scope = _scope(rel)
    return bool(scope and scope.backup)


def _native(binary: Path | int, scope: Scope, data: bytes, seconds: float) -> str:
    if isinstance(binary, int):
        executable, inherited = f"/proc/self/fd/{binary}", (binary,)
    else:
        executable, inherited = str(binary.absolute()), ()
    try:
        answer = subprocess.run(
            (executable, "--audit-profile-item", scope.kind, scope.slot),
            input=data, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL,
            check=False, timeout=seconds, pass_fds=inherited,
            env={"PATH": os.defpath, "REWIND_SAVE_DIR": ""},
        )
    except (OSError, subprocess.TimeoutExpired):
        return "UNAVAILABLE"
    code = answer.stdout.strip().decode("ascii", errors="replace")
    return code if answer.returncode == 0 and code in _RESULT_CODES else "UNAVAILABLE"


def inventory_command(
    vault: Path, name: str, verify: bool, entries: Iterable[tuple[str, int]],
    reader: Callable[[str, int], bytes], binary: Path | int | None = None,
) -> int:
    # Name/profile and lock are resolved by the shared caller. Reading is limited
    # to files with an exact app-emitted name, never arbitrary path suffixes.
    if binary is None:
        binary = Path(__file__).resolve().parent.parent / "ghost_ledger"
    print(f"{'AUDIT' if verify else 'INVENTORY'} {name} / READ ONLY")
    print("Only Rewind replay/archive/stats/settings names and known backup sidecars are in scope.")
    print("Unrelated files, Workshop documents, exports other than replay proofs, and links are excluded.")
    rows = []
    excluded = 0
    for index, (rel, size) in enumerate(entries):
        if index >= MAX_ENTRIES:
            print("Inventory exceeded the entry cap; no payloads read.")
            return 2
        scope = _scope(rel)
        if scope is None:
            excluded += 1
        else:
            rows.append((rel, size, scope))
    used = count = bad = 0
    deadline = monotonic() + AUDIT_SECONDS_MAX
    for rel, size, scope in sorted(rows, key=lambda row: row[0]):
        status = "PRESENT"
        if not 0 < size <= FILE_MAX:
            status = "MALFORMED" if size == 0 else "OUTSIDE_SIZE_CAP"
        elif verify:
            if count >= AUDIT_FILES_MAX or used + size > AUDIT_BYTES_MAX or monotonic() >= deadline:
                status = "NOT_CHECKED_BUDGET"
            else:
                used += size
                count += 1
                try:
                    data = reader(rel, size)
                    left = deadline - monotonic()
                    status = _native(binary, scope, data, min(left, 10)) if len(data) == size and left > 0 else "UNAVAILABLE"
                except (OSError, ValueError, RuntimeError):
                    status = "UNAVAILABLE"
        sidecar = " BACKUP" if scope.backup else ""
        print(f"{scope.category}{sidecar}\t{status}\t{size}\t{rel}")
        bad += int(status not in ("PRESENT", "VERIFIED", "STRUCTURE_ONLY"))
    print(f"Known: {len(rows)}; unrelated/excluded entries: {excluded}; review needed: {bad}.")
    if verify:
        print("No files written, quarantined, or restored. STRUCTURE_ONLY means the matching board/rules or manifest was not supplied.")
    return 2 if verify and bad else 0
