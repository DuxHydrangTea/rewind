#!/usr/bin/env python3
"""Exercise earned receipts and a read-only archive in fresh private processes."""
import argparse
import hashlib
from pathlib import Path
import shutil
import stat
import subprocess
import tempfile

HERE = Path(__file__).resolve().parent


def inventory(root):
    tracked = {}
    for path in root.rglob("*"):
        st = path.lstat()
        tracked[path.relative_to(root)] = (
            st.st_mode, st.st_ino, st.st_mtime_ns, st.st_ctime_ns,
            hashlib.sha256(path.read_bytes()).digest() if stat.S_ISREG(st.st_mode) else None)
    return tracked


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--source", required=True, type=Path)
    parser.add_argument("--odin", default="odin")
    args = parser.parse_args()
    source = args.source.resolve(strict=True)
    compiler = shutil.which(args.odin)
    assert compiler, "Odin compiler not found"
    with tempfile.TemporaryDirectory(prefix="rewind-story-archive-", dir="/tmp") as private:
        root = Path(private)
        copies, save = (root / name for name in ("driver-source", "profile"))
        for directory in (copies, save, root / "home", root / "cfg", root / "tmp"):
            directory.mkdir(mode=0o700)
        shutil.copytree(source / "src", copies / "src")
        shutil.copyfile(source / "VERSION", copies / "VERSION")
        route = (HERE.parent / "story_route" / "main.odin").read_text()
        assert route.count("main :: proc() {") == 1
        (copies / "route_helpers.odin").write_text(route.replace("main :: proc() {", "prior_story_test :: proc() {"))
        shutil.copyfile(HERE / "main.odin", copies / "main.odin")
        argv_env = {
            "HOME": str(root / "home"), "REWIND_SAVE_DIR": str(save),
            "XDG_CONFIG_HOME": str(root / "cfg"), "TMPDIR": str(root / "tmp"),
            "PATH": "/usr/bin:/bin", "LANG": "C.UTF-8",
        }
        canary = save / "opaque-user-record"
        canary.write_bytes(b"Canary only: existing unrelated data")
        expected = inventory(save)[canary.relative_to(save)]
        target = root / "story-archive-qa"
        subprocess.run([compiler, "build", ".", "-o:none", "-vet", "-warnings-as-errors",
                        "-thread-count:1", f"-out:{target}"], cwd=copies, env=argv_env,
                       stdin=subprocess.DEVNULL, check=True, timeout=75)
        subprocess.run([target, "earn"], cwd=root, env=argv_env, stdin=subprocess.DEVNULL, check=True, timeout=25)
        committed = inventory(save)
        assert committed[canary.relative_to(save)] == expected
        assert len(committed)>1, "The actual Story did not create scoped receipts."
        subprocess.run([target, "reread"], cwd=root, env=argv_env, stdin=subprocess.DEVNULL, check=True, timeout=25)
        assert inventory(save) == committed, "Read-only archive altered an inode, metadata or content."
        bad_profile = root / "corrupt-copy"
        shutil.copytree(save, bad_profile)
        fifth = bad_profile / "story-boundaries" / "chapter-05.receipt"
        wire = bytearray(fifth.read_bytes())
        assert len(wire) == 24 and wire[:4] == b"RSR1"
        wire[-1] ^= 1
        fifth.write_bytes(wire)
        before = inventory(bad_profile)
        subprocess.run([target, "corrupt"], cwd=root,
                       env=argv_env | {"REWIND_SAVE_DIR": str(bad_profile)},
                       stdin=subprocess.DEVNULL, check=True, timeout=25)
        assert inventory(bad_profile) == before, "Corrupt read repaired or rewrote the fixture."
        subprocess.run([target, "disabled"], cwd=root, env=argv_env | {"REWIND_SAVE_DIR": ""},
                       stdin=subprocess.DEVNULL, check=True, timeout=25)
        assert inventory(save) == committed, "Save-off read touched the previous profile."
        assert not list((root / "cfg").iterdir()), "Archive persisted a view preference."
        print("PASS archive read-only across processes: committed receipt files and opaque profile canary identical")


if __name__ == "__main__":
    main()
