#!/usr/bin/env python3
"""Stage an actual migration, then interrupt or contend at publication."""
import argparse
import fcntl
import hashlib
import json
import os
from pathlib import Path
import select
import signal
import subprocess
import sys
import tempfile


def observe(root):
    return {p.relative_to(root).as_posix(): (hashlib.sha256(p.read_bytes()).hexdigest(),
            p.stat().st_ino, p.stat().st_mtime_ns) for p in root.rglob("*") if p.is_file()}


CHILD = r"""
import signal,sys
from pathlib import Path
sys.dont_write_bytecode=True
sys.path.insert(0,sys.argv[1])
from rewind_migration import migrate_campaign
from rewind_profile_fs import Refusal
def stop_before_publish():
    # Block before telling the parent we're ready. A release signal arriving
    # before sigwait is retained instead of losing the announce/wait race.
    resume={signal.SIGUSR1}
    signal.pthread_sigmask(signal.SIG_BLOCK,resume)
    print('MIGRATION_FSYNCED_BEFORE_PUBLISH', flush=True)
    signal.sigwait(resume)
try:
    migrate_campaign(Path(sys.argv[2]),'source',sys.argv[3],'standard',commit=sys.argv[4],
                     on_staged=stop_before_publish)
except Refusal as exc:
    print('Refused: '+str(exc),file=sys.stderr)
    sys.exit(1)
"""


def run():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("--profiles", type=Path, required=True)
    p.add_argument("--lan10", type=Path, required=True)
    p.add_argument("--lan11", type=Path, required=True)
    p.add_argument("--game", type=Path, required=True)
    args=p.parse_args()
    profiles,old10,old11,game=(x.resolve(strict=True) for x in
                            (args.profiles,args.lan10,args.lan11,args.game))
    env=dict(os.environ, REWIND_SAVE_DIR="", PYTHONDONTWRITEBYTECODE="1")
    words=subprocess.check_output([str(game),"--version"],env=env,text=True,timeout=5).split()
    assert len(words)==2 and words[0]=="Rewind" and words[1].startswith("rewind-lan-")
    target_build=words[1]
    with tempfile.TemporaryDirectory(prefix="rewind-migrate-atomic-",dir="/tmp") as temp:
        root=Path(temp)
        env["XDG_CONFIG_HOME"]=str(root/"never-config")
        vault=root/"vault"
        device=vault/"profiles"
        shell=[sys.executable,str(profiles),"--vault",str(vault)]

        def invoke(argv, code=0):
            p=subprocess.run(list(map(str,argv)), cwd=root, env=env, text=True,
                             capture_output=True, timeout=35, check=False)
            assert (p.returncode==0)==(code==0),(p.args,p.stdout,p.stderr,p.returncode)
            return p.stdout if code==0 else p.stderr

        def preview(target,revision="latest",mode="standard",code=0):
            out=invoke([*shell,"migrate-campaign","source",target,mode,"--revision",revision,
                        "--preview","--json"],code)
            return json.loads(out) if code==0 else out

        def commit(target,token,code=0):
            return invoke([*shell,"migrate-campaign","source",target,"standard","--commit",token],code)

        invoke([*shell,"create","source"])
        original=device/"source"
        save=original/"save"
        slots=save/"campaign-suspend"/"standard"
        slots.mkdir(mode=0o700,parents=True)
        primary,backup=slots/"latest.suspend",slots/"previous.suspend"
        invoke([old10,"--fixture-suspend",primary,"1"])
        invoke([old11,"--fixture-suspend",backup,"1"])
        (save/"ordinary-PB-sentinel").write_bytes(b"excluded on purpose")
        (save/"practice").mkdir()
        os.mkfifo(save/"practice"/"never-open-this")
        stem=observe(original)
        # The named root is locked, and preview doesn't inspect other branches.
        with (original/"lock").open("rb") as lock:
            fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
            assert "in use" in preview("locked",code=1)
        plan=preview("out")
        assert plan["action"]=="preview_no_writes" and plan["campaign_save_files"]==1
        assert plan["source_build"]=="rewind-lan-10" and "source" not in plan
        assert not (device/"out").exists() and observe(original)==stem
        assert preview("old-copy",revision="previous")["source_build"]=="rewind-lan-11"
        assert "exact Campaign revision" in preview("missing",revision="auto",code=1)

        # Different valid source bytes make an older plan stale; damaged or
        # linked selected sources cannot borrow a valid companion revision.
        raw=primary.read_bytes()
        primary.write_bytes(backup.read_bytes())
        assert "token no longer matches" in commit("out",plan["plan_token"],code=1)
        primary.write_bytes(raw[:-1])
        assert "malformed" in preview("corrupt",code=1)
        primary.unlink()
        primary.symlink_to(backup.name)
        assert "regular files" in preview("linked",code=1)
        assert not any((device/n).exists() for n in ("out","corrupt","linked"))
        primary.unlink()
        primary.write_bytes(raw)
        stem=observe(original)

        # Real production staging: SIGKILL after staged contents and directories
        # were fsynced. No visible name exists; both old revisions retain exact bytes.
        token=preview("killed")["plan_token"]

        def staged(target,token):
            child=subprocess.Popen([sys.executable,"-c",CHILD,str(profiles.parent),
                                    str(vault),target,token], cwd=root, env=env,
                                   stdout=subprocess.PIPE,stderr=subprocess.PIPE,text=True)
            ready,_,_=select.select([child.stdout],[],[],15)
            if not ready or child.stdout.readline().strip()!="MIGRATION_FSYNCED_BEFORE_PUBLISH":
                if child.poll() is None:
                    child.kill()
                raise AssertionError(child.communicate(timeout=4))
            assert not (device/target).exists()
            stages=list(device.glob(".pending-*"))
            assert any((x/"save/campaign-suspend/standard/latest.suspend").is_file() for x in stages)
            return child

        child=staged("killed",token)
        child.kill()
        assert child.wait(timeout=4)==-signal.SIGKILL
        child.communicate()
        assert not (device/"killed").exists() and observe(original)==stem
        commit("killed",token)
        restored=device/"killed"/"save"/"campaign-suspend"/"standard"/"latest.suspend"
        assert "SUSPEND_DIGEST" in invoke([game,"--verify-suspend",restored,"standard"])
        assert set(p.relative_to(device/"killed"/"save").as_posix()
                   for p in (device/"killed"/"save").rglob("*") if p.is_file())=={
                       "campaign-suspend/standard/latest.suspend"}
        assert json.loads((device/"killed"/"profile.json").read_bytes())["build"]==target_build
        assert observe(original)==stem

        # Another writer wins the name during stage. No overwrite/clobber:
        # only their sentinel remains, and the prepared stage isn't promoted.
        rival=preview("rival")["plan_token"]
        child=staged("rival",rival)
        external=device/"rival"
        external.mkdir(mode=0o700)
        marker=external/"other-owner"
        marker.write_bytes(b"untouched racing target")
        child.send_signal(signal.SIGUSR1)
        _,error=child.communicate(timeout=5)
        assert child.returncode==1 and "Destination already exists" in error
        assert set(external.iterdir())=={marker} and marker.read_bytes()==b"untouched racing target"
        assert observe(original)==stem and not (root/"never-config").exists()
        print("PASS LAN12 atomic: read-only preview, exact revision, symlink/lock/stale-token refusal, true SIGKILL, retry, and no-clobber publication")


if __name__ == "__main__":
    run()
