#!/usr/bin/env python3
"""Read-only Workshop capability matrix and selected Room/Pack verification."""
import argparse
import json
import os
from pathlib import Path
import re
import select
import subprocess
import tempfile
import time

from rewind_profile_fs import Refusal
from workshop_versions_format import FORMATS, Malformed, classify, read_selected

# Exact shipped Linux executables, not whatever currently bears a filename.
ARCHIVE_PINS = (
    "6224394f77d1b3d358056d13b0b0463341a498ded80dcde333fedecc16f7508d",
    "a9e50ab7d8dcade127e78c55b1f26749bd7df3d75e8f4c473bf4e956fa09f4a5",
    "57061405786dccd605b83ffee20f8ec9bacc1040d30256028a459bd2ea65abae",
    "af14338851f77dd981793752a98026106a8c9ded732af0a10c9323e273176dd9",
    "28f77fec6cd48b5828292634879d7222925b52c7b64210094b99b636ea5d9fc8",
    "6a9c0503c730561b0d21fe69c8ebc4df6eace5b550266934998bfdaace0fc760",
    "cd8e1784fb6999c90ad463fa3d58f85e24550621950d0a6029b0f32cea0f24d4",
    "1fea3e5dfc55a52fce3f67f0345226e7b45f96c122937675d604ec9ec7302613",
    "684e525d76c8a67058a018da9269cab1697237972e7de352306b63c5c01327bb",
    "5afa5e30c9474fd38a6216cdc8b765b0fd123b3a292e33914f83a090d0cb1d4b",
    "facc75c04f254a5f1db16b77a066fedc55c32cb18bd76b9030bc196770a15c40",
    "bf2e37f41c84fb317c3088096afa3b5e2e38057c92249495c890d16e51dee0cb",
    "5800afbf4848f9163dd6febb764076c4b165604934f164f4f930eed7be4e8f2d",
    "d36217dd6a2230d1bc16d521ecaba68495f7503082f71a8389b08657827500a7",
    "3a46aa9f7d871cefc66fb74dcd3849fdec183bcb1f5a553a23c03402343d4a4c",
    "415b81aba892cb2d28f6264ae5bb9ddf8513dfa5d1a73087cf32a6934666dbdf",
    "029baf6f371c4a429a58d00fb4974ddb3cb678131bf8f9bd4bdb7b3876f256fa",
)
# First archive with this documented decoder; Room verification became
# callable as a no-commit native command only in LAN6.
FIRST = {
    "ROOM_V5": 4, "ROOM_V6": 7, "ROOM_V7": 9, "ROOM_V8": 11,
    "ROOM_V9": 16, "ROOM_V8_MIX": 14, "ROOM_V9_MIX": 17,
    "RPK1": 8, "RPX1": 8, "RPK2": 17, "RPX2": 17,
}
BUILD_RE = re.compile(r"rewind-lan-([1-9][0-9]{0,3})")
SHA_RE = re.compile(r"[0-9a-f]{64}")
NATIVE_SECONDS = 20.0
NATIVE_OUTPUT_MAX = 64*1024

OK = {"AUTHENTIC_PROOF", "PLAYABLE_NO_PROOF"}


def build_number(name):
    m = BUILD_RE.fullmatch(name)
    if m is None:
        raise Refusal("Select an exact numbered build such as rewind-lan-17.")
    return int(m.group(1))


def capabilities(name, actual_sha=None):
    n = build_number(name)
    digest = ARCHIVE_PINS[n-1] if n <= len(ARCHIVE_PINS) else None
    audited = digest is not None and (actual_sha is None or actual_sha == digest)
    result = dict(build=name, binary_sha256=digest if actual_sha is None else actual_sha, formats={})
    for fmt, start in FIRST.items():
        if not audited:
            status = "UNKNOWN"
        elif n < start:
            status = "UNSUPPORTED"
        elif n < 6:
            status = "UNKNOWN"
        else:
            status = "SUPPORTED"
        result["formats"][fmt] = status
    return result


def _native(fd, root, args):
    # No profile or graphical environment leaks into the child. Only the
    # already verified, sealed executable descriptor is inherited.
    env = {"LANG": "C.UTF-8", "HOME": str(root), "XDG_DATA_HOME": str(root),
           "TMPDIR": str(root), "REWIND_SAVE_DIR": ""}
    with subprocess.Popen([f"/proc/self/fd/{fd}", *args], cwd=root, env=env,
                          stdin=subprocess.DEVNULL, stdout=subprocess.PIPE,
                          stderr=subprocess.STDOUT, pass_fds=(fd,)) as child:
        stream = child.stdout.fileno()
        result = bytearray()
        deadline = time.monotonic()+NATIVE_SECONDS
        try:
            while True:
                left = deadline-time.monotonic()
                if left <= 0 or not select.select([stream], [], [], left)[0]:
                    raise Refusal("Native verifier timed out.")
                chunk = os.read(stream, min(8192, NATIVE_OUTPUT_MAX+1-len(result)))
                if not chunk:
                    break
                result.extend(chunk)
                if len(result) > NATIVE_OUTPUT_MAX:
                    raise Refusal("Native verifier exceeded its reporting limit.")
            return child.wait(timeout=max(0.01, deadline-time.monotonic())), bytes(result)
        except BaseException:
            child.kill()
            raise


def _room_result(fd, root, data, wants_receipt):
    src, dst = root/"source", root/"destination"
    (src/"workshop-rooms").mkdir(parents=True, mode=0o700)
    dst.mkdir(mode=0o700)
    (src/"workshop-rooms"/"Selected.json").write_bytes(data)
    code, output = _native(fd, root, ["--workshop-transfer", "--from", str(src), "--to", str(dst),
                                    "--room", "Selected", "--include-replay"])
    if code != 0:
        raise Refusal("Native Room verifier failed to complete.")
    # The name is static, and the older CLI has no dedicated verify-room.
    # This strictly selected dry-run never passes --commit.
    lines = tuple(line.strip() for line in output.splitlines())
    if not any(line.startswith(b'COPY "Selected" -> ') for line in lines):
        if any(b"unsupported room schema" in line for line in lines):
            return "UNSUPPORTED", None
        if any(line.startswith(b'SKIP "Selected":') for line in lines):
            return "INVALID_LAYOUT", None
        raise Refusal("Native Room verifier did not report the selected file.")
    if any(b"freshly verified portal and authored challenge" in line for line in lines):
        return "AUTHENTIC_PROOF", "CHALLENGE"
    if any(b"freshly verified portal finish only" in line for line in lines):
        return "AUTHENTIC_PROOF", "PORTAL"
    if any(b"stale, malformed or unverified replay omitted" in line for line in lines):
        return "PLAYABLE_PROOF_FAILED", None
    if any(b"no attached replay" in line for line in lines):
        return ("PLAYABLE_PROOF_FAILED" if wants_receipt else "PLAYABLE_NO_PROOF"), None
    raise Refusal("Native Room verifier did not report a recognized proof result.")


def _pack_one(fd, root, filename, data, count):
    file = root/filename
    file.write_bytes(data)
    code, output = _native(fd, root, ["--verify-pack", str(file)])
    if code == 2:
        return False
    expected = f"PACK VERIFIED / {count} rooms / ".encode()
    if code != 0 or not any(line.startswith(expected) for line in output.splitlines()):
        raise Refusal("Native Pack verifier did not report a recognized result.")
    return True


def _pack_result(fd, root, data, parsed):
    if not _pack_one(fd, root, "board.rpk", parsed.pack_board, parsed.room_count):
        return "INVALID_LAYOUT", None
    if not parsed.has_receipt:
        return "PLAYABLE_NO_PROOF", None
    if not _pack_one(fd, root, "receipt.rpk", data, parsed.room_count):
        return "PLAYABLE_PROOF_FAILED", None
    return "AUTHENTIC_PROOF", "ALL_ATTACHED"


def inspect(path, build, expect_binary=None):
    build_number(build)
    if expect_binary is not None and not SHA_RE.fullmatch(expect_binary):
        raise Refusal("--expect-binary must be one lowercase SHA-256 digest.")
    report = {"build": build, "format": None, "status": None, "verified_receipt": None}
    try:
        data = read_selected(path)
    except (Refusal, OSError) as e:
        reason = str(e) if isinstance(e, Refusal) else "Path is missing, linked, inaccessible, or not a regular file."
        return dict(report, status="INPUT_REFUSED", reason=reason)
    try:
        parsed = classify(data)
    except Malformed as e:
        return dict(report, status="MALFORMED", reason=str(e))
    except Refusal as e:
        return dict(report, status="INPUT_REFUSED", reason=str(e))
    report.update(format=parsed.format, requirements=parsed.requires, room_count=parsed.room_count,
                  attached_receipts=parsed.receipt_count if parsed.receipt_count is not None else int(parsed.has_receipt))
    if not parsed.known:
        return dict(report, status="UNKNOWN", reason="No evidence for this file format.")
    declared = capabilities(build)
    if declared["binary_sha256"] is None:
        return dict(report, status="UNKNOWN", reason="No Workshop evidence for this exact build.")
    try:
        from rewind_versions import Catalogue, GAME_DIR
        with Catalogue(root=GAME_DIR).verified_build(build, expect_binary=expect_binary) as (fd, row):
            digest = row["binary_sha256"]
            report["binary_sha256"] = digest
            evidence = capabilities(build, digest)["formats"]
            missing = [fmt for fmt in parsed.requires if evidence[fmt] == "UNSUPPORTED"]
            unchecked = [fmt for fmt in parsed.requires if evidence[fmt] == "UNKNOWN"]
            if missing:
                return dict(report, status="UNSUPPORTED", unavailable=missing,
                            reason="The selected verified archive predates a required format.")
            if unchecked:
                return dict(report, status="UNKNOWN", unchecked=unchecked,
                            reason="No verified Workshop capability for this exact build/format pair.")
            with tempfile.TemporaryDirectory(prefix="rewind-workshop-check-", dir="/tmp") as tmp:
                root = Path(tmp)
                status, proof = (_pack_result(fd, root, data, parsed) if parsed.pack_board is not None
                                 else _room_result(fd, root, data, parsed.has_receipt))
            return dict(report, status=status, verified_receipt=proof)
    except (ImportError, Refusal, OSError, subprocess.TimeoutExpired) as e:
        reason = str(e) if isinstance(e, Refusal) else "Selected release or native verifier is not available."
        return dict(report, status="VERIFY_UNAVAILABLE", reason=reason)


def main(argv=None):
    cli = argparse.ArgumentParser(description=__doc__)
    sub = cli.add_subparsers(dest="action", required=True)
    table = sub.add_parser("table", help="show format capabilities of exact archived builds")
    table.add_argument("--build")
    table.add_argument("--json", action="store_true")
    one = sub.add_parser("inspect", help="verify one explicitly selected Room or Pack (read-only)")
    one.add_argument("--build", required=True)
    one.add_argument("--input", required=True, help="one absolute, non-linked path")
    one.add_argument("--expect-binary")
    one.add_argument("--json", action="store_true")
    opts = cli.parse_args(argv)
    try:
        if opts.action == "table":
            builds = [opts.build] if opts.build else [f"rewind-lan-{n}" for n in range(1, len(ARCHIVE_PINS)+1)]
            rows = [capabilities(build) for build in builds]
            if opts.json:
                print(json.dumps(rows, indent=2))
            else:
                print("Build".ljust(15), *(fmt.replace("ROOM_", "") for fmt in FORMATS))
                legend = {"SUPPORTED": "yes", "UNSUPPORTED": "no", "UNKNOWN": "?"}
                for row in rows:
                    print(row["build"].ljust(15), " ".join(legend[row["formats"][f]].ljust(len(f.replace("ROOM_", ""))) for f in FORMATS))
                print("yes = supported; no = unsupported; ? = not checked. Exact SHA-256: table --json.")
            return 0
        result = inspect(opts.input, opts.build, opts.expect_binary)
    except Refusal as e:
        cli.error(str(e))
    if opts.json:
        print(json.dumps(result, indent=2))
    else:
        print(result["status"], "/", result["build"], "/", result["format"] or "no recognized format")
        if result["verified_receipt"]:
            print("Verified scope:", result["verified_receipt"])
        elif result["status"].startswith("PLAYABLE_"):
            print("Playable means the layout loads; a clear is not proven.")
        if result.get("reason"):
            print(result["reason"])
    return 0 if result["status"] in OK else 2


if __name__ == "__main__":
    raise SystemExit(main())
