#!/usr/bin/env python3
"""Tenth-release resume verification, using isolated profiles and private Xvfb.

Screenshots compare actual gameplay geometry, number/edge marks on the two
echoes, pose and life HUD. Transparent animation, glow, dust, and whole-frame
hashes are deliberately outside the comparison. No desktop input is sent:
the existing frontend harness starts the private X server before launch.
"""
import argparse
from collections import Counter
import hashlib
import os
from pathlib import Path
import re
import runpy
import shutil
import struct
import subprocess
import sys
import tempfile
import time

from PIL import ImageChops

GOLD=(255,199,103)
TEAL=(113,238,220)
LIGHT=(246,245,220)
HOT=(255,104,94)
ENTER=0xFF0D
SPACE=0x20
F10=0xFFC7
PAUSE=ord("p")
MOVE=ord("d")
ORIGIN=(0,0,1280,720)
STATIC_REGIONS=(
    (220,568,300,685),  # solid lower platform, away from avatar shadow
    (535,440,733,501),  # solid first ledge, never animated
    (930,433,999,500),  # right bank, away from pulsing portal
)
ROOT=Path(__file__).resolve().parent
FRONT=ROOT/"verify_frontend.py"


def wait_frame(frame,check,label,within=3):
    until=time.monotonic()+within
    while time.monotonic()<until:
        image=frame()
        if got:=check(image):
            return image,got
        time.sleep(.018)
    raise AssertionError("Missing actual game frame: "+label)


def match(image,c):
    a,b,d=image.convert("RGB").split()
    a=a.point([255 if p==c[0] else 0 for p in range(256)])
    b=b.point([255 if p==c[1] else 0 for p in range(256)])
    d=d.point([255 if p==c[2] else 0 for p in range(256)])
    return ImageChops.multiply(ImageChops.multiply(a,b),d)


def color_count(im,box,c):
    return match(im.crop(box),c).histogram()[255]


def avatar(im):
    top,bottom,right=278,666,990
    belt=match(im.crop((0,top,right,bottom)),GOLD)
    ivory=match(im.crop((0,top+6,right,bottom+6)),LIGHT)
    pair=ImageChops.multiply(belt,ivory)
    region=pair.getbbox()
    if region is None or pair.histogram()[255]<18:
        return None
    # Restrict to the strongest group: an unrelated HUD pixel cannot define
    # the avatar migration or falsely detect a rewind near the exit.
    x0,y0,x1,y1=region
    xs=Counter()
    pts=[]
    for yy in range(y0,y1):
        for xx in range(x0,x1):
            if pair.getpixel((xx,yy)):
                xs[xx]+=1
                pts.append((xx,yy))
    _,x=max((sum(xs[j] for j in range(xx-7,xx+8)),xx) for xx in xs)
    close=[(xx,yy) for xx,yy in pts if abs(xx-x)<=13]
    if len(close)<18:
        return None
    return tuple(sorted(c[i] for c in close)[len(close)//2]+(top if i else 0) for i in (0,1))


def hearts(im):
    lhs=(1093+30*i for i in range(5))
    return sum(im.getpixel((x,39))[:3]==GOLD for x in lhs)


def bar(im):
    return im.getpixel((412,667))[:3] in (GOLD,TEAL)


def cap(im,box):
    x0,y0,x1,y1=box
    bits=match(im.crop(box),TEAL)
    spans=[]
    for y in range(y1-y0):
        streak=0
        for x in range(x1-x0+1):
            if x<x1-x0 and bits.getpixel((x,y)):
                streak+=1
            elif streak:
                if streak>=25:
                    spans.append((x0+x-streak,y0+y,streak))
                streak=0
    if not spans:
        return None
    x,y,w=min(spans,key=lambda p:(-p[2],p[1],p[0]))
    # Include the adjacent ordinal glyph, not merely the color of a body.
    badge=(x+w//2-5,y-26,x+w//2+6,y-10)
    badge_mask=match(im.crop(badge),TEAL).tobytes()
    assert sum(v==255 for v in badge_mask)>=3,(x,y,w)
    return (x,y,w,hashlib.sha256(badge_mask).hexdigest())


def scene(im):
    echoes=(cap(im,(348,511,410,517)),cap(im,(423,485,489,523)))
    assert all(echoes),echoes
    a=avatar(im)
    assert a,a
    return (a,echoes,tuple(hashlib.sha256(im.crop(b).tobytes()).hexdigest()
                            for b in STATIC_REGIONS),hearts(im))


def to_two_deaths(frame,key,sample):
    frames={2:[],1:[]}
    jumped=released=False
    streak=0
    key(MOVE,1)
    start=time.monotonic()
    try:
        for i in range(210):
            im=frame()
            x,y,rew,n,e1,e2=sample(im)
            if rew and n in frames and x is not None:
                frames[n].append((x,y,e1,e2))
            if not jumped and n==2 and not rew and x is not None and 331<=x<=347:
                streak+=1
                if streak>=5:
                    key(SPACE,1)
                    jumped=True
            else:
                streak=0
            if jumped and n==1 and not released:
                key(MOVE,0)
                key(SPACE,0)
                released=True
            if released and n==1 and not rew and x is not None and len(frames[1])>=7:
                break
            time.sleep(max(0,start+(i+1)*.035-time.monotonic()))
    finally:
        key(MOVE,0)
        key(SPACE,0)
    assert jumped and released
    for n,path in frames.items():
        assert len(path)>=7 and path[0][0]-path[-1][0]>175,(n,path)
    assert max(p[2] for p in frames[1])>=28
    assert max(p[3] for p in frames[1])>=28
    return wait_frame(frame,lambda im: avatar(im) if hearts(im)==1 and not bar(im) else None,
                      "landed after second death, with last life")


def third_death(frame,key):
    trace=[]
    last=None
    still=0
    jump_until=0
    last_jump=0
    started=False
    end=time.monotonic()+16
    key(MOVE,1)
    try:
        while time.monotonic()<end:
            im=frame()
            now=time.monotonic()
            if jump_until and now>=jump_until:
                key(SPACE,0)
                jump_until=0
            a=avatar(im)
            if hearts(im)==0 and bar(im):
                if not started:
                    started=True
                    key(MOVE,0)
                    key(SPACE,0)
                    jump_until=0
                if a:
                    trace.append(a)
            if started and not bar(im) and color_count(im,(300,260,980,351),HOT)>250:
                assert len(trace)>=5,trace
                assert max(p[0] for p in trace)-min(p[0] for p in trace)>90,trace
                return im,trace
            if not started and a and last and abs(a[0]-last[0])<=2 and abs(a[1]-last[1])<=2:
                still+=1
            else:
                still=0
            last=a
            # Jump only after standing still against the echo/ledge. After
            # the tall ledge, deliberately walk off the next unbridged gap
            # instead of jumping it. This is a third actual lethal input.
            if not started and a and 285<=a[0]<=544 and still>=3 and not jump_until and now-last_jump>.65:
                key(SPACE,1)
                last_jump=now
                jump_until=now+.58
                still=0
            time.sleep(.025)
    finally:
        key(MOVE,0)
        key(SPACE,0)
    raise AssertionError(f"Third death did not reach actual Game Over; reverse={trace}, last pose={last}")


def files(root):
    return {f.relative_to(root).as_posix():hashlib.sha256(f.read_bytes()).hexdigest()
            for f in root.rglob("*") if f.is_file()}


def hard(tap):
    tap(ord("m"))
    tap(ord("m"))


def save_reenter(g,window,exe,env,scratch,artifacts):
    profile=scratch/"hard-campaign-resume"
    profile.mkdir()
    (profile/"sentinel.bin").write_bytes(b"isolated resume test sentinel")
    target=profile/"campaign-suspend"/"hard"/"latest.suspend"
    def artifact(im,name):
        if artifacts is not None:
            im.save(artifacts/name)

    with window(g,exe,env,scratch,profile) as (child,key,tap,_,grab):
        def frame(): return grab(ORIGIN)
        hard(tap)
        tap(ENTER)
        wait_frame(frame,lambda im:hearts(im)==3 and avatar(im),"three-life campaign",5)
        two,_=to_two_deaths(frame,key,g["sample"])
        artifact(two,"resume-after-two-deaths.png")

        # Save in the middle of the room, not merely at a spawn or beacon.
        key(MOVE,1)
        try:
            time.sleep(.27)
        finally:
            key(MOVE,0)
        time.sleep(.14)
        before=frame()
        pose,echo,geometry,lives=scene(before)
        assert 112<=pose[0]<=275 and lives==1,pose
        # Normal deaths may persist historical heat (notes), but not a PB
        # or an autosave. Save/Continue itself must preserve every such byte.
        before_save=files(profile)
        assert not any(k.startswith(("record-v", "campaign-suspend/")) for k in before_save),before_save
        artifact(before,"resume-before-save.png")
        tap(PAUSE)
        tap(F10)
        wait_frame(frame,lambda im: target.is_file(),
                   "save from the real pause menu produces hard/latest.suspend",5)
        assert child.poll() is None
        assert {k:v for k,v in files(profile).items() if not k.startswith("campaign-suspend/")}==before_save

    snapshot=target.read_bytes()
    before_resume=files(profile)
    with window(g,exe,env,scratch,profile) as (child,key,tap,_,grab):
        def frame(): return grab(ORIGIN)
        hard(tap)
        tap(F10)
        resumed,_=wait_frame(frame,lambda im:hearts(im)==1 and not bar(im) and avatar(im),
                              "actual fresh-process Continue",5)
        resumed_pose,resumed_echo,resumed_geo,resumed_lives=scene(resumed)
        assert abs(pose[0]-resumed_pose[0])<=2 and abs(pose[1]-resumed_pose[1])<=2,(pose,resumed_pose)
        assert resumed_echo==echo,(echo,resumed_echo)
        assert resumed_geo==geometry,"a static gameplay surface moved on Continue"
        assert resumed_lives==lives==1
        assert target.read_bytes()==snapshot
        assert files(profile)==before_resume
        artifact(resumed,"resume-after-continue.png")
        print(f"PASS L10 #24 actual before/Continue pose {pose}/{resumed_pose}, equivalent geometry, 2 unchanged ordinal marks, {lives} life; ambient/transient pixels excluded",flush=True)
        over,rew=third_death(frame,key)
        assert target.read_bytes()==snapshot
        assert child.poll() is None
        final_data=files(profile)
        assert not any(k.startswith("record-v") for k in final_data),"failed final life wrote a PB"
        assert final_data["sentinel.bin"]==before_save["sentinel.bin"]
        artifact(over,"resume-final-life-over.png")
        print(f"PASS L10 #25 actual Hard two deaths then Continue; 2 echoes persisted, reverse range {max(p[0] for p in rew)-min(p[0] for p in rew)} px, last life rewinds into Game Over",flush=True)


def fnv64(data):
    value=0xCBF29CE484222325
    for b in data:
        value=((value^b)*0x100000001B3)&0xffffffffffffffff
    return value


def isolated_env(profile):
    env=os.environ.copy()
    env.pop("DISPLAY",None)
    env.pop("WAYLAND_DISPLAY",None)
    env.update(REWIND_SAVE_DIR=str(profile),XDG_CONFIG_HOME=str(profile))
    return env


def command(argv,scratch,env,expected=0,timeout=90):
    result=subprocess.run([str(x) for x in argv],cwd=scratch,env=env,text=True,
                          stdout=subprocess.PIPE,stderr=subprocess.STDOUT,timeout=timeout)
    assert result.returncode==expected,(argv,result.returncode,result.stdout)
    return result.stdout


def check_rejection(exe,legacy,scratch):
    profile=scratch/"profile"
    profile.mkdir()
    (profile/"sentinel.txt").write_text("untouched",encoding="utf-8")
    expected=files(profile)
    env=isolated_env(profile)
    clean=scratch/"known-good.suspend"
    command([exe,"--fixture-suspend",clean],scratch,env)
    clean_content=clean.read_bytes()
    assert len(clean_content)>80 and clean_content[:4]==b"RSC1"
    signature=command([exe,"--verify-suspend",clean,"standard"],scratch,env)
    assert re.search(r"^SUSPEND_DIGEST [0-9a-f]{16}",signature,re.M),signature
    legacy_proofs={}
    for kind in ("replay","rhythm"):
        path=scratch/("lan9-"+kind+".rewind")
        args=["3"] if kind=="rhythm" else []
        command([legacy,"--fixture-"+kind,path,*args],scratch,env)
        old=command([legacy,"--verify-replay",path],scratch,env)
        match=re.search(r"^REPLAY_DIGEST [0-9a-f]{16}$",old,re.M)
        assert match,old
        legacy_proofs[path]=(path.read_bytes(),match[0])
    malformed=bytearray(clean_content)
    malformed[0]^=0x10
    layout=bytearray(clean_content)
    layout[64]^=1
    struct.pack_into("<Q",layout,72,fnv64(layout[:72]+layout[80:]))
    tests=(("malformed",malformed,"Corrupt"),("truncated",clean_content[:-1],"Corrupt"),
           ("changed-layout",layout,"Mismatch"))
    for name,payload,status in tests:
        path=scratch/(name+".suspend")
        path.write_bytes(payload)
        stat=path.stat()
        refused=command([exe,"--verify-suspend",path,"standard"],scratch,env,expected=2)
        assert "Refused suspend: "+status in refused,(name,refused)
        now=path.stat()
        assert path.read_bytes()==payload and (stat.st_ino,stat.st_mtime_ns)==(now.st_ino,now.st_mtime_ns)
    assert command([exe,"--verify-suspend",clean,"standard"],scratch,env)==signature
    assert clean.read_bytes()==clean_content
    for path,(content,digest) in legacy_proofs.items():
        output=command([exe,"--verify-replay",path],scratch,env)
        assert digest in output,(path,output)
        assert path.read_bytes()==content
    assert files(profile)==expected,"negative verifier/viewer touched a profile"
    print("PASS L10 #27 rejected bad magic/truncation and valid-checksum changed layout without changing/deleting snapshots; LAN 9 Campaign + Rhythm viewer tapes still verify byte-for-byte",flush=True)


# An isolated build against the production room solver/recorder, never against a
# physics stub. Inputs travel through step(), including actual rewind ticks.
EQUIVALENCE_ODIN=r'''package main

import "core:fmt"
import "core:os"

native_resume_no_pb :: proc(path:string,r:^Run_Recorder) {
    assert(rec_best(r).ticks==0)
    assert(rs_raw_read(path,nil)==.Absent)
}

main :: proc() {
    full,joined:=new(Game),new(Game)
    defer free(full)
    defer free(joined)
    a,b:=new(Run_Recorder),new(Run_Recorder)
    defer free(a)
    defer free(b)
    defer run_close(a)
    defer run_close(b)
    full.rec,full.difficulty,full.time,full.unlocked=a,.Standard,1.375,3
    load_room(full,3)
    pb:=fmt.tprintf("%s/record-v3-9.bin",os.args[1])
    for _ in 0..<2600 {
        if full.mode==.Play && full.serial==1 && full.ticks>=240 { break }
        assert(full.mode==.Play || full.mode==.Rewinding)
        step(full,navigator(full))
    }
    assert(full.mode==.Play && full.serial==1 && full.count==1)
    native_resume_no_pb(pb,a)
    split:=full.ticks
    full.mode=.Pause
    payload:=suspend_build(full)
    defer delete(payload)
    assert(suspend_open_packet(payload,.Standard,nil)==.Ready)
    b.persist=true
    // Both sessions represent the same player with Room 4 already unlocked.
    joined^=Game{mode=.Menu,difficulty=.Standard,unlocked=full.unlocked}
    assert(suspend_restore(payload,joined,b))
    full.mode=.Play
    assert(suspend_digest(full)==suspend_digest(joined))
    assert(full.hero==joined.hero && full.level==joined.level && full.bodies==joined.bodies)
    assert(full.history==joined.history && full.history_at==joined.history_at)
    assert(full.lives==joined.lives && full.rewinds==joined.rewinds && full.ticks==joined.ticks)
    assert(a.tape.n==b.tape.n)
    for n in 0..<a.tape.n { assert(a.tape.data[n]==b.tape.data[n]) }
    native_resume_no_pb(pb,b)
    for _ in 0..<6500 {
        if full.mode==.Review { break }
        assert(full.mode==.Play || full.mode==.Rewinding)
        c:=navigator(full)
        step(full,c)
        step(joined,c)
        assert(full.mode==joined.mode && full.hero==joined.hero && full.lives==joined.lives)
        assert(full.ticks==joined.ticks && full.bodies==joined.bodies && full.time==joined.time)
        if joined.mode!=.Review { native_resume_no_pb(pb,b) }
    }
    assert(full.mode==.Review && joined.mode==.Review && full.finished_run && joined.finished_run)
    assert(!full.route_high && full.serial==2 && joined.serial==2)
    h:=rt_state_hash(full)
    assert(h==rt_state_hash(joined) && h==a.tape.verify && h==b.tape.verify)
    assert(a.tape.valid && b.tape.valid && a.tape.n==b.tape.n)
    for n in 0..<a.tape.n { assert(a.tape.data[n]==b.tape.data[n]) }
    assert(rt_replay_verify(&a.tape) && rt_replay_verify(&b.tape))
    assert(rec_best(b).ticks==u32(joined.ticks))
    fmt.printf("PASS L10 #26 room 4 moving-ferry route: split at %d, portal at %d ticks, %d echoes, identical terminal digest %016x; restored PB only after portal\n",split,joined.ticks,joined.serial,h)
}
'''


def check_equivalence(source,scratch):
    build=scratch/"native-src"
    build.mkdir()
    for path in sorted(source.glob("*.odin")):
        if path.name=="main.odin":
            content=path.read_text(encoding="utf-8")
            assert content.count("main :: proc()")==1
            (build/path.name).write_text(content.replace("main :: proc()","qa_unused_gui_main :: proc()",1),
                                         encoding="utf-8")
        else:
            shutil.copyfile(path,build/path.name)
    shutil.copyfile(source/"VERSION",build/"VERSION")
    (build/"qa_r10_equivalence.odin").write_text(EQUIVALENCE_ODIN,encoding="utf-8")
    profile=scratch/"profile"
    profile.mkdir()
    sentinel=profile/"sentinel.txt"
    sentinel.write_text("untouched",encoding="utf-8")
    out=command(["odin","run",".","-o:none","-thread-count:1","-vet","-warnings-as-errors",
                 "--",profile],build,isolated_env(profile),timeout=180)
    assert (profile/"record-v3-9.bin").is_file() and sentinel.read_text()=="untouched"
    print(out,end="",flush=True)


def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--game",type=Path,required=True)
    parser.add_argument("--xvfb",default="Xvfb")
    parser.add_argument("--artifacts",type=Path)
    parser.add_argument("--part",choices=("gui","equivalence","rejection","all"),default="gui")
    parser.add_argument("--legacy-game",type=Path,help="Known-working LAN 9 binary for read-only replay compatibility")
    parser.add_argument("--source",type=Path,default=ROOT.parent.parent)
    args=parser.parse_args()
    exe=args.game.resolve(strict=True)
    if args.part in ("equivalence","all"):
        with tempfile.TemporaryDirectory(prefix="rewind-equivalence-") as temp:
            check_equivalence(args.source.resolve(strict=True),Path(temp))
    if args.part in ("rejection","all"):
        if args.legacy_game is None:
            parser.error("--part rejection/all requires --legacy-game")
        with tempfile.TemporaryDirectory(prefix="rewind-refusal-") as temp:
            check_rejection(exe,args.legacy_game.resolve(strict=True),Path(temp))
    if args.part not in ("gui","all"):
        return
    if args.artifacts is not None:
        args.artifacts.mkdir(parents=True,exist_ok=True)
    front=runpy.run_path(str(FRONT))
    runner=front["main"]
    g=runner.__globals__
    window=runpy.run_path(str(ROOT/"verify_perf_round_five.py"))["game_window"]
    g["run_input"]=lambda _game,env,tmp,_out,*flags:save_reenter(g,window,exe,env,tmp,args.artifacts)
    sys.argv=[str(FRONT),"--game",str(exe),"--xvfb",args.xvfb]
    runner()


if __name__=="__main__":
    main()
