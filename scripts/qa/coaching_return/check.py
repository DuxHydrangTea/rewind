#!/usr/bin/env python3
"""Compile a detached driver; check native session transition and save isolation."""
import argparse
import hashlib
from pathlib import Path
import shutil
import subprocess
import tempfile

HERE = Path(__file__).resolve().parent


def inventory(save):
    return {p.relative_to(save): (p.stat().st_ino, p.stat().st_mtime_ns, p.stat().st_ctime_ns,
                                  hashlib.sha256(p.read_bytes()).digest())
            for p in save.rglob("*") if p.is_file()}


def run(source, odin):
    with tempfile.TemporaryDirectory(prefix="rewind-coach-return-", dir="/tmp") as dir:
        root = Path(dir)
        tmp = root / "isolated-source"
        tmp.mkdir()
        shutil.copytree(source / "src", tmp / "src")
        shutil.copyfile(source / "VERSION", tmp / "VERSION")
        shutil.copyfile(HERE / "main.odin", tmp / "main.odin")
        names = ("home", "save", "config", "data", "cache", "tmp")
        for name in names:
            (root / name).mkdir(mode=0o700)
        save = root / "save"
        env = {"HOME": str(root / "home"), "REWIND_SAVE_DIR": str(save),
               "XDG_CONFIG_HOME": str(root / "config"), "XDG_DATA_HOME": str(root / "data"),
               "XDG_CACHE_HOME": str(root / "cache"), "TMPDIR": str(root / "tmp"),
               "PATH": "/usr/bin:/bin", "LANG": "C.UTF-8"}
        (save / "opaque-local-record").write_bytes(b"Private opaque fixture. No writes.")
        before = inventory(save)
        target = tmp / "coaching-return-qa"
        result = subprocess.run([odin, "build", ".", "-vet", "-warnings-as-errors", "-o:none",
                                 "-thread-count:1", f"-out:{target}"], env=env, cwd=tmp,
                                timeout=75, check=False)
        assert result.returncode == 0, result
        subprocess.run([target], env=env, cwd=tmp, stdin=subprocess.DEVNULL, timeout=30, check=True)
        assert list((root / "config").iterdir()) == []
        assert list((root / "data").iterdir()) == []
        assert inventory(save) == before, "A coach fork unexpectedly touched a save record."


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--source", type=Path, required=True)
    parser.add_argument("--odin", default="odin")
    args = parser.parse_args()
    binary = shutil.which(args.odin)
    assert binary, "Odin compiler not found."
    run(args.source.resolve(strict=True), binary)
