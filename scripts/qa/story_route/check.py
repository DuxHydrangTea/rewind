#!/usr/bin/env python3
"""LAN19 real-control story verification on disposable source and binaries."""
import argparse
from collections.abc import Iterable
import hashlib
import os
from pathlib import Path
import re
import shutil
import subprocess
import tempfile


HERE = Path(__file__).resolve().parent
TAG = re.compile(rb"\s*Rewind\s+(rewind-lan-[1-9][0-9]*)\s*")
DIGEST = re.compile(rb"(?m)^REPLAY_DIGEST ([0-9a-f]{16})$")


def run(args: Iterable, root: Path, env: dict, timeout=45) -> bytes:
    result = subprocess.run(list(args), cwd=root, env=env, stdout=subprocess.PIPE,
                            stderr=subprocess.STDOUT, timeout=timeout, check=False)
    if result.returncode:
        raise AssertionError(result.stdout.decode(errors="replace"))
    return result.stdout


def brand(executable: Path, cwd: Path, env: dict) -> str:
    result = run([executable, "--version"], cwd, env)
    match = TAG.fullmatch(result)
    assert match is not None, result
    return match[1].decode()


def fixture(exe, cwd, env):
    generated = {}
    prefix = "" if not cwd.name else cwd.name + ": "
    for command, name, suffix in (
        ("--fixture-replay", "campaign.rewind", []),
        ("--fixture-trace", "afterimage.rewind", ["4"]),
        ("--fixture-lien-khu", "district.rpk", []),
        ("--fixture-lien-khu-replay", "district.rewind", ["4"]),
        ("--fixture-echo-links", "optical.rpk", []),
        ("--fixture-echo-links-replay", "optical.rewind", ["1"]),
    ):
        file = cwd / name
        text = run([exe, command, file, *suffix], cwd, env)
        digest = DIGEST.search(text)
        if name.endswith(".rewind"):
            assert digest, (prefix, name, text)
        generated[name] = (file, digest[1] if digest else None)
    return generated


def hash_file(path: Path) -> str:
    return hashlib.sha256(path.read_bytes()).hexdigest()


def tree_bytes(root: Path) -> dict:
    return {str(f.relative_to(root)): (hash_file(f), f.stat().st_mtime_ns)
            for f in root.rglob("*") if f.is_file()}


def parity(exe, previous, root, env):
    old_dir, new_dir = root / "authentic-old", root / "current-new"
    old_dir.mkdir()
    new_dir.mkdir()
    old, new = fixture(previous, old_dir, env), fixture(exe, new_dir, env)
    frozen = tree_bytes(old_dir)
    for name in old:
        old_file, terminal = old[name]
        new_file, reproduced = new[name]
        assert terminal == reproduced and hash_file(old_file) == hash_file(new_file), name
        if terminal is None:
            continue
        args = ["--verify-replay", old_file]
        if name in ("district.rewind", "optical.rewind"):
            pack, _ = old[name.replace(".rewind", ".rpk")]
            args = ["--verify-pack-replay", old_file, pack]
        result = run([exe, *args], root, env)
        digest = DIGEST.search(result)
        assert digest and digest[1] == terminal, result
        print(f"PASS legacy {name}: exact previous and reproduced bytes, native terminal {terminal.decode()}")
    assert frozen == tree_bytes(old_dir)


def headless_story(source, odin, root, env):
    directory = root / "private-source"
    directory.mkdir()
    shutil.copytree(source / "src", directory / "src")
    shutil.copyfile(source / "VERSION", directory / "VERSION")
    shutil.copyfile(HERE / "main.odin", directory / "main.odin")
    target = directory / "story-qa"
    run([odin, "check", ".", "-vet", "-warnings-as-errors"], directory, env)
    run([odin, "build", ".", "-o:none", "-thread-count:1", f"-out:{target}"], directory, env, 75)
    print(run([target], directory, env, timeout=25).decode().strip())


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--game", type=Path, required=True, help="target native executable")
    parser.add_argument("--baseline", type=Path, required=True, help="verified LAN18 native executable")
    parser.add_argument("--source", type=Path, required=True, help="matching source root, e.g. extracted LAN19 package")
    parser.add_argument("--odin", default="odin")
    args = parser.parse_args()
    game, old, source = (p.resolve(strict=True) for p in (args.game, args.baseline, args.source))
    odin = shutil.which(args.odin)
    assert odin is not None, "Odin compiler not found."
    with tempfile.TemporaryDirectory(prefix="rewind-story-actual-", dir="/tmp") as name:
        root = Path(name)
        for child in ("save", "home", "config", "data", "cache", "state", "tmp"):
            (root / child).mkdir(mode=0o700)
        env = {"LANG": "C.UTF-8", "HOME": str(root / "home"), "PATH": "/usr/bin:/bin",
               "REWIND_SAVE_DIR": str(root / "save"), "TMPDIR": str(root / "tmp"),
               **{f"XDG_{key.upper()}_HOME": str(root / key) for key in ("config", "data", "cache", "state")}}
        opaque = root / "save" / "unrelated-private-file"
        opaque.write_bytes(b"unchanged")
        prior = tree_bytes(root / "save")
        assert brand(old, root, env) == "rewind-lan-18"
        target = (source / "VERSION").read_text().strip()
        assert brand(game, root, env) == target and int(target.rsplit("-", 1)[1]) >= 19
        headless_story(source, odin, root, env)
        parity(game, old, root, env)
        assert tree_bytes(root / "save") == prior, "A story run or verification changed the private old-save fixture."
        print("PASS no normal save writes; no renderer in deterministic oracle")


if __name__ == "__main__":
    main()
