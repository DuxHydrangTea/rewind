"""Bounded, passive Workshop framing; only the chosen game verifies playability."""
from dataclasses import dataclass
import hashlib
import hmac

from rewind_profile_fs import Refusal, absolute, absolute_dir, bounded_json, read_small

ROOM_CAP = 65536
PACK_CAP = 192*1024
WORDS_CAP = 10800
PACK_HEADER = 72
ROOM_CELL_COUNT = 220
ROOM_KEYS = frozenset("""
version cells devices spawn exit checkpoint switch_cell gate_cell
proof_version checksum_high checksum_low inputs author_notes goal_echoes
goal_jumps goal_ticks goal_checksum_high goal_checksum_low water_basins water_valves
rhythm_groups rhythm_parts cable_rails cable_links mix trace_channels
""".split())
ROOM_TYPES = tuple(f"ROOM_V{n}" for n in range(5, 10)) + ("ROOM_V8_MIX", "ROOM_V9_MIX")
PACK_TYPES = ("RPK1", "RPX1", "RPK2", "RPX2")
FORMATS = ROOM_TYPES + PACK_TYPES


class Malformed(Refusal):
    """A format's locally understood framing is invalid."""


@dataclass(frozen=True)
class Payload:
    format: str
    requires: tuple[str, ...]
    has_receipt: bool = False
    # A Pack with a receipt envelope also has an independently checkable board.
    pack_board: bytes | None = None
    room_count: int | None = None
    receipt_count: int | None = None

    @property
    def known(self):
        return all(item in FORMATS for item in self.requires)


def read_selected(path: str) -> bytes:
    """Open one explicit file without following parent/file links or scanning."""
    selected = absolute(path)
    with absolute_dir(selected.parent) as fd:
        return read_small(fd, selected.name, PACK_CAP)


def number(v, low, high):
    return type(v) is int and low <= v <= high


def room(data):
    if not data or len(data) > ROOM_CAP:
        raise Malformed("Room JSON exceeds 64 KiB or is empty.")
    depth, quoted, escaped = 0, False, False
    for b in data:
        if quoted:
            if escaped:
                escaped = False
            elif b == 92:
                escaped = True
            elif b == 34:
                quoted = False
        elif b == 34:
            quoted = True
        elif b in (91, 123):
            depth += 1
            if depth > 4:
                raise Malformed("Room JSON nesting exceeds four levels.")
        elif b in (93, 125):
            depth -= 1
            if depth < 0:
                raise Malformed("Room JSON delimiters do not match.")
    if quoted or depth:
        raise Malformed("Room JSON is incomplete.")
    try:
        raw = bounded_json(data)
    except Refusal as err:
        raise Malformed(str(err)) from None
    if not isinstance(raw, dict) or not number(raw.get("version"), 1, 9999):
        raise Malformed("A Room must have an integer version.")
    ver = raw["version"]
    if raw.get("scope") == "rewind-workshop-local-draft":
        raise Refusal("Select a published Room JSON or Pack, not a local draft.")
    # Preserve an honest unknown result for a future version, not a guessed
    # invalid result based on the current version's key set.
    if ver < 5 or ver > 9:
        kind = f"ROOM_V{ver}"
        return Payload(kind, (kind,))
    if not {"version", "cells", "devices", "spawn", "exit", "checkpoint", "switch_cell", "gate_cell"} <= raw.keys() or raw.keys()-ROOM_KEYS:
        raise Malformed("Missing or unrecognized Room JSON fields.")
    for key in ("cells", "devices"):
        value = raw[key]
        if not isinstance(value, list) or len(value) != ROOM_CELL_COUNT or any(not number(x, 0, 7) for x in value):
            raise Malformed("Invalid Room grid or tuning array.")
    for key in ("spawn", "exit", "checkpoint", "switch_cell", "gate_cell"):
        if not number(raw[key], -1, ROOM_CELL_COUNT-1):
            raise Malformed("Room marker falls outside the grid.")
    if "mix" in raw and (raw["mix"] is not True or ver < 8):
        raise Malformed("Only V8/V9 support explicit mix:true.")
    if ("trace_channels" in raw) != (ver == 9):
        raise Malformed("The V9 trace field must match the Room version.")
    for first, second, earliest, sizes, maximum in (
            ("water_basins", "water_valves", 6, (24, 16), 255),
            ("rhythm_groups", "rhythm_parts", 7, (8, 48), 1200),
            ("cable_rails", "cable_links", 8, (30, 8), 480),
            ("trace_channels", "trace_channels", 9, (28, 28), 480)):
        if (first in raw) != (second in raw):
            raise Malformed("A linked device section is incomplete.")
        if first in raw:
            for key, size in zip((first, second), sizes):
                value = raw[key]
                if (ver < earliest or not isinstance(value, list) or len(value) != size
                        or any(not number(item, 0, maximum) for item in value)):
                    raise Malformed("A device section has the wrong version, size, or field type.")
    inputs = raw.get("inputs")
    if inputs is not None and (not isinstance(inputs, list) or len(inputs) > WORDS_CAP
                               or any(type(word) is not int for word in inputs)):
        raise Malformed("Replay input list is malformed or exceeds 10,800 inputs.")
    claims = any(raw.get(key, 0) != 0 for key in ("goal_checksum_high", "goal_checksum_low"))
    kind = f"ROOM_V{ver}" + ("_MIX" if raw.get("mix") else "")
    return Payload(kind, (kind,), bool(inputs) or claims)


def _int(data, a, width):
    return int.from_bytes(data[a:a+width], "little")


def _sha(data):
    return hashlib.sha256(data).digest()


def _label(raw):
    try:
        name = raw.decode("utf-8", errors="strict")
    except UnicodeError:
        return False
    return bool(name and not (name.startswith(" ") or name.endswith(" "))
                and not any(ord(c) < 32 or 127 <= ord(c) <= 159
                or 0x200b <= ord(c) <= 0x200f or 0x2028 <= ord(c) <= 0x202e
                or 0x2060 <= ord(c) <= 0x206f for c in name))


def _pack_base(data, magic):
    if not PACK_HEADER < len(data) <= PACK_CAP or not 1 <= data[5] <= 7 or not 1 <= data[6] <= 64 or data[7]:
        raise Malformed("Pack header, flags, or room count is invalid.")
    optical = magic == "RPK2"
    if data[4] != (2 if optical else 1):
        raise Malformed("Pack magic and version disagree.")
    domain = b"Rewind Pack Envelope / v2 optical" if optical else b"Rewind Pack Envelope / v1"
    expected = _sha(len(domain).to_bytes(4, "little")+domain+data[:40]+data[PACK_HEADER:])
    if not hmac.compare_digest(expected, data[40:PACK_HEADER]):
        raise Malformed("Pack transport digest failed.")
    i = PACK_HEADER+data[6]
    if i > len(data) or not _label(data[PACK_HEADER:i]):
        raise Malformed("Pack title is invalid.")
    requirements = [magic]
    seen = set()
    for _ in range(data[5]):
        if len(data)-i < 5:
            raise Malformed("Truncated Pack room header.")
        n, m = data[i], _int(data, i+1, 4)
        i += 5
        if not (1 <= n <= 64 and 1 <= m <= ROOM_CAP and n+m <= len(data)-i):
            raise Malformed("Pack room block is improperly bounded.")
        label = data[i:i+n]
        if label in seen or not _label(label):
            raise Malformed("Pack room label is invalid or repeated.")
        seen.add(label)
        item = room(data[i+n:i+n+m])
        if item.has_receipt:
            raise Malformed("Base Pack rooms cannot embed proof claims.")
        requirements.extend(item.requires)
        i += n+m
    if i != len(data):
        raise Malformed("Pack has extra or missing room data.")
    if "ROOM_V9" in requirements or ("ROOM_V9_MIX" in requirements) != optical:
        raise Malformed("Pack format does not match the explicit optical Room options.")
    return Payload(magic, tuple(dict.fromkeys(requirements)), False, data, data[5], 0)


def classify(data):
    if not data or len(data) > PACK_CAP:
        raise Malformed("Input is empty or exceeds 192 KiB.")
    if not data.startswith((b"RPK", b"RPX")):
        return room(data)
    try:
        magic = data[:4].decode("ascii")
    except UnicodeError:
        raise Malformed("Workshop Pack magic is invalid.") from None
    if len(magic) != 4 or not magic[3].isdigit():
        raise Malformed("Workshop Pack version is missing.")
    if magic not in PACK_TYPES:
        return Payload(magic, (magic,))
    if magic.startswith("RPK"):
        return _pack_base(data, magic)
    if len(data) < 41:
        raise Malformed("Truncated Pack receipt envelope.")
    body = data[:-32]
    if not hmac.compare_digest(data[-32:], _sha(body)):
        raise Malformed("Pack receipt transport digest failed.")
    size = _int(body, 4, 4)
    if not PACK_HEADER < size < len(body)-8:
        raise Malformed("Receipt envelope has an invalid board length.")
    base = body[8:8+size]
    base_magic = "RPK"+magic[-1]
    if base[:4] != base_magic.encode("ascii"):
        raise Malformed("Receipt envelope and base Pack versions disagree.")
    parsed = _pack_base(base, base_magic)
    i = 8+size
    count = body[i]
    i += 1
    if not 1 <= count <= parsed.room_count:
        raise Malformed("Pack receipt count falls outside its room count.")
    seen = set()
    for _ in range(count):
        if len(body)-i < 19:
            raise Malformed("Truncated Pack receipt slot.")
        slot, words = body[i], _int(body, i+1, 2)
        i += 19
        if not (slot < parsed.room_count and slot not in seen and 1 <= words <= WORDS_CAP and i+words <= len(body)):
            raise Malformed("Invalid, duplicate, or oversize Pack receipt slot.")
        if any(word & 3 == 3 or word & 0xc0 for word in body[i:i+words]):
            raise Malformed("Pack receipt contains an invalid input encoding.")
        seen.add(slot)
        i += words
    if i != len(body):
        raise Malformed("Pack receipt envelope has trailing data.")
    return Payload(magic, (magic,)+parsed.requires, True, base, parsed.room_count, count)
