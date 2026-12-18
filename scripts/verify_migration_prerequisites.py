#!/usr/bin/env python3
"""Successful later-room copy requires two actual independent prior clears."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile


def run():
    parser=argparse.ArgumentParser(description=__doc__)
    for name in ("profiles","game","legacy","replays"):
        parser.add_argument("--"+name,type=Path,required=True)
    args=parser.parse_args()
    profiles,game,old,replays=(x.resolve(strict=True) for x in (args.profiles,args.game,args.legacy,args.replays))
    env=dict(os.environ,REWIND_SAVE_DIR="",PYTHONDONTWRITEBYTECODE="1")
    with tempfile.TemporaryDirectory(prefix="rewind-migrate-proofs-",dir="/tmp") as temp:
        root=Path(temp)
        vault=root/"vault"
        env["XDG_CONFIG_HOME"]=str(root/"never-config")
        base=[sys.executable,profiles,"--vault",vault]

        def cmd(argv, success=True):
            out=subprocess.run(list(map(str,argv)),cwd=root,env=env,text=True,
                               capture_output=True,timeout=35,check=False)
            assert (out.returncode==0)==success,(out.args,out.stdout,out.stderr)
            return out.stdout if success else out.stderr

        cmd([*base,"create","replay-source"])
        source=vault/"profiles"/"replay-source"/"save"
        destination=vault/"profiles"/"safe-copy"/"save"
        leaf=source/"campaign-suspend"/"standard"/"latest.suspend"
        leaf.parent.mkdir(mode=0o700,parents=True)
        cmd([old,"--fixture-suspend",leaf])
        native=sorted(replays.glob("*.rewind"))
        assert len(native)==2
        (source/"replays").mkdir()
        for proof in native: shutil.copyfile(proof,source/"replays"/proof.name)
        (source/"record-v3-6.bin").write_bytes(b"opaque raw unproven room 3 marker")
        files=lambda: {p.relative_to(source).as_posix():hashlib.sha256(p.read_bytes()).hexdigest()
                       for p in source.rglob("*") if p.is_file()}
        immutable=files()
        move=[*base,"migrate-campaign","replay-source","safe-copy","standard","--json"]
        denied=cmd(move,False)
        assert "missing 1, 2" in denied and not destination.exists()
        report=json.loads(cmd([*move,"--include-best"]))
        assert report["verified_state"]["room"]==3 and report["campaign_save_files"]==3
        assert [(row["room"],row["reason"]) for row in report["records"] if row["action"]=="copy"]==[
            (1,"VERIFIED_NATIVE_INPUT"),(2,"VERIFIED_NATIVE_INPUT")]
        assert not destination.exists() and files()==immutable
        cmd([*move,"--include-best","--commit",report["plan_token"]])
        assert files()==immutable and not (root/"never-config").exists()
        expected={"record-v3-0.bin","record-v3-3.bin","campaign-suspend/standard/latest.suspend"}
        assert {p.relative_to(destination).as_posix() for p in destination.rglob("*") if p.is_file()}==expected
        assert "room 3" in cmd([game,"--verify-suspend",destination/"campaign-suspend/standard/latest.suspend","standard"])
        for slot in (0,3):
            proc=subprocess.run([str(game),"--audit-profile-item","track",str(slot)],
                                input=(destination/f"record-v3-{slot}.bin").read_bytes(),
                                cwd=root,env=env,capture_output=True,check=False,timeout=8)
            assert proc.returncode==0 and proc.stdout.strip()==b"VERIFIED",proc.stdout
        print("PASS LAN12 prerequisites: later-room default refusal, two true independently replayed prior clears only; no raw PB/replay/source modification")


if __name__=="__main__":
    run()
