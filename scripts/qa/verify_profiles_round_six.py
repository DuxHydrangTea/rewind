#!/usr/bin/env python3
"""Round 6 release acceptance against disposable profiles and a private Xvfb.

No real home or existing saves. Builds neither game nor launcher. Full test:
  python3 scripts/qa/verify_profiles_round_six.py --xvfb /path/to/Xvfb \
      --legacy-game dist/rewind-lan-3 --journey-game dist/rewind-lan-4
See --help for legacy-only preflight and archive validation.
"""
import argparse
from contextlib import contextmanager
import ctypes as C
import hashlib
import os
from pathlib import Path
import re
import runpy
import select
import shutil
import signal
import struct
import subprocess as S
import sys
import tarfile
import time as T

HERE=Path(__file__).resolve().parent
ROOT=HERE.parent.parent
FRONTEND=HERE/"verify_frontend.py"
LEGACY=runpy.run_path(str(HERE/"verify_perf_round_five.py"))
RETURN,CTRL=0xFF0D,0xFFE3


def insist(condition,message):
    if not condition:
        raise AssertionError(message)


def digest(p):
    return hashlib.sha256(p.read_bytes()).hexdigest()


def inventory(root):
    return {
        p.relative_to(root).as_posix(): digest(p)
        for p in root.rglob("*") if p.is_file() and not p.is_symlink()
    }


def await_value(fn,message,seconds=5):
    until=T.monotonic()+seconds
    while T.monotonic()<until:
        result=fn()
        if result:
            return result
        T.sleep(.025)
    raise AssertionError(message)


def pin_word(path):
    raw=path.read_bytes()
    magic,last,seen,cleared,pins,check=struct.unpack_from("<IIQQQI",raw)
    h=0x811c9dc5
    for b in raw[:32]:
        h=((h^b)*0x01000193)&0xffffffff
    insist(magic==0x314a5752 and h==check,"invalid Journey sidecar")
    return pins,last,seen,cleared


def legacy_fixtures(g,env,scratch,old,new):
    """Generate an exact current Journey+proof corpus; old writable app uses a clone."""
    home=scratch/"legacy-fixture-profile"
    home.mkdir(mode=0o700)
    with LEGACY["game_window"](g,new,env,scratch,home) as (p,key,tap,_,grab):
        tap(ord("j"))
        tap(ord("e")) # pin campaign room 1; does not imply visiting it
        sidecar=home/"journey-index-v1.bin"
        insist(pin_word(sidecar)==(1,0,0,0),"pin created an unexpected visit or completion")
        tap(0xFF08)
        g["challenge_keys"](env|{"REWIND_SAVE_DIR":str(home)},key,None,new)
        insist(p.poll() is None,"newer source process stopped before making its fixtures")
    seeds=inventory(home)
    insist("journey-index-v1.bin" in seeds and any(
        k.startswith("challenges/") and k.endswith(".rewind") for k in seeds
    ),"missing actual newer fixture")
    clone=scratch/"writable-old-copy"
    shutil.copytree(home,clone)
    with LEGACY["game_window"](g,old,env,scratch,clone) as (p,key,tap,_,grab):
        tap(0xFFBF) # F2 Workshop
        key(CTRL,1)
        try:
            tap(ord("s"))
        finally:
            key(CTRL,0)
        for ch in "oldqacopy":
            tap(ord(ch))
        tap(RETURN)
        await_value(lambda:(clone/"workshop-rooms"/"oldqacopy.json").is_file(),
                    "older app did not actually write a fresh Workshop room")
        insist(p.poll() is None,"older writable app stopped unexpectedly")
    afterward=inventory(clone)
    insist(inventory(home)==seeds,"old app touched source fixture rather than copy")
    insist(all(afterward.get(k)==v for k,v in seeds.items()),"old app changed newer profile bytes")
    insist(set(afterward)-set(seeds)=={"workshop-rooms/oldqacopy.json"},
           ("unexpected additional files",afterward.keys()-seeds.keys()))
    tapes=sorted(clone.glob("challenges/**/exports/*.rewind"))
    insist(len(tapes)==1,"expected one authentic newer challenge input tape")
    result=S.run([str(old),"--verify-replay",str(tapes[0])],cwd=scratch,
        env=env|{"REWIND_SAVE_DIR":""},text=True,stdout=S.PIPE,stderr=S.STDOUT,timeout=10)
    insist(result.returncode==2 and "unknown replay format" in result.stdout,
           ("older challenge tape compatibility unexpectedly changed",result.stdout))
    insist(inventory(clone)==afterward,"older replay refusal modified the copy")
    print(f"PASS #27: real lan-3 wrote Workshop on a clone of lan-4; {len(seeds)} actual newer Journey/challenge files match byte-for-byte. Older RWC1 playback refused without modification.",flush=True)
    return home


@contextmanager
def launched(cmd,env,log):
    with log.open("a",encoding="utf-8") as out:
        p=S.Popen([str(part) for part in cmd],env=env,stdout=out,stderr=S.STDOUT,start_new_session=True)
    p.qa_log=log
    try:
        yield p
    finally:
        # Groups below contain only the launchers/games this test itself started.
        if p.poll() is None:
            os.killpg(p.pid,signal.SIGTERM)
            try:
                p.wait(timeout=8)
            except S.TimeoutExpired:
                os.killpg(p.pid,signal.SIGKILL)
                p.wait(timeout=8)


class Vault:
    def __init__(self,script,root,env):
        self.script,self.root,self.env=script,root,env

    def command(self,*args):
        return [sys.executable,str(self.script),"--vault",str(self.root),*map(str,args)]

    def call(self,*args,ok=True):
        p=S.run(self.command(*args),env=self.env,text=True,stdout=S.PIPE,stderr=S.STDOUT,timeout=25)
        insist((p.returncode==0)==ok,(args,p.returncode,p.stdout))
        return p.stdout

    def save(self,name):
        path=Path(self.call("path",name).strip()).resolve(strict=True)
        insist(path.is_relative_to(self.root),"invalid path escaped test vault")
        return path


def concurrency(g,env,scratch,vault,version,legacy_source=None,legacy_version=None):
    for name in ("alpha","beta"):
        vault.call("create",name)
    a,b=[vault.save(name) for name in ("alpha","beta")]
    insist(a!=b and not inventory(a) and not inventory(b),"profiles were not created separately")
    d,x,key=g["connect"](env["DISPLAY"])
    x.XRaiseWindow.argtypes=[C.c_void_p,C.c_ulong]
    def ids():
        output=S.check_output(["xwininfo","-root","-tree"],env=env,text=True)
        return {int(h,16) for h in re.findall(r'\s(0x[0-9a-f]+) "REWIND',output)}
    def pick(old,process):
        def new():
            insist(process.poll() is None,("normal launch exited before window",process.returncode,process.qa_log.read_text()[-1800:]))
            extra=ids()-old
            if len(extra)!=1:
                return None
            only=next(iter(extra))
            info=S.run(["xwininfo","-id",hex(only)],env=env,
                       text=True,stdout=S.PIPE,stderr=S.DEVNULL)
            return only if info.returncode==0 and "Map State: IsViewable" in info.stdout else None
        w=await_value(new,"private Rewind window did not become viewable")
        T.sleep(.25)
        return w
    def focus(w):
        x.XRaiseWindow(d,w)
        x.XSetInputFocus(d,w,1,0); x.XFlush(d)
        T.sleep(.25)
    def tap(code):
        key(code,1); T.sleep(.065); key(code,0); T.sleep(.13)
    try:
        known=ids()
        if legacy_source is not None:
            imported=Vault(vault.script,vault.root,env|{"REWIND_SAVE_DIR":str(legacy_source)})
            prior=inventory(legacy_source)
            imported.call("snapshot-default","legacy-seed")
            vault.call("verify","legacy-seed")
            vault.call("restore","legacy-seed","older-copy")
            copy=vault.save("older-copy")
            insist(inventory(copy)==prior,"launcher did not restore exact newer bytes")
            if legacy_version is not None:
                with launched(vault.command("launch","older-copy",legacy_version),env,scratch/"older.log") as po:
                    focus(pick(known,po))
                    tap(0xFFBF)
                    key(CTRL,1)
                    try:
                        tap(ord("s"))
                    finally:
                        key(CTRL,0)
                    for ch in "managedolder":
                        tap(ord(ch))
                    tap(RETURN)
                    await_value(lambda:(copy/"workshop-rooms"/"managedolder.json").is_file(),
                                "selected older build could not save its named test copy")
                actual=inventory(copy)
                insist(all(actual.get(k)==v for k,v in prior.items()),
                       "selected older build modified newer restored bytes")
                insist(set(actual)-set(prior)=={"workshop-rooms/managedolder.json"},
                       "selected older build wrote somewhere unexpected")
                print("PASS #27 managed: explicit snapshot-default→fresh restore→selected lan-3 produced only new Workshop data; old source/snapshot unchanged.",flush=True)
            else:
                print("PASS #27 managed: packaged snapshot-default/restore preserves actual newer profile bytes.",flush=True)
            insist(inventory(legacy_source)==prior,"managed snapshot touched source")
            vault.call("verify","legacy-seed")
        with launched(vault.command("launch","alpha",version),env,scratch/"alpha.log") as pa:
            wa=pick(known,pa)
            with launched(vault.command("launch","beta",version),env,scratch/"beta.log") as pb:
                wb=pick(known|{wa},pb)
                focus(wa); tap(ord("j")); tap(ord("e"))
                insist(pin_word(a/"journey-index-v1.bin")[0]==1,"alpha did not pin first row")
                insist(not inventory(b),"alpha wrote into beta")
                hashes_a=inventory(a)
                focus(wb); tap(ord("j")); tap(ord("e"))
                insist(pin_word(b/"journey-index-v1.bin")[0]==1,"beta did not pin its first row")
                insist(inventory(a)==hashes_a,"beta altered alpha")
                hashes_b=inventory(b)
                focus(wa); tap(ord("e"))
                insist(pin_word(a/"journey-index-v1.bin")[0]==0 and inventory(b)==hashes_b,
                       "unpin in alpha changed the unrelated simultaneous beta")
                hashes_a=inventory(a)
                prior=ids()
                with launched(vault.command("launch","alpha",version),env,scratch/"duplicate.log") as dup:
                    try:
                        result=dup.wait(timeout=6)
                    except S.TimeoutExpired as e:
                        raise AssertionError("duplicate writable profile did not refuse promptly") from e
                    insist(result!=0 and "profile is in use" in dup.qa_log.read_text().lower(),
                           ("duplicate did not honor profile lock", result, dup.qa_log.read_text()[-400:]))
                insist(ids()==prior and pa.poll() is None and pb.poll() is None,
                       "duplicate produced another window or interfered with live games")
                insist(inventory(a)==hashes_a and inventory(b)==hashes_b,
                       "duplicate affected live profiles")
    finally:
        x.XCloseDisplay(d)
    T.sleep(.15)
    if legacy_version is not None and legacy_version!=version:
        with launched(vault.command("launch","alpha",legacy_version),env,scratch/"wrong-build.log") as wrong:
            try:
                code=wrong.wait(timeout=6)
            except S.TimeoutExpired as e:
                raise AssertionError("bound profile incorrectly ran a different build") from e
            refused=wrong.qa_log.read_text()
            insist(code!=0 and "bound to "+version in refused,
                   ("wrong-build refusal reason",code,refused))
        insist(inventory(a)==hashes_a,"wrong-build refusal damaged a profile")
    print("PASS #28: two simultaneous real launches, alpha unpin leaves beta pinned; duplicate writable alpha refused without a window or changes.",flush=True)
    return a,b


def interrupt_stage(vault,group,method,args,final):
    """Stop exactly our CLI child on hidden stage creation; then hard kill it."""
    folder=vault.root/group
    insist(folder.is_dir(),"missing private stage parent")
    libc=C.CDLL(None,use_errno=True)
    libc.inotify_init1.argtypes=[C.c_int]
    libc.inotify_add_watch.argtypes=[C.c_int,C.c_char_p,C.c_uint]
    fd=libc.inotify_init1(os.O_CLOEXEC|os.O_NONBLOCK)
    if fd<0:
        raise OSError(C.get_errno(),"inotify_init1")
    pending=None
    try:
        IN_CREATE=0x100
        if libc.inotify_add_watch(fd,os.fsencode(folder),IN_CREATE)<0:
            raise OSError(C.get_errno(),"inotify_add_watch")
        with launched(vault.command(method,*args),vault.env,folder.parent.parent/"interruption.log") as p:
            deadline=T.monotonic()+8
            while T.monotonic()<deadline and p.poll() is None:
                ready,_,_=select.select([fd],[],[],.1)
                if not ready:
                    continue
                buf=os.read(fd,8192)
                pos=0
                while pos+16<=len(buf):
                    _,mask,_,n=struct.unpack_from("iIII",buf,pos)
                    name=os.fsdecode(buf[pos+16:pos+16+n].split(b"\0",1)[0])
                    pos+=16+n
                    if mask&IN_CREATE and re.fullmatch(r"\.pending-[0-9a-f]{24}",name):
                        pending=folder/name
                        break
                if pending is not None:
                    break
            insist(pending is not None and p.poll() is None,
                   ("could not intercept an actual in-progress stage",method))
            os.kill(p.pid,signal.SIGSTOP)
            def stopped():
                txt=Path(f"/proc/{p.pid}/status").read_text()
                return "State:\tT" in txt
            await_value(stopped,"interrupt target did not suspend")
            insist(not final.exists() and pending.is_dir(),
                   ("did not interrupt before publication",method,final.name))
            os.kill(p.pid,signal.SIGKILL)
            insist(p.wait(timeout=8)==-signal.SIGKILL,"unexpected child exit")
        insist(not final.exists(),"interrupted stage was published")
    finally:
        os.close(fd)
    return pending


def atomicity(vault,a,b):
    bulk=a/"temporary-fixture.bin"
    with bulk.open("xb") as o:
        chunk=b"rewind-lan6-isolated-fixture-atomic-copy\n"*26000
        for _ in range(32):
            o.write(chunk)
    profile_a,profile_b=inventory(a),inventory(b)
    vault.call("snapshot","alpha","stable")
    vault.call("verify","stable")
    stable=vault.root/"snapshots"/"stable"
    prior=inventory(stable)
    insist(prior and "manifest.json" in prior,"no snapshot committed")
    s=interrupt_stage(vault,"snapshots","snapshot",("alpha","cut"),vault.root/"snapshots"/"cut")
    r=interrupt_stage(vault,"profiles","restore",("stable","cut-restore"),vault.root/"profiles"/"cut-restore")
    vault.call("verify","cut",ok=False)
    vault.call("path","cut-restore",ok=False)
    vault.call("verify","stable")
    insist(inventory(stable)==prior,"interruption altered earlier full snapshot")
    insist(inventory(a)==profile_a and inventory(b)==profile_b,"interruption touched live roots")
    # Existing destination still cannot be overwritten. A normal fresh
    # restore succeeds even with abandoned stages; its payload is exact.
    vault.call("restore","stable","beta",ok=False)
    dry=vault.call("restore","stable","restored","--preview")
    insist("temporary-fixture.bin" in dry and not (vault.root/"profiles"/"restored").exists(),
           "restore preview created a destination or omitted pending files")
    vault.call("restore","stable","restored")
    insist(inventory(vault.save("restored"))==profile_a,"fresh restore not byte-exact")
    insist(inventory(b)==profile_b and inventory(stable)==prior,"restore clobbered a source")
    print(f"PASS #29: SIGSTOP→SIGKILL interrupted hidden snapshot/restore before publish "
          f"({s.name[:8]}…, {r.name[:8]}…); earlier snapshot/profiles unchanged, fresh restore exact.",
          flush=True)


def extract_exact(archive,scratch):
    root=scratch/"release"
    root.mkdir()
    data={}
    modes={}
    with tarfile.open(archive,"r:gz") as t:
        for m in t.getmembers():
            p=Path(m.name)
            insist(not p.is_absolute() and ".." not in p.parts and len(p.parts)<9,
                   ("unsafe archive path",m.name))
            if m.isdir():
                continue
            n=p.as_posix()
            insist(m.isfile() and n not in data and m.size<=12*1024*1024,
                   ("nonregular/duplicate/oversize",m.name))
            data[n]=t.extractfile(m).read()
            modes[n]=m.mode
    manifest={}
    for row in data["SHA256SUMS"].decode().splitlines():
        sha,raw=row.split("  ",1)
        n=Path(raw)
        insist(not n.is_absolute() and ".." not in n.parts and n.as_posix() not in manifest,
               ("invalid manifest name",raw))
        manifest[n.as_posix()]=sha
    insist(set(manifest)==set(data)-{"SHA256SUMS"},"archive and manifest entries differ")
    for n,sha in manifest.items():
        insist(hashlib.sha256(data[n]).hexdigest()==sha,("archive digest mismatch",n))
    for n,raw in data.items():
        p=root/n
        p.parent.mkdir(parents=True,exist_ok=True)
        p.write_bytes(raw)
        p.chmod(0o700 if modes[n]&0o111 else 0o600)
    binary=root/"ghost_ledger"
    expected=data["VERSION"].decode().strip()
    insist(expected=="rewind-lan-6" and binary.is_file(),"archive is not lan-6")
    print(f"PASS #30 manifest: {len(data)} exact files, executable SHA256 {manifest['ghost_ledger']}.",flush=True)
    return root,expected


def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--xvfb",default="Xvfb")
    parser.add_argument("--legacy-game",default=ROOT/"dist/rewind-lan-3",type=Path)
    parser.add_argument("--journey-game",default=ROOT/"dist/rewind-lan-4",type=Path)
    parser.add_argument("--archive",type=Path,help="Run profile CLI and real lan6 launch from this validated release bundle")
    parser.add_argument("--launcher",type=Path,default=HERE.parent/"rewind_profiles.py")
    parser.add_argument("--version",default="rewind-lan-6")
    parser.add_argument("--legacy-only",action="store_true")
    parser.add_argument("--skip-legacy",action="store_true")
    args=parser.parse_args()
    module=runpy.run_path(str(FRONTEND))["main"]
    g=module.__globals__

    def run_checks(unused_game,env,scratch,artifacts,*flags):
        env=env|{"PYTHONDONTWRITEBYTECODE":"1"}
        source=None
        old_version=None
        if not args.skip_legacy:
            old=args.legacy_game.resolve(strict=True)
            new=args.journey_game.resolve(strict=True)
            source=legacy_fixtures(g,env,scratch,old,new)
            old_version=S.check_output([str(old),"--version"],env=env,text=True,timeout=10).split()[-1]
        if args.legacy_only:
            return
        version=args.version
        script=args.launcher.resolve(strict=True)
        if args.archive is not None:
            release,version=extract_exact(args.archive.resolve(strict=True),scratch)
            script=release/"scripts"/"rewind_profiles.py"
            expected=release/"ghost_ledger"
            no_profile=env|{"REWIND_SAVE_DIR":"","XDG_CONFIG_HOME":str(scratch/"no-profile")}
            isolated=scratch/"standalone"
            isolated.mkdir()
            copy=isolated/"ghost_ledger"
            shutil.copy2(expected,copy)
            v=S.check_output([str(copy),"--version"],env=no_profile,cwd=isolated,text=True,timeout=10)
            insist(v.strip().split()[-1]==version,("wrong executable version",v))
            out=S.check_output([str(copy),"--verify"],env=no_profile,cwd=isolated,text=True,timeout=25)
            insist("PASS: campaigns in all modes" in out,"standalone binary regression gate did not complete")
        vault=Vault(script,scratch/"vault",env)
        # A standalone bundle intentionally ships only its own executable.
        old_available=(script.parent.parent/"dist"/old_version).is_file() if old_version else False
        a,b=concurrency(g,env,scratch,vault,version,source,old_version if old_available else None)
        if args.archive is not None and source is not None:
            restored=vault.save("older-copy")
            before=inventory(restored)
            listing=vault.call("inventory","older-copy")
            audited=vault.call("audit","older-copy")
            insist("journey-index-v1.bin" in listing and ".rewind" in listing,
                   "read-only inventory did not recognize generated records")
            rows=[line.split("\t") for line in audited.splitlines() if "\t" in line]
            status={row[-1]:row[1] for row in rows if len(row)==4}
            insist(status.get("journey-index-v1.bin")=="VERIFIED" and
                   any(k.endswith(".rewind") and v=="VERIFIED" for k,v in status.items()),
                   ("native audit did not verify real legacy Journey+RWC1", status))
            insist(inventory(restored)==before,"native audit modified the restored fixture")
            print("PASS #30: packaged inventory and native audit recognize real legacy Journey/RWC1 read-only.",
                  flush=True)
        atomicity(vault,a,b)
        if args.archive is not None:
            print("PASS #30: isolated release verifies without sources/assets, documented create/path/launch/snapshot/verify/restore tested through packaged CLI.",flush=True)

    g["run_input"]=run_checks
    # The shared frontend starts private Xvfb and prepares null audio, then
    # calls the isolated callback above. It won't launch this positional binary.
    entry=Path(sys.executable).resolve()
    sys.argv=[str(FRONTEND),"--game",str(entry),"--xvfb",str(args.xvfb)]
    module()


if __name__=="__main__":
    main()
