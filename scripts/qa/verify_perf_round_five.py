#!/usr/bin/env python3
"""Round 5 #28–29: comparable local GUI latency and memory/rewind stress.

Linux/Xvfb, Pillow/XCB, libXtst, xwininfo and /proc required. Runs only on a
new private X server, with null audio and an empty synthetic save directory.
Never run the application on the real display or use the real profile.

Use the same options for the lan-4 baseline and lan-5 candidate. Timings are
observed at the screenshot poll cadence; proc CPU includes painting and is
quantized to one host clock tick. Memory signals are warnings, not leak proofs.
"""
import argparse
from contextlib import contextmanager
import ctypes as C
import hashlib
import json
import math
import os
from pathlib import Path
import re
import runpy
import statistics
import struct
import subprocess as S
import sys
import time as T

FRONTEND = Path(__file__).with_name("verify_frontend.py")
PROOF_STEPS = 120 * 90
CROP = (319, 163, 963, 512)
POLL = 0.012
GOLD = (255, 199, 103)
TEAL = (113, 238, 220)
RESIZES = ((960, 680), (800, 640), (1120, 630), (960, 540))


def f32(x):
    return struct.unpack("<f", struct.pack("<f", x))[0]


def proof_fixture(profile):
    # The default flat room has a stable geometry checksum. This is a real,
    # finishable 10,800-command route: stand still, then walk exactly until
    # the hero first overlaps the portal. No goal attestation is asserted.
    folder = profile / "workshop-share"
    folder.mkdir(parents=True)
    left, width, portal_left = 142, 36, 1120 - 26
    dx = f32(288 * f32(1 / 120))
    while_steps = 0
    while left + width <= portal_left:
        left = f32(left + dx)
        while_steps += 1
    assert 0 < while_steps < PROOF_STEPS
    doc = dict(
        version=5, cells=[0]*180 + [1]*20 + [0]*20, devices=[0]*220,
        spawn=162, exit=177, checkpoint=170, switch_cell=-1, gate_cell=-1,
        proof_version=1, checksum_high=0xf301cf3b, checksum_low=0xf07219f6,
        inputs=[0]*(PROOF_STEPS-while_steps) + [2]*while_steps,
        author_notes="", goal_echoes=-1, goal_jumps=-1, goal_ticks=-1,
        goal_checksum_high=0, goal_checksum_low=0,
    )
    path = folder / "Latency fixture.json"
    path.write_text(json.dumps(doc,separators=(",",":")),encoding="utf-8")
    return {path: hashlib.sha256(path.read_bytes()).hexdigest()}


def cpu(pid):
    p = Path(f"/proc/{pid}/stat").read_text().rsplit(")",1)[1].split()
    return (int(p[11])+int(p[12])) / os.sysconf("SC_CLK_TCK")


def memory(pid):
    root = Path(f"/proc/{pid}")
    data = root.joinpath("smaps_rollup").read_text()
    result = {
        key: int(re.search(rf"^{key}:\s+(\d+)",data,re.M)[1])
        for key in ("Rss","Pss","Private_Dirty")
    }
    result["FD"] = len(list(root.joinpath("fd").iterdir()))
    result["Threads"] = int(re.search(r"^Threads:\s+(\d+)",root.joinpath("status").read_text(),re.M)[1])
    return result


def summary(values):
    return {
        key: round(val,3)
        for key,val in zip(
            ("min","p50","p95","max"),
            (min(values),statistics.median(values),sorted(values)[math.ceil(len(values)*.95)-1],max(values)),
        )
    }


def files(profile):
    return {p:hashlib.sha256(p.read_bytes()).hexdigest() for p in profile.rglob("*") if p.is_file()}


def colors(im, box, col):
    area=im.crop(box)
    get_pixels=getattr(area,"get_flattened_data",area.getdata)
    return sum(p[:3]==col for p in get_pixels())


def verify_preview(im):
    # Both the portal-proof row and the Import as New button are required.
    # No room can open this verified preview on the legacy path if its tape
    # is truncated, late, or otherwise invalid.
    x,y=CROP[:2]
    row,button=((748-x,325-y,952-x,350-y),(752-x,370-y,952-x,415-y))
    return colors(im,row,TEAL)>=45 and colors(im,button,TEAL)>=120


def await_condition(condition,desc,timeout=3):
    end=T.perf_counter()+timeout
    while T.perf_counter()<end:
        result=condition()
        if result is not None:
            return result
        T.sleep(POLL)
    raise AssertionError("Timed out waiting for "+desc)


@contextmanager
def game_window(g,game,env,scratch,profile,allow_profile=True):
    env=env|{"REWIND_SAVE_DIR":str(profile) if allow_profile else "","XDG_CONFIG_HOME":str(profile)}
    d,x,key=g["connect"](env["DISPLAY"])
    x.XResizeWindow.argtypes=[C.c_void_p,C.c_ulong,C.c_uint,C.c_uint]
    x.XMoveWindow.argtypes=[C.c_void_p,C.c_ulong,C.c_int,C.c_int]
    x.XGetGeometry.argtypes=[C.c_void_p,C.c_ulong,C.POINTER(C.c_ulong),
        C.POINTER(C.c_int),C.POINTER(C.c_int),C.POINTER(C.c_uint),
        C.POINTER(C.c_uint),C.POINTER(C.c_uint),C.POINTER(C.c_uint)]
    try:
        with (scratch/"game.log").open("a",encoding="utf-8") as log:
            p=S.Popen([str(game)],cwd=scratch,env=env,stdout=log,stderr=S.STDOUT)
        try:
            def lookup():
                output=S.check_output(["xwininfo","-root","-tree"],env=env,text=True)
                m=re.search(r'\s(0x[0-9a-f]+) "REWIND',output)
                return int(m[1],16) if m else None
            w=await_condition(lookup,"normal Rewind window",timeout=5)
            T.sleep(.5)
            x.XSetInputFocus(d,w,1,0)
            x.XMoveWindow(d,w,0,0)
            x.XFlush(d)
            T.sleep(.15)
            assert p.poll() is None

            def grab(box=None):
                return g["ImageGrab"].grab(bbox=box,xdisplay=env["DISPLAY"])

            def tap(sym):
                key(sym,1)
                T.sleep(.05)
                key(sym,0)
                T.sleep(.075)

            def resize(width,height):
                x.XResizeWindow(d,w,width,height)
                x.XFlush(d)
                rw,rh,border,depth=(C.c_uint() for _ in range(4))
                rx,ry=C.c_int(),C.c_int()
                root=C.c_ulong()
                def fitted():
                    ready=x.XGetGeometry(d,w,C.byref(root),C.byref(rx),C.byref(ry),
                        C.byref(rw),C.byref(rh),C.byref(border),C.byref(depth))
                    return True if ready and (rw.value,rh.value)==(width,height) else None
                await_condition(fitted,"X11 resized window")
                # Let two real render frames arrive, not just the X geometry update.
                T.sleep(.07)
                im=grab((0,0,width,height))
                assert im.size==(width,height)
                assert max(im.getpixel((width//2,height//2))[:3])>10
            yield p,key,tap,resize,grab
        finally:
            if p.poll() is None:
                p.terminate()
                p.wait(timeout=8)
    finally:
        x.XCloseDisplay(d)


def verify_checking(im):
    x,y=CROP[:2]
    # Detect the real progressive bar plus its cancel button, not a redraw
    # or color changed by the desktop compositor.
    return im.getpixel((356-x,345-y))[:3]==TEAL and colors(
        im,(733-x,375-y,928-x,416-y),(255,104,94))>=35


def run_latency(g,game,env,scratch,count,cooperative):
    profile=scratch/"workshop-profile"
    before=proof_fixture(profile)
    rows=[]
    with game_window(g,game,env,scratch,profile) as (p,key,tap,_,grab):
        tap(0xFFBF) # F2 Workshop
        for index in range(count+2):
            key(0xFFE3,1) # ctrl+i Import
            tap(ord("i"))
            key(0xFFE3,0)
            T.sleep(.045)
            base=grab(CROP).tobytes()
            assert not verify_preview(grab(CROP)), "Import did not enter its picker"
            seen=set()
            first=None
            start_cpu=cpu(p.pid)
            start=T.perf_counter()
            key(0xFF0D,1)
            down=True
            try:
                while True:
                    im=grab(CROP)
                    now=T.perf_counter()-start
                    frame=im.tobytes()
                    if now>=.060 and down:
                        key(0xFF0D,0)
                        down=False
                    if frame!=base:
                        if first is None:
                            first=now
                        if verify_preview(im):
                            break
                        seen.add(hashlib.blake2s(frame,digest_size=12).digest())
                    if now>5:
                        raise AssertionError("Verified preview not reached by the 10,800-command proof")
                    T.sleep(POLL)
            finally:
                if down:
                    key(0xFF0D,0)
            used=(cpu(p.pid)-start_cpu)*1000
            if index>=2:
                rows.append((first*1000,now*1000,used,len(seen)))
                if cooperative:
                    assert len(seen)>=3, "No observable intermediate validation frames"
            tap(0xFF09) # Tab closes preview, never confirms an import or writes a room.
            assert not verify_preview(grab(CROP))
        cancel_ms=None
        if cooperative:
            key(0xFFE3,1)
            tap(ord("i"))
            key(0xFFE3,0)
            tap(0xFF0D)
            await_condition(lambda:True if verify_checking(grab(CROP)) else None,
                "nonterminal Workshop proof progress")
            start=T.perf_counter()
            key(0xFF08,1)
            try:
                await_condition(lambda:True if not verify_checking(grab(CROP)) else None,
                    "Backspace cancels the running Workshop proof")
                cancel_ms=(T.perf_counter()-start)*1000
                assert not verify_preview(grab(CROP))
            finally:
                key(0xFF08,0)
            T.sleep(max(r[1] for r in rows)/1000+.2)
            im=grab(CROP)
            assert not verify_preview(im) and not verify_checking(im), "Cancelled proof completed later"
        assert p.poll() is None
    assert files(profile)==before, "Preview wrote to or changed the synthetic profile"
    print("#28 Workshop: 10,800 real proof commands, 2 warmup, "+str(count)+
          " measurements; Xvfb screenshot sampling at >=12 ms intervals; CPU tick "+
          str(1000/os.sysconf("SC_CLK_TCK"))+" ms",flush=True)
    print(json.dumps(dict(
        first_visible_ms=summary([r[0] for r in rows]),
        proof_ready_ms=summary([r[1] for r in rows]),
        process_cpu_ms=summary([r[2] for r in rows]),
        distinct_intermediate_frames=summary([r[3] for r in rows]),
        mid_job_cancel_visible_ms=round(cancel_ms,3) if cancel_ms is not None else None,
        input_file_unchanged=True,
    ),sort_keys=True),flush=True)


def run_cycles(g,game,env,scratch,count,warmup):
    profile=scratch/"cycle-profile"
    before=files(profile)
    samples=[]
    with game_window(g,game,env,scratch,profile,allow_profile=False) as (p,key,tap,resize,grab):
        def status():
            # Only main-window game pixels. A visible progress strip is not
            # equivalent to a real death; also require the dropped life.
            im=grab()
            hearts=sum(im.getpixel((1093+k*30,39))[:3]==GOLD for k in range(5))
            rew=im.getpixel((412,667))[:3] in (GOLD,TEAL)
            echo=sum(im.getpixel((xx,513))[:3]==TEAL for xx in range(360,399))
            return hearts,rew,echo

        def check(expected,rewind,low_echo=None):
            hearts,show,echo=status()
            if hearts!=expected or show!=rewind:
                return None
            if low_echo is not None and (echo>=28)!=low_echo:
                return None
            return True
        tap(0xFF0D)
        await_condition(lambda:check(5,False,False),"five lives on first launch")
        for i in range(count):
            resize(*RESIZES[i%len(RESIZES)])
            resize(1280,720)
            key(ord("d"),1)
            try:
                await_condition(lambda:check(4,True),"actual thorn death and automatic rewind")
            finally:
                key(ord("d"),0)
            await_condition(lambda:check(4,False,True),"solid first echo after rewind")
            tap(ord("r"))
            tap(0xFF53)
            tap(0xFF0D)
            await_condition(lambda:check(5,False,False),"restart restores lives and no old echo")
            T.sleep(.18) # only compare the same restored viewport and idle state
            samples.append(memory(p.pid))
        assert p.poll() is None
    assert files(profile)==before, "Campaign stress wrote to the real or isolated profile"
    stable=samples[warmup:]
    n=min(len(stable)//2,6)
    first,last=stable[:n],stable[-n:]
    med=lambda seq,k:statistics.median([r[k] for r in seq])
    delta={k:med(last,k)-med(first,k) for k in first[0]}
    # Heuristics only: compare mature samples, never interpret total RSS
    # including shared GL allocations as a direct application leak.
    warn=delta["Pss"]>8192 or delta["Private_Dirty"]>8192 or delta["FD"]>2 or delta["Threads"]>1
    sustained=any(min(r[k] for r in last)>max(r[k] for r in first)+8192 for k in ("Pss","Private_Dirty"))
    print(f"#29 {count} normal deaths, visible rewinds & confirmed restarts; "
          f"{count*2} real resizes; {warmup} warmup excluded",flush=True)
    print(json.dumps(dict(units="KiB except FD/Threads",begin=first,end=last,
        median_delta=delta, peak={k:max(r[k] for r in stable) for k in first[0]},
        growth_warning=warn, nonoverlapping_8MiB_growth=sustained,
        no_profile_change=True),sort_keys=True),flush=True)


def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--game",type=Path,required=True)
    parser.add_argument("--xvfb",default="Xvfb")
    parser.add_argument("--proof-trials",type=int,default=8)
    parser.add_argument("--cycles",type=int,default=24)
    parser.add_argument("--warmup",type=int,default=6)
    parser.add_argument("--skip-proof",action="store_true")
    parser.add_argument("--skip-cycles",action="store_true")
    parser.add_argument("--expect-cooperative",action="store_true",
        help="Require progress frames and cancellation mid-job (apply to lan-5, not lan-4)")
    args=parser.parse_args()
    assert 1<=args.proof_trials<=50 and 0<=args.warmup<=24 and 4<=args.cycles-args.warmup<=100
    module=runpy.run_path(str(FRONTEND))["main"]
    g=module.__globals__
    def private_checks(game,env,scratch,artifacts,*flags):
        print("Testing exact "+str(game)+" sha256 "+hashlib.sha256(game.read_bytes()).hexdigest(),flush=True)
        if not args.skip_proof:
            run_latency(g,game,env,scratch,args.proof_trials,args.expect_cooperative)
        if not args.skip_cycles:
            run_cycles(g,game,env,scratch,args.cycles,args.warmup)
    g["run_input"]=private_checks
    sys.argv=[str(FRONTEND),"--game",str(args.game),"--xvfb",args.xvfb]
    module()


if __name__=="__main__":
    main()
