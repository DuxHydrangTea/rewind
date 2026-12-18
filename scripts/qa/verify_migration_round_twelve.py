#!/usr/bin/env python3
"""R12 migration: actual old and new numbered games on a private X server.

The old Suspend is made using normal gameplay, P then F10, from a named
profile launched by the profile manager, not by editing a save. Mutations
and refusal probes only use private test copies. Does not use actual saves.
"""
import argparse
import hashlib
import os
from pathlib import Path
import re
import runpy
import shlex
import shutil
import struct
import subprocess
import sys
import time

HERE=Path(__file__).resolve().parent
RT=runpy.run_path(str(HERE/"verify_resume_round_ten.py"))
WINDOW=runpy.run_path(str(HERE/"verify_perf_round_five.py"))["game_window"]
FRONT=HERE/"verify_frontend.py"
ORIGIN=RT["ORIGIN"]
ESC=0xFF1B
F6=0xFFC3
F8=0xFFC5
F10=RT["F10"]
ENTER=RT["ENTER"]
SPACE=RT["SPACE"]
PAUSE=RT["PAUSE"]
MOVE=RT["MOVE"]
LEAF=Path("campaign-suspend/hard/latest.suspend")
CURRENT="rewind-lan-12"


def run(argv,env,cwd,data=None):
    return subprocess.run([str(x) for x in argv],env=env,cwd=cwd,
                          input=data,capture_output=True,timeout=35)


def require(result,rc=0,contains=None):
    output=(result.stdout+result.stderr).decode("utf-8","replace")
    assert result.returncode==rc,(result.args,result.returncode,output)
    if contains is not None:
        assert contains.lower() in output.lower(),output
    return output


def file_id(path):
    info=path.stat()
    return (info.st_ino,info.st_mtime_ns,hashlib.sha256(path.read_bytes()).hexdigest())


def file_manifest(path):
    return {str(p.relative_to(path)):file_id(p) for p in path.rglob("*") if p.is_file()}


def setup_manager(manager,old,current,scratch):
    # The shipped manager resolves exact numbered paths. Copy executable
    # bytes, not a patched manager or a pointer into a real profile.
    app=scratch/"numbered-app"
    (app/"scripts").mkdir(parents=True)
    (app/"dist").mkdir()
    for f in sorted(set(manager.parent.glob("rewind_profile*.py")) | set(manager.parent.glob("rewind_migration*.py"))):
        shutil.copyfile(f,app/"scripts"/f.name)
    (app/"VERSION").write_text(CURRENT+"\n",encoding="ascii")
    binaries={f"rewind-lan-{i}":old[i] for i in (10,11)}
    if current is not None:
        binaries[CURRENT]=current
    for version,path in binaries.items():
        shipped=app/"dist"/version
        shutil.copyfile(path,shipped)
        shipped.chmod(0o700)
        result=run([shipped,"--version"],disposable_env(scratch),scratch)
        assert require(result).split()==["Rewind",version]
    return app,app/"scripts"/manager.name


def disposable_env(scratch):
    env=os.environ.copy()
    env.pop("DISPLAY",None)
    env.pop("WAYLAND_DISPLAY",None)
    env.pop("REWIND_EDITOR_VERIFY_DIR",None)
    env.update(REWIND_SAVE_DIR="",XDG_CONFIG_HOME=str(scratch/"empty-xdg"),
               XDG_DATA_HOME=str(scratch/"empty-xdg"),PYTHONDONTWRITEBYTECODE="1")
    return env


def launcher(base,name,version,scratch):
    exe=scratch/(name+"-"+version)
    argv=shlex.join([*map(str,base),"launch",name,version])
    # The owned process group is stopped if UI assertions fail. No system or
    # user Rewind process is signaled. Happy path closes via the window key.
    exe.write_text("#!/bin/bash\nset -u\nsetsid "+argv+" &\nchild=$!\n"
                   "trap 'kill -TERM -- -\"$child\" 2>/dev/null || true; wait \"$child\"; exit 143' TERM INT HUP\n"
                   'wait "$child"\n',encoding="utf-8")
    exe.chmod(0o700)
    return exe


def close_gui(p,tap):
    tap(ESC)
    assert p.wait(timeout=4)==0


def snapshot_fields(raw):
    assert len(raw)>80 and raw[:4]==b"RSC1" and raw[4]==1
    ticks=struct.unpack_from("<I",raw,8)[0]
    phase=struct.unpack_from("<f",raw,12)[0]
    layout=struct.unpack_from("<Q",raw,64)[0]
    digest=struct.unpack_from("<Q",raw,32)[0]
    lives,serial,beacon=struct.unpack_from("<III",raw,40)
    assert 0<ticks==len(raw)-80
    assert struct.unpack_from("<Q",raw,72)[0]==RT["fnv64"](raw[:72]+raw[80:])
    return dict(stage=raw[5]+1,mode=raw[6],ticks=ticks,phase=phase,
                layout=layout,digest=digest,lives=lives,serial=serial,beacon=beacon)


def first_save(base,version,g,env,scratch,vault):
    name="actual-"+version
    private=disposable_env(scratch)
    require(run([*base,"create",name],private,scratch))
    root=vault/"profiles"/name
    profile=root/"save"
    sentinel=profile/"private-unrelated.txt"
    sentinel.write_bytes(b"old profile unrelated sentinel\n")
    leaf=profile/LEAF
    exe=launcher(base,name,version,scratch)
    with WINDOW(g,exe,env,scratch,profile) as (p,key,tap,_,grab):
        def frame(): return grab(ORIGIN)
        RT["hard"](tap)
        tap(ENTER)
        RT["wait_frame"](frame,lambda im:RT["hearts"](im)==3 and RT["avatar"](im),"old Hard Campaign")
        RT["to_two_deaths"](frame,key,g["sample"])
        key(MOVE,1)
        try:
            time.sleep(.26)
        finally:
            key(MOVE,0)
        time.sleep(.13)
        expected=RT["scene"](frame())
        assert 119<=expected[0][0]<=195 and expected[-1]==1,expected
        before_save=file_manifest(profile)
        tap(PAUSE)
        tap(F10)
        RT["wait_frame"](frame,lambda im:leaf.is_file(),"old game's actual P/F10 manual save",5)
        raw=leaf.read_bytes()
        data=snapshot_fields(raw)
        assert (data["stage"],data["mode"],data["lives"],data["serial"],data["beacon"])==(1,2,1,2,0),data
        assert not any(k.startswith("record-v") for k in file_manifest(profile))
        assert {k:v for k,v in file_manifest(profile).items() if not k.startswith("campaign-suspend/")}==before_save
        close_gui(p,tap)
    old_digest=f"{data['digest']:016x}"
    verification=require(run([scratch/"numbered-app/dist"/version,"--verify-suspend",leaf,"hard"],private,scratch))
    assert old_digest in verification,verification
    print(f"SOURCE {version}: real P/F10; stage 1 Hard, 2 echoes, 1 life, {data['ticks']} ticks, digest {old_digest}",flush=True)
    return name,root,raw,expected


def seal(raw):
    q=bytearray(raw)
    struct.pack_into("<Q",q,72,RT["fnv64"](q[:72]+q[80:]))
    return bytes(q)


def refuse_stdin(exe,env,scratch,raw,mode,want):
    result=run([exe,"--migrate-suspend-stdin",mode],env,scratch,data=raw)
    assert result.stdout==b"",(want,result.stdout[:80])
    assert require(result,2).strip()==want,(want,result.stderr)


def test_reference(exe,private,scratch,raw):
    fields=snapshot_fields(raw)
    for offset,name in [(16,"Unsupported_Build"),(24,"Unsupported_Build"),
                        (32,"State_Mismatch"),(64,"Layout_Mismatch"),(80,"Invalid_Input")]:
        q=bytearray(raw)
        if offset==80:
            q[offset]=255
        else:
            q[offset]^=1
        refuse_stdin(exe,private,scratch,seal(q),"hard",name)
    refuse_stdin(exe,private,scratch,raw[:-1],"hard","Malformed")
    refuse_stdin(exe,private,scratch,raw,"standard","Wrong_Mode")
    result=run([exe,"--migrate-suspend-stdin","hard"],private,scratch,data=raw)
    assert result.returncode==0 and not result.stderr,result.stderr
    new=result.stdout
    assert snapshot_fields(new)==fields and new[80:]==raw[80:]
    return new


def migration_plan(output):
    token=re.findall(r"(?mi)^.*?PLAN_TOKEN\s*[:= ]\s*([0-9a-f]{64})\s*$",output)
    if not token:
        token=re.findall(r"(?mi)(?:--commit(?:=|\s+))\s*([0-9a-f]{64})(?:\s|$)",output)
    assert len(set(token))==1,output
    return token[0]


def migrate_and_play(base,vault,name,root,raw,expected,app,g,env,scratch):
    exe=app/"dist"/CURRENT
    private=disposable_env(scratch)
    original=file_manifest(root)
    proposed=test_reference(exe,private,scratch,raw)
    assert file_manifest(root)==original
    # A direct LAN 12 read must not silently accept stale inputs.
    require(run([exe,"--verify-suspend",root/"save"/LEAF,"hard"],private,scratch),2,"Mismatch")
    dest="migrated-"+name
    dest_root=vault/"profiles"/dest
    prefix=[*base,"migrate-campaign",name,dest,"hard"]
    old_tree=file_manifest(vault)
    plan=require(run(prefix,private,scratch))
    token=migration_plan(plan)
    assert file_manifest(vault)==old_tree and not dest_root.exists()
    wrong=("1" if token[0]=="0" else "0")+token[1:]
    denied=run([*prefix,"--commit",wrong],private,scratch)
    assert denied.returncode!=0 and not dest_root.exists() and file_manifest(vault)==old_tree
    require(run([*prefix,"--commit",token],private,scratch))
    assert file_manifest(root)==original
    restored=dest_root/"save"/LEAF
    assert restored.read_bytes()==proposed
    stored=file_id(restored)
    setup=file_manifest(dest_root/"save")
    assert set(setup)=={str(LEAF)},setup
    digest=f"{snapshot_fields(raw)['digest']:016x}"
    require(run([exe,"--verify-suspend",restored,"hard"],private,scratch),0,digest)
    # Existing profiles cannot be overwritten even using the once-valid plan.
    conflict=run([*prefix,"--commit",token],private,scratch)
    assert conflict.returncode!=0 and file_manifest(dest_root/"save")==setup
    launch=launcher(base,dest,CURRENT,scratch)
    with WINDOW(g,launch,env,scratch,dest_root/"save") as (p,key,tap,_,grab):
        def frame(): return grab(ORIGIN)
        RT["hard"](tap)
        tap(F10)
        resumed,_=RT["wait_frame"](frame,lambda im:RT["hearts"](im)==1 and RT["avatar"](im)
                                   and not RT["bar"](im),"migrated actual F10 Continue",5)
        pos,echo,tiles,life=RT["scene"](resumed)
        expect_pos,expect_echo,expect_tiles,expect_life=expected
        assert all(abs(x-y)<=2 for x,y in zip(pos,expect_pos)),(pos,expect_pos)
        assert (echo,tiles,life)==(expect_echo,expect_tiles,expect_life)
        after_continue=file_manifest(dest_root/"save")
        nonvisit={k:v for k,v in after_continue.items() if k!="journey-index-v1.bin"}
        assert nonvisit==setup,(setup,after_continue)
        _,rew=RT["third_death"](frame,key)
        span=max(p[0] for p in rew)-min(p[0] for p in rew)
        assert span>600 and file_id(restored)==stored
        assert not any(n.startswith("record-v") for n in file_manifest(dest_root/"save"))
        close_gui(p,tap)
    assert file_manifest(root)==original
    fields=snapshot_fields(raw)
    print(f"PASS #28 {name}: preview/explicit token/new profile, exact pose {pos}, two numbered echoes, clock/phase/inputs/digest {digest}, {fields['ticks']} ticks; next real death rewinds {span} px → zero-life Game Over; source unchanged",flush=True)


def stage1_clear(frame,key,pb):
    last=None
    still=0
    release=0
    last_jump=0
    across=False
    until=time.monotonic()+18
    key(MOVE,1)
    try:
        while time.monotonic()<until and not pb.is_file():
            im=frame()
            a=RT["avatar"](im)
            now=time.monotonic()
            if release and now>=release:
                key(SPACE,0)
                release=0
            still=still+1 if a and last and all(abs(x-y)<=2 for x,y in zip(a,last)) else 0
            last=a
            ordinary=a and 285<=a[0]<=544 and still>=3
            gap=a and 711<=a[0]<=778 and abs(a[1]-408)<=3 and not across
            if (ordinary or gap) and not release and (now-last_jump>.61 or gap):
                key(SPACE,1)
                across=across or bool(gap)
                last_jump=now
                release=now+.58
                still=0
            assert RT["hearts"](im)>0,"Unexpected last-life attempt before Room 1 portal"
            time.sleep(.020)
    finally:
        key(MOVE,0)
        key(SPACE,0)
    assert pb.is_file() and across,(last,across)


def long_row(im,y,c,minimum=60,tolerance=0,first=False):
    matches=[]
    left=None
    for x in range(im.width+1):
        ok=x<im.width and all(abs(a-b)<=tolerance for a,b in zip(im.getpixel((x,y))[:3],c))
        if ok and left is None:
            left=x
        elif not ok and left is not None:
            if x-left>=minimum:
                matches.append((x-left,left))
            left=None
    if not matches:
        return None
    return matches[0][1] if first else max(matches)[1]


def mapper(frame,stage):
    im=frame()
    p=RT["avatar"](im)
    if not p or p[0]>=978:
        edge=RT["avatar"](im.crop((925,0,im.width,im.height)))
        if edge:
            p=(edge[0]+925,edge[1])
    if not p:
        return None
    if stage==1:
        return p
    row,anchor=(399,846) if stage==2 else (527,736)
    x=long_row(im,row,(170,173,160),10,5,True)
    if x is None:
        # A late transition or review overlay is not a gameplay pose.
        return None
    return (p[0]+anchor-x,p[1])


def steer(frame,key,stage,target,y=None,jump=False,within=3.5,stop=None):
    until=time.monotonic()+within
    started=time.monotonic()
    last=None
    settled=0
    axis=0
    used=set()
    if jump:
        key(SPACE,1)
    try:
        while time.monotonic()<until:
            if stop is not None and stop():
                return last
            now=time.monotonic()
            a=mapper(frame,stage)
            if a:
                q=target-a[0]
                move=-1 if q < -7 else 1 if q>7 else 0
                if axis!=move:
                    if axis:
                        key(MOVE if axis>0 else ord("a"),0)
                    if move:
                        k=MOVE if move>0 else ord("a")
                        key(k,1)
                        used.add(k)
                    axis=move
                same=last and abs(a[1]-last[1])<=2
                ok=move==0 and (y is None or abs(a[1]-y)<=4)
                settled=settled+1 if ok and same else 0
                if (settled>=2 and (not jump or now-started>.26)):
                    return a
                last=a
            time.sleep(.015)
    finally:
        for k in used:
            key(k,0)
        if jump:
            key(SPACE,0)
    raise AssertionError(("real steering failed",stage,target,y,jump,last))


def until_record(frame,tap,stage):
    tap(ENTER)
    RT["wait_frame"](frame,lambda im:RT["hearts"](im)==3 and (a:=RT["avatar"](im))
                     and abs(a[1]-(557 if stage==2 else 540))<=3,"actual next Campaign room",8)


def stage2_clear(frame,key,profile):
    steer(frame,key,2,235,557)
    steer(frame,key,2,418,518,jump=True)
    key(MOVE,1)
    try:
        RT["wait_frame"](frame,lambda im:RT["hearts"](im)==2 and RT["bar"](im),"Room 2 genuine thorn death",5)
    finally:
        key(MOVE,0)
    RT["wait_frame"](frame,lambda im:RT["hearts"](im)==2 and not RT["bar"](im) and RT["avatar"](im),"Room 2 completed rewind",5)
    a=mapper(frame,2)
    assert a,a
    if a[0]<300:
        steer(frame,key,2,235,557)
        steer(frame,key,2,418,518,jump=True)
    steer(frame,key,2,548,518)
    steer(frame,key,2,727,470,jump=True)
    steer(frame,key,2,739,470)
    steer(frame,key,2,879,380,jump=True)
    steer(frame,key,2,1061,380)
    steer(frame,key,2,1311,416,jump=True)
    pb=profile/"record-v3-5.bin"
    key(MOVE,1)
    try:
        RT["wait_frame"](frame,lambda im: pb.is_file(),"actual Room 2 portal/PB",6)
    finally:
        key(MOVE,0)


def stage3_ferry(frame,key):
    steer(frame,key,3,239,540)
    RT["wait_frame"](frame,lambda im: (x:=long_row(im,539,RT["TEAL"],95)) is not None
                     and x<323,"near ferry at Room 3 first dock",8)
    grounded=0
    key(MOVE,1)
    key(SPACE,1)
    try:
        until=time.monotonic()+1.35
        while time.monotonic()<until:
            a=mapper(frame,3)
            grounded=grounded+1 if a and a[0]>346 and abs(a[1]-520)<=2 else 0
            if grounded>=2:
                break
            time.sleep(.014)
    finally:
        key(MOVE,0)
        key(SPACE,0)
    assert grounded>=2,"normal held jump did not board the actual Room 3 ferry"
    # The hero's camera-corrected position is a more reliable way to
    # time the far dock than a paint strip partly covered by his shadow.
    RT["wait_frame"](frame,lambda im: (a:=mapper(frame,3)) and a[0]>=574 and abs(a[1]-520)<=4,
                     "real ferry carries the grounded hero near far dock",6)
    steer(frame,key,3,792,508,jump=True,within=2.8)
    steer(frame,key,3,820,508)


def deep_save(base,g,env,scratch,vault):
    version="rewind-lan-11"
    name="legit-night-ferry"
    private=disposable_env(scratch)
    require(run([*base,"create",name],private,scratch))
    root=vault/"profiles"/name
    profile=root/"save"
    relative=Path("campaign-suspend/hard/auto.suspend")
    auto=profile/relative
    exe=launcher(base,name,version,scratch)
    with WINDOW(g,exe,env,scratch,profile) as (p,key,tap,_,grab):
        def frame(): return grab(ORIGIN)
        RT["hard"](tap)
        tap(ENTER)
        RT["wait_frame"](frame,lambda im:RT["hearts"](im)==3 and RT["avatar"](im),"old Hard Campaign")
        RT["to_two_deaths"](frame,key,g["sample"])
        stage1_clear(frame,key,profile/"record-v3-2.bin")
        tap(F6)
        RT["wait_frame"](frame,lambda im: next(iter((profile/"replays").glob("*.rewind")),None),"Room 1 F6 exported ordinary portal replay",3)
        until_record(frame,tap,2)
        print("SOURCE progression: actual GUI Room 1 entered Room 2",flush=True)
        stage2_clear(frame,key,profile)
        tap(F6)
        RT["wait_frame"](frame,lambda im: next(iter((profile/"replays").glob("room-2-*.rewind")),None),"Room 2 F6 exported ordinary portal replay",3)
        until_record(frame,tap,3)
        print("SOURCE progression: actual GUI Room 2 entered Room 3",flush=True)
        tap(PAUSE)
        tap(F8)
        tap(PAUSE)
        stage3_ferry(frame,key)
        RT["wait_frame"](frame,lambda im:auto.is_file(),"actual Room 3 newly reached beacon autosave",6)
        close_gui(p,tap)
    raw=auto.read_bytes()
    data=snapshot_fields(raw)
    assert (data["stage"],data["mode"],data["beacon"])==(3,2,2),data
    assert not (profile/LEAF).exists()
    digest=f"{data['digest']:016x}"
    print(f"SOURCE rewind-lan-11: actual Room 3 beacon autosave, {data['ticks']} ticks, digest {digest}.",flush=True)
    replay=next(iter((profile/"replays").glob("room-1-*.rewind")))
    return (name,root,raw,relative,replay)


def game_frame(g,exe,env,scratch,profile):
    """Leave the caller in charge of the WINDOW context's exit."""
    return WINDOW(g,exe,env,scratch,profile)


def forge_portal_probe(exe,old,private,scratch,old_replay,room1_snapshot):
    # Use genuine completed controls exported via F6, not a made-up bit.
    require(run([old,"--verify-replay",old_replay],private,scratch),0,"room 1")
    replay=old_replay.read_bytes()
    assert len(replay)>40 and replay[4]==0 and replay[5]==2 and replay[7]==0
    n=struct.unpack_from("<I",replay,20)[0]
    assert n==len(replay)-40
    header=bytearray(room1_snapshot[:80])
    assert header[5]==0 and header[6]==2
    header[8:12]=replay[20:24]
    header[12:16]=replay[16:20]  # necessary genuine launch clock
    packet=seal(header+replay[40:])
    refuse_stdin(exe,private,scratch,packet,"hard","Run_Already_Ended")


def nightly_resume(g,base,name,version,env,scratch,profile,expect=None):
    exe=launcher(base,name,version,scratch)
    with game_frame(g,exe,env,scratch,profile) as (p,key,tap,_,grab):
        def frame(): return grab(ORIGIN)
        RT["hard"](tap)
        tap(F10)
        im,world=RT["wait_frame"](frame,lambda im: RT["hearts"](im)==3 and (a:=RT["avatar"](im))
                                 and abs(a[1]-508)<=3 and (q:=mapper(frame,3)) and q,
                                 "actual F10 loads Night Ferry at its earned beacon",5)
        if expect is not None:
            assert all(abs(a-b)<=3 for a,b in zip(world,expect)),(world,expect)
            trace=[]
            key(MOVE,1)
            try:
                until=time.monotonic()+6
                while time.monotonic()<until:
                    im=frame()
                    if RT["hearts"](im)==2 and RT["bar"](im):
                        a=RT["avatar"](im)
                        if a is not None:
                            trace.append(a)
                    elif trace:
                        break
                    time.sleep(.025)
            finally:
                key(MOVE,0)
            assert len(trace)>=6 and max(x for x,_ in trace)-min(x for x,_ in trace)>100,trace
        close_gui(p,tap)
        return world


def verify_deep(g,base,info,vault,app,env,scratch,room1_snapshot):
    name,root,raw,relative,replay=info
    fields=snapshot_fields(raw)
    exe=app/"dist"/CURRENT
    old=app/"dist/rewind-lan-11"
    profile=root/"save"
    private=disposable_env(scratch)
    require(run([old,"--verify-suspend",profile/relative,"hard"],private,scratch))
    forge_portal_probe(exe,old,private,scratch,replay,room1_snapshot)
    expected=nightly_resume(g,base,name,"rewind-lan-11",env,scratch,profile)
    original=file_manifest(root)
    deep="earned-night-ferry-copy"
    dest=vault/"profiles"/deep
    prefix=[*base,"migrate-campaign",name,deep,"hard","--revision","auto"]
    denied=run(prefix,private,scratch)
    assert denied.returncode!=0 and "requires independently verified earlier clears" in require(denied,denied.returncode)
    assert not dest.exists() and file_manifest(root)==original
    with_proofs=[*prefix,"--include-best"]
    preview=require(run(with_proofs,private,scratch))
    assert "copy" in preview and not dest.exists() and file_manifest(root)==original
    require(run([*with_proofs,"--commit",migration_plan(preview)],private,scratch))
    migrated=dest/"save"
    expect_paths={str(LEAF),"record-v3-2.bin","record-v3-5.bin"}
    assert set(file_manifest(migrated))==expect_paths,file_manifest(migrated)
    contents=(migrated/LEAF).read_bytes()
    assert snapshot_fields(contents)==fields and contents[80:]==raw[80:]
    payload_id=file_id(migrated/LEAF)
    restored=nightly_resume(g,base,deep,CURRENT,env,scratch,migrated,expected)
    assert restored and file_id(migrated/LEAF)==payload_id and file_manifest(root)==original
    digest=f"{fields['digest']:016x}"
    print(f"PASS #28 old actual Night Ferry beacon (Room 3, {fields['ticks']} ticks, digest {digest}) → selected autosave+two proven prior clears → newest actual F10 at {restored} and another visible rewind. Locked copy/complete-input forgery rejected; original unchanged.",flush=True)


def main():
    cli=argparse.ArgumentParser(description=__doc__)
    cli.add_argument("--old10",type=Path,default=HERE.parent.parent/"dist/rewind-lan-10")
    cli.add_argument("--old11",type=Path,default=HERE.parent.parent/"dist/rewind-lan-11")
    cli.add_argument("--game",type=Path)
    cli.add_argument("--manager",type=Path,default=HERE.parent/"rewind_profiles.py")
    cli.add_argument("--xvfb",default="Xvfb")
    cli.add_argument("--sources-only",action="store_true")
    cli.add_argument("--deep-source",action="store_true",help="also play original Campaign to a real Room 3 autosave")
    args=cli.parse_args()
    if args.game is None and not args.sources_only:
        cli.error("--game is the current numbered executable, except with --sources-only")
    old={10:args.old10.resolve(strict=True),11:args.old11.resolve(strict=True)}
    current=args.game.resolve(strict=True) if args.game is not None else None
    global CURRENT
    if current is not None:
        found=subprocess.run([str(current),"--version"],capture_output=True,text=True,check=True).stdout.split()
        if len(found)!=2 or found[0]!="Rewind" or not found[1].startswith("rewind-lan-"):
            cli.error("The current binary must report its numbered build.")
        CURRENT=found[1]

    manager=args.manager.resolve(strict=True)
    front=runpy.run_path(str(FRONT))["main"]
    g=front.__globals__
    def exercise(_game,env,scratch,_out,*_):
        app,managed=setup_manager(manager,old,current,scratch)
        vault=scratch/"migration-vault"
        base=[sys.executable,managed,"--vault",vault]
        for n in (10,11):
            name,root,raw,expected=first_save(base,f"rewind-lan-{n}",g,env,scratch,vault)
            if not args.sources_only:
                migrate_and_play(base,vault,name,root,raw,expected,app,g,env,scratch)
        if args.deep_source:
            info=deep_save(base,g,env,scratch,vault)
            if not args.sources_only:
                verify_deep(g,base,info,vault,app,env,scratch,raw)
    g["run_input"]=exercise
    sys.argv=[str(FRONT),"--game",str(current or old[10]),"--xvfb",args.xvfb]
    front()


if __name__=="__main__":
    main()
