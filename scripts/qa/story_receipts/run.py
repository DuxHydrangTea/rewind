#!/usr/bin/env python3
"""Independent LAN23 native receipt acceptance with actual prior Story route and private profiles."""
import argparse
import os
from pathlib import Path
import runpy
import shutil
import subprocess
import tempfile


HERE=Path(__file__).resolve().parent


def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("--source",type=Path,required=True)
    p.add_argument("--odin",default="odin")
    a=p.parse_args()
    source=a.source.resolve(strict=True)
    odin=shutil.which(a.odin)
    assert odin is not None
    wire=runpy.run_path(str(HERE.parent/"verify_story_receipt_frontend.py"))
    snapshot,fnv=wire["inventory"],wire["fnv64"]
    with tempfile.TemporaryDirectory(prefix="rewind-story-receipts-actual-",dir="/tmp") as td:
        root=Path(td)
        build=root/"source"
        build.mkdir(mode=0o700)
        src=source/"src"
        (build/"src").mkdir()
        for package in src.iterdir():
            assert package.is_dir() and not package.is_symlink(),package
            target=build/"src"/package.name
            target.mkdir()
            for infile in package.glob("*.odin"):
                assert infile.is_file() and not infile.is_symlink()
                shutil.copyfile(infile,target/infile.name)
        shutil.copyfile(source/"VERSION",build/"VERSION")
        old=(HERE.parent/"story_route"/"main.odin").read_text()
        helpers,delimiter,_=old.partition("\nmain :: proc() {")
        assert delimiter and "portal :: proc(" in helpers and "near_actor :: proc(" in helpers
        (build/"proved_routes.odin").write_text(helpers+"\n")
        shutil.copyfile(HERE/"main.odin",build/"acceptance.odin")
        clean={k:str(root/v) for k,v in (("HOME","home"),("XDG_CONFIG_HOME","config"),("XDG_DATA_HOME","data"),
                                       ("XDG_CACHE_HOME","cache"),("XDG_STATE_HOME","state"),("TMPDIR","tmp"))}
        for name in clean.values():
            Path(name).mkdir(mode=0o700)
        env=os.environ|clean|{"REWIND_SAVE_DIR":""}
        binary=build/"story-receipt-acceptance"
        subprocess.run([odin,"build",".","-vet","-warnings-as-errors","-thread-count:1","-o:none",f"-out:{binary}"],
                       cwd=build,env=env,timeout=70,check=True)

        def invoke(case,profile):
            subprocess.run([binary,case],cwd=root,env=env|{"REWIND_SAVE_DIR":str(profile)},timeout=20,check=True)

        active=root/"earned"
        active.mkdir(mode=0o700)
        sentinel=active/"campaign-sentinel"
        sentinel.write_bytes(b"old campaign private fixture unchanged")
        initial=snapshot(active)
        invoke("all",active)
        saved=snapshot(active)
        bounds=Path("story-boundaries")
        assert set(saved)-set(initial)=={bounds,*[bounds/f"chapter-{i:02d}.receipt" for i in range(1,6)]}
        assert all(saved[k]==v for k,v in initial.items())
        for i in range(1,6):
            b=(active/bounds/f"chapter-{i:02d}.receipt").read_bytes()
            assert len(b)==24 and b[:8]==b"RSR1"+bytes((1,i,int(i in (2,4)),0))
            assert int.from_bytes(b[8:16],"little")==1 and int.from_bytes(b[16:24],"little")==fnv(b[:16])
        invoke("rehearsal",active)
        assert snapshot(active)==saved

        gap=root/"missing-first"
        shutil.copytree(active,gap)
        (gap/bounds/"chapter-01.receipt").unlink()
        source_before=snapshot(gap)
        invoke("missing-first",gap)
        assert snapshot(gap)==source_before and snapshot(active)==saved

        readonly=root/"read-only"
        readonly.mkdir(mode=0o700)
        (readonly/"private-sentinel").write_bytes(b"read-only rehearsal scope")
        readonly.chmod(0o500)
        try:
            assert not os.access(readonly,os.W_OK),"the private filesystem cannot enforce a read-only test"
            pre=snapshot(readonly)
            invoke("read-only",readonly)
            assert snapshot(readonly)==pre
        finally:
            readonly.chmod(0o700)
        print("PASS all five exact native receipts, rehearsal read-only, genuine gap refusal and actual nonwritable finish",flush=True)


if __name__=="__main__":
    main()
