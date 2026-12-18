#!/usr/bin/env python3
"""Add test-only entry points in a disposable historical source checkout."""
import argparse
from pathlib import Path
import re

FIXTURES = {
    "campaign": ("fixture_legacy_replays.odin", "--legacy-test-replays", "write_legacy_replays()"),
    "station": ("fixture_legacy_station.odin", "--legacy-test-station", "write_legacy_station()"),
    "pack": ("fixture_legacy_pack.odin", "--legacy-test-pack", "write_legacy_pack()"),
}


def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("source",type=Path)
    p.add_argument("suites",nargs="+",choices=list(FIXTURES))
    a=p.parse_args()
    root=a.source.resolve(strict=True)
    if not root.name.startswith("r13-archive-") or not (root/"VERSION").is_file() or (root/".git").exists():
        p.error("Use an isolated extracted test tree, not a working repository.")
    package=root/"src"/"game"
    modern=(package/"main.odin").is_file()
    if not modern:
        package=root
    entry=package/"main.odin"
    code=entry.read_text(encoding="utf-8")
    hook='\tif arg=="--verify" { verify(); return }\n'
    if code.count(hook)!=1 or len(set(a.suites))!=len(a.suites):
        p.error("Unsupported archive entry or repeated suite.")
    injected=[]
    for suite in a.suites:
        name,flag,call=FIXTURES[suite]
        data=Path(__file__).with_name(name).read_text(encoding="utf-8")
        if modern:
            data,n=re.subn(r"^package main$", "package game", data,count=1,flags=re.M)
            if n!=1:
                p.error("Unknown fixture package declaration.")
        with (package/name).open("x",encoding="utf-8") as f:
            f.write(data)
        injected.append(f'\tif arg=="{flag}" {{ {call}; return }}\n')
    entry.write_text(code.replace(hook,hook+"".join(injected)),encoding="utf-8")


if __name__=="__main__":
    main()
