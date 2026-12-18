#!/usr/bin/env python3
"""Check the actual Odin package edges and a proposed release Git tree."""
import argparse
from pathlib import Path
import re
import subprocess

PURE = {"geometry", "timing", "chapters", "ui", "workshop", "replay", "profile", "story"}
PACKAGES = {"game"} | PURE
IMPORT = re.compile(r'^\s*import\s+(?:[\w]+\s+)?"([^"]+)"', re.M)
DECL = re.compile(r'^\s*package\s+(\w+)\s*$', re.M)
BAD_SUFFIXES = {".o", ".pyc", ".pyo", ".rewind", ".rpk", ".rpx", ".rpr", ".suspend",
                ".sqlite", ".sqlite3", ".core", ".png", ".tgz", ".gz"}


def require(condition, message):
    if not condition:
        raise SystemExit(f"Layout check: {message}")


def edges(root):
    require({p.name for p in root.glob("*.odin")} == {"main.odin"}, "root must contain only the entry shim")
    require({p.name for p in (root/"src").iterdir() if p.is_dir()} == PACKAGES, "unexpected Odin package directory")
    graph = {p: set() for p in PACKAGES | {"main"}}
    for package in graph:
        directory = root if package=="main" else root/"src"/package
        files = sorted(directory.glob("*.odin"))
        require(bool(files), f"{package} has no Odin sources")
        for path in files:
            source = path.read_text(encoding="utf-8")
            require(DECL.search(source) and DECL.search(source)[1]==package, f"wrong package in {path.relative_to(root)}")
            for spec in IMPORT.findall(source):
                if ":" in spec:
                    collection = spec.split(":",1)[0]
                    require(collection=="core" or (((spec=="vendor:raylib" and package in {"ui","game"}) or (spec=="vendor:raylib/rlgl" and package=="game"))),
                            f"unsupported library edge {package} → {spec}")
                    continue
                dest = directory/spec
                require(not dest.is_symlink(), f"{package} import is linked")
                target = dest.resolve()
                require(target.parent==root/"src" and target.name in PACKAGES and target.exists(),
                        f"{package} → {spec} is outside declared packages")
                graph[package].add(target.name)
    require(graph["main"]=={"game"}, "root entry must import just the game")
    require(graph["game"]==PURE, "game must actually use every extracted package")
    require(all(not graph[p] for p in PURE), "a reusable package imports the game or a sibling")
    todo,done=set(),set()
    def visit(node):
        require(node not in todo,f"cyclic Odin import at {node}")
        if node in done:
            return
        todo.add(node)
        for child in graph[node]:
            visit(child)
        todo.remove(node)
        done.add(node)
    for node in graph:
        visit(node)
    print("PASS layout: root → game →",", ".join(sorted(PURE)),"(no reverse or sibling cycles)")


def tracked(repo, tree):
    result = subprocess.check_output(["git","-C",repo,"ls-tree","-rz","--full-tree",tree])
    paths = []
    for item in result.split(b"\0"):
        if not item:
            continue
        header, raw = item.split(b"\t",1)
        mode, kind, _ = header.split()
        require(kind==b"blob" and mode in (b"100644", b"100755"), "Git tree contains a link or submodule")
        p = Path(raw.decode("utf-8",errors="strict"))
        require(p.suffix not in BAD_SUFFIXES and p.name not in {"ghost_ledger","rewind", "lock","core"}
                and not any(x in {"dist","build","__pycache__",".cache",".pending"} or x.startswith(".env")
                            or x.startswith(".pending-") for x in p.parts), f"unintended file: {p}")
        paths.append(p)
    require(Path("main.odin") in paths and Path("scripts/stage_release.sh") in paths
            and Path("scripts/rewind_profiles.py") in paths and Path("docs/ARCHITECTURE.md") in paths,
            "a public entry or architecture guide is missing")
    print(f"PASS release input: {len(paths)} tracked regular source/tool/doc files; no generated outputs or links")


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("--source",type=Path,default=Path(__file__).resolve().parents[2])
    p.add_argument("--repo",type=Path)
    p.add_argument("--tree")
    args = p.parse_args()
    edges(args.source.resolve())
    if args.tree:
        require(args.repo is not None,"--tree requires --repo")
        tracked(args.repo.resolve(),args.tree)


if __name__=="__main__":
    main()
