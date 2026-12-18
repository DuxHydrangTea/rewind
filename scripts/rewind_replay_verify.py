#!/usr/bin/env python3
"""Verify one explicitly selected replay through one verified numbered build (Linux)."""
import argparse
import hashlib
import os
from pathlib import Path
import re
import struct
import subprocess
import sys
import tempfile
from dataclasses import dataclass

sys.dont_write_bytecode = True

from rewind_profile_fs import Refusal, absolute, absolute_dir, regular

MAX_WORDS = 144_000
MAX_BOARD = 8_192
MAX_REPLAY = 40 + 64 + MAX_BOARD + MAX_WORDS
MAX_PACK = 192 * 1024
FAMILIES = {
    b"RWP1": ("CAMPAIGN", 1, 0),
    b"RWS1": ("WIND", 3, 0),
    b"RWT1": ("TIDE", 7, 0),
    b"RWR1": ("RHYTHM", 9, 64),
    b"RWL1": ("CABLE", 11, 64),
    b"RWD1": ("AFTERIMAGE", 16, 64),
    b"RWF1": ("FERRY", 21, 64),
    b"RWM1": ("MOMENTUM", 20, 64),
    b"RWC1": ("CHALLENGE", 4, 64),
    b"RPR1": ("PACK", 8, 0),
}
BUILD = re.compile(r"rewind-lan-([1-9][0-9]{0,3})", re.ASCII)
DIGEST_LINE = re.compile(rb"REPLAY_DIGEST ([0-9a-f]{16})")


class ReplayRefusal(Refusal):
    def __init__(self, status, message):
        super().__init__(message)
        self.status = status


@dataclass(frozen=True)
class ReplayHeader:
    kind: str
    earliest: int
    terminal: int
    room: int = 0
    mode: int = 0
    frames: int = 0


def selected_file(path, limit):
    """Read one bounded descriptor without opening any sibling or followable link."""
    try:
        # Path normalizes dot, but retains dot-dot for absolute() to reject.
        given = Path(path)
        source = absolute(str(given if given.is_absolute() else Path.cwd() / given))
        with absolute_dir(source.parent) as parent, regular(parent, source.name, limit) as (fd, info):
            with os.fdopen(os.dup(fd), "rb") as file:
                data = file.read(limit + 1)
            if len(data) != info.st_size:
                raise Refusal("File size changed during read.")
        return data
    except (OSError, ValueError, Refusal):
        raise ReplayRefusal("SOURCE_REFUSED", "Select one unchanged regular file without links and within the size limit.") from None


def malformed():
    raise ReplayRefusal("MALFORMED", "Invalid replay envelope, checksum, or input words.")


def u32(data, at):
    return struct.unpack_from("<I", data, at)[0]


def u64(data, at):
    return struct.unpack_from("<Q", data, at)[0]


def fnv64(*segments):
    state = 0xCBF29CE484222325
    for segment in segments:
        for octet in segment:
            state = ((state ^ octet) * 0x100000001B3) & 0xFFFFFFFFFFFFFFFF
    return state


def replay_header(data):
    """Check wire integrity first. The selected native engine still must finish it."""
    magic = bytes(data[:4])
    if magic not in FAMILIES or not 40 < len(data) <= MAX_REPLAY:
        malformed()
    kind, earliest, meta = FAMILIES[magic]
    dock_limit = 0
    if kind == "PACK":
        if len(data) <= 112:
            malformed()
        abi, index, count, mode = data[4:8]
        n = u32(data, 64)
        terminal = u64(data, 72)
        if not 0 <= index < count <= 7 or mode >= 3 or u32(data, 68) != 0 or not 1 <= n <= MAX_WORDS:
            malformed()
        start = 112
        if len(data) != start + n:
            malformed()
        hash_check = hashlib.sha256(data[:80])
        hash_check.update(memoryview(data)[start:])
        if hash_check.digest() != data[80:start]:
            malformed()
        allow_reset = False
    else:
        room, mode, abi, practice = data[4:8]
        n, terminal = u32(data, 20), u64(data, 24)
        time = struct.unpack_from("<f", data, 16)[0]
        if mode >= 3 or practice not in (0, 1) or not 1 <= n <= MAX_WORDS or not 0 <= time <= 604_800:
            malformed()
        if kind == "CAMPAIGN":
            if room >= 5:
                malformed()
        elif kind == "FERRY":
            if not 1 <= room <= 4 or practice != 0 or mode not in (0, 1) or u32(data, 16) != 0:
                malformed()
        elif kind == "MOMENTUM":
            if not 1 <= room <= 5 or practice != 0 or mode != 0 or time != 0:
                malformed()
        elif practice != 1 or time != 0 or (kind == "CHALLENGE" and room not in (1, 2, 3, 99)) or (
            kind != "CHALLENGE" and not 1 <= room <= 7
        ):
            malformed()
        start = 40 + meta
        if len(data) < start:
            malformed()
        if kind == "FERRY":
            count = data[76]
            if (not 2 <= count <= 3 or u32(data, 72) != 120 or any(data[77:104])
                    or any(u64(data, at) == 0 for at in (40, 48, 56, 64))):
                malformed()
            dock_limit = count if mode == 1 else 0
        if kind == "CHALLENGE":
            board = u32(data, 56)
            if board > MAX_BOARD or (board == 0) != (room != 99):
                malformed()
            start += board
        if len(data) != start + n or fnv64(memoryview(data)[:32], memoryview(data)[40:]) != u64(data, 32):
            malformed()
        allow_reset = practice == 1 and kind in ("CAMPAIGN", "WIND")
    active = False
    for word in memoryview(data)[start:]:
        if allow_reset and word == 0x40:
            continue
        if word >> 6 > dock_limit or word & 3 == 3:
            malformed()
        active = True
    if not active:
        malformed()
    if abi != 1:
        raise ReplayRefusal("UNSUPPORTED_VERSION", "This replay declares a different wire version.")
    if kind == "FERRY":
        return ReplayHeader(kind, earliest, terminal, 800 + room, mode, n)
    return ReplayHeader(kind, earliest, terminal)


def private_input(directory, leaf, data):
    with (directory / leaf).open("xb") as file:
        os.fchmod(file.fileno(), 0o400)
        file.write(data)
    return leaf


def run_readonly(executable, tape, pack=None):
    """Only the sealed executable descriptor is inherited; inputs are private copies."""
    with tempfile.TemporaryDirectory(prefix="rewind-verify-", dir="/tmp") as name:
        root = Path(name)
        paths = ("home", "config", "data", "cache", "state", "run", "tmp", "work")
        for child in paths:
            (root / child).mkdir(mode=0o700)
        work = root / "work"
        env = {
            "HOME": str(root / "home"),
            "XDG_CONFIG_HOME": str(root / "config"),
            "XDG_DATA_HOME": str(root / "data"),
            "XDG_CACHE_HOME": str(root / "cache"),
            "XDG_STATE_HOME": str(root / "state"),
            "XDG_RUNTIME_DIR": str(root / "run"),
            "TMPDIR": str(root / "tmp"),
            "LANG": "C.UTF-8",
            "REWIND_SAVE_DIR": "",
        }
        args = [f"/proc/self/fd/{executable}"]
        tape_name = private_input(work, "selected.rewind", tape)
        if pack is None:
            args += ["--verify-replay", tape_name]
        else:
            args += ["--verify-pack-replay", tape_name, private_input(work, "exact-pack.rpk", pack)]
        try:
            return subprocess.run(args, pass_fds=(executable,), cwd=work, env=env,
                                  stdin=subprocess.DEVNULL, capture_output=True, check=False, timeout=30)
        except (OSError, subprocess.TimeoutExpired):
            raise ReplayRefusal("VERIFIER_UNAVAILABLE", "The selected build could not finish verification.") from None


def verified_terminal(result, expected):
    if result.returncode == 0:
        declared = [m[1] for line in result.stdout.splitlines() if (m := DIGEST_LINE.fullmatch(line))]
        if declared == [f"{expected:016x}".encode("ascii")]:
            return expected
    if result.returncode == 2:
        # Only the installed verifier's fixed diagnostics are interpreted.
        # Never forward process output, external filenames or wire contents.
        msg = result.stderr.strip()
        detail = msg.partition(b" rejected: ")[2].strip()
        if detail in (b"simulation does not reach its stated finish", b"exact room result does not reconstruct"):
            raise ReplayRefusal("INVALID_PROOF", "Input replay did not reconstruct the claimed finish.")
        if (detail == b"unknown replay format" or b"simulation version" in detail
                or detail == b"invalid or unsupported pack replay header"):
            raise ReplayRefusal("UNSUPPORTED_VERSION", "The selected build does not support this replay version.")
        if any(phrase in detail for phrase in (b"does not match", b"do not match", b"room or geometry", b"different momentum materials or room geometry")):
            raise ReplayRefusal("SCOPE_MISMATCH", "The replay does not match the selected room, rules, or supplied Pack.")
        if detail.startswith((b"invalid ", b"unknown scope", b"claimed challenge")):
            malformed()
    raise ReplayRefusal("VERIFIER_UNAVAILABLE", "The selected verifier did not return a recognized result.")


def verify_selected(tape_path, build, pack_path=None, expect_binary=None, *, include_details=False):
    selected = BUILD.fullmatch(build)
    if not selected:
        raise ReplayRefusal("BUILD_REFUSED", "Select a numbered build such as rewind-lan-16.")
    edition = int(selected[1])
    tape = selected_file(tape_path, MAX_REPLAY)
    header = replay_header(tape)
    if edition < header.earliest:
        raise ReplayRefusal("UNSUPPORTED_VERSION", "This replay family was not available in the selected build.")
    pack = None
    if header.kind == "PACK":
        if pack_path is None:
            raise ReplayRefusal("PACK_REQUIRED", "Select the exact Pack explicitly with --pack.")
        pack = selected_file(pack_path, MAX_PACK)
        if pack[:4] not in (b"RPK1", b"RPK2", b"RPX1", b"RPX2"):
            raise ReplayRefusal("MALFORMED", "Not a recognized Pack file.")
        if edition < 17 and pack[:4] in (b"RPK2", b"RPX2"):
            raise ReplayRefusal("UNSUPPORTED_VERSION", "Optical Packs first shipped in rewind-lan-17.")
    elif pack_path is not None:
        raise ReplayRefusal("SCOPE_MISMATCH", "Only a Pack replay takes a separate Pack file.")

    from rewind_versions import Catalogue, GAME_DIR
    try:
        with Catalogue(root=GAME_DIR).verified_build(build, expect_binary=expect_binary) as (fd, _row):
            result = run_readonly(fd, tape, pack)
            terminal = verified_terminal(result, header.terminal)
            if header.kind == "FERRY":
                declared = [line for line in result.stdout.splitlines() if line.startswith(b"REPLAY_FERRY ")]
                if declared != [f"REPLAY_FERRY {header.room} {header.mode} {header.frames}".encode("ascii")]:
                    raise ReplayRefusal("VERIFIER_UNAVAILABLE", "The selected verifier did not confirm the Ferry scope.")
    except ReplayRefusal:
        raise
    except (OSError, Refusal, ValueError):
        raise ReplayRefusal("BUILD_REFUSED", "The selected installed build could not be verified.") from None
    return (header, terminal) if include_details else (header.kind, terminal)


def main(argv=None):
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("tape")
    cli.add_argument("--build", required=True, metavar="BUILD")
    cli.add_argument("--pack", metavar="PACK")
    cli.add_argument("--expect-binary", metavar="SHA256")
    args = cli.parse_args(argv)
    try:
        header, digest = verify_selected(args.tape, args.build, args.pack, args.expect_binary, include_details=True)
    except ReplayRefusal as e:
        print(f"{e.status}: {e}", file=sys.stderr)
        return 2
    print(f"VERIFIED {args.build} / {header.kind} / read-only local replay")
    if header.kind == "FERRY":
        print(f"ROOM {header.room} / {'DUO' if header.mode else 'SOLO'} / {header.frames} active ticks")
    print(f"REPLAY_DIGEST {digest:016x}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
