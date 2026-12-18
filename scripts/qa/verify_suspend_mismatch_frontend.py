#!/usr/bin/env python3
"""Test the actual mismatch menu and preserve a stale disposable save on private Xvfb."""
import argparse
import ctypes as C
import hashlib
from pathlib import Path
import re
import runpy
import subprocess
import sys
import time

GOLD=(255,199,103)
ENTER,F10,RIGHT,BACK=0xFF0D,0xFFC7,0xFF53,0xFF08
HEADING_BOX=(302,166,893,216)


def pixels(im):
    fn=getattr(im,"get_flattened_data",im.getdata)
    return fn()


def count(im,box,c):
    return sum(p[:3]==c for p in pixels(im.crop(box)))


def fnv(data,seed=0xcbf29ce484222325):
    for b in data:
        seed=((seed^b)*0x100000001b3)&0xffffffffffffffff
    return seed


def await_frame(frame,test,label):
    until=time.monotonic()+3
    while time.monotonic()<until:
        im=frame()
        if test(im): return im
        time.sleep(.03)
    raise AssertionError("Missing expected view: "+label)


def exercise(g,window,game,env,scratch,out):
    profile=scratch/"suspend-profile"
    leaf=profile/"campaign-suspend"/"standard"/"latest.suspend"
    leaf.parent.mkdir(parents=True)
    no_profile=env|{"REWIND_SAVE_DIR":""}
    version=subprocess.check_output([str(game),"--version"],text=True,env=no_profile)
    assert version.split()==["Rewind","rewind-lan-10"],version
    subprocess.run([str(game),"--fixture-suspend",str(leaf)],env=no_profile,check=True,timeout=15)
    wire=bytearray(leaf.read_bytes())
    assert wire[:4]==b"RSC1" and len(wire)>80
    # Keep the fixture structurally sound. Only change the recorded version
    # hash and update its checksum so the game reports Mismatch, not Corrupt.
    wire[24]^=1
    wire[72:80]=fnv(wire[80:],fnv(wire[:72])).to_bytes(8,"little")
    leaf.write_bytes(wire)
    raw=bytes(wire)
    reference=hashlib.sha256(raw).hexdigest()
    original=subprocess.run([str(game),"--verify-suspend",str(leaf),"standard"],
        env=no_profile,text=True,stdout=subprocess.PIPE,stderr=subprocess.STDOUT,timeout=8)
    assert original.returncode!=0 and "Mismatch" in original.stdout,original
    marker=profile/"sentinel.txt"
    marker.write_bytes(b"disposable test sentinel")
    def unchanged():
        assert hashlib.sha256(leaf.read_bytes()).hexdigest()==reference
        assert marker.read_bytes()==b"disposable test sentinel"

    with window(g,game,env,scratch,profile) as (p,key,tap,resize,grab):
        def frame(): return grab((0,0,1280,720))
        def modal(im): return count(im,HEADING_BOX,GOLD)>1100
        def artifact(im,name):
            if out is not None: im.save(out/name)
        def click(x,y):
            d,xlib,_=g["connect"](env["DISPLAY"])
            xt=C.CDLL("libXtst.so.6")
            try:
                xt.XTestFakeMotionEvent.argtypes=[C.c_void_p,C.c_int,C.c_int,C.c_int,C.c_ulong]
                xt.XTestFakeButtonEvent.argtypes=[C.c_void_p,C.c_uint,C.c_int,C.c_ulong]
                assert xt.XTestFakeMotionEvent(d,-1,x,y,0)
                assert xt.XTestFakeButtonEvent(d,1,1,0)
                xlib.XFlush(d); time.sleep(.08)
                assert xt.XTestFakeButtonEvent(d,1,0,0)
                xlib.XFlush(d); time.sleep(.17)
            finally: xlib.XCloseDisplay(d)
        def lose_and_regain_focus():
            d,xlib,send=g["connect"](env["DISPLAY"])
            try:
                xlib.XDefaultRootWindow.argtypes=[C.c_void_p]
                xlib.XDefaultRootWindow.restype=C.c_ulong
                root=xlib.XDefaultRootWindow(d)
                info=subprocess.check_output(["xwininfo","-root","-tree"],env=env,text=True)
                hit=re.search(r'\s(0x[0-9a-f]+) "REWIND',info)
                assert hit,"native game window not found on our private display"
                w=int(hit[1],16)
                xlib.XSetInputFocus(d,root,1,0); xlib.XFlush(d); time.sleep(.26)
                send(ENTER,1)
                try:
                    xlib.XSetInputFocus(d,w,1,0); xlib.XFlush(d)
                    time.sleep(.18)
                finally: send(ENTER,0)
                time.sleep(.23)
            finally: xlib.XCloseDisplay(d)

        initial=frame()
        assert count(initial,(96,239,374,260),GOLD)>170,"saved-run card absent after verified mismatch"
        tap(F10)
        issue=await_frame(frame,modal,"F10 mismatch modal")
        head=issue.crop(HEADING_BOX).tobytes()
        artifact(issue,"suspend-real-mismatch.png")
        resize(960,680)
        # ConfigureNotify acknowledges window geometry before Raylib presents
        # the new viewport. Wait for its bars, not merely a 960-pixel crop.
        small=await_frame(lambda:grab((0,0,960,680)),
            lambda im: all(im.getpixel(p)[:3]==(0,0,0) for p in ((479,30),(479,650)))
                       and max(im.getpixel((479,340))[:3])>10,
            "960px letterboxed mismatch frame")
        assert count(small,(227,191,679,231),GOLD)>590,"mismatch headline clipped at 960"
        artifact(small,"suspend-mismatch-960.png")
        resize(1280,720)
        tap(ENTER)  # Default button is Keep, never New.
        await_frame(frame,lambda im:not modal(im),"default Keep exits mismatch")
        unchanged()

        click(618,253)
        await_frame(frame,modal,"pointer mismatch card")
        tap(RIGHT); tap(ENTER)
        fresh=await_frame(frame,lambda im:modal(im) and im.crop(HEADING_BOX).tobytes()!=head,
                          "first deliberate new-run selection asks again")
        artifact(fresh,"suspend-fresh-confirm.png")
        tap(RIGHT)  # Arm the risky button, but deliberately lose focus.
        lose_and_regain_focus()
        await_frame(frame,lambda im:modal(im) and im.crop(HEADING_BOX).tobytes()==head,
                    "focus loss de-arms second confirmation")
        unchanged()
        tap(BACK)
        await_frame(frame,lambda im:not modal(im),"Back exits without mutations")
        unchanged()

        tap(F10)
        await_frame(frame,modal,"mismatch reopened")
        click(817,456)
        await_frame(frame,lambda im:modal(im) and im.crop(HEADING_BOX).tobytes()!=head,
                    "pointer opens independent new-run confirmation")
        click(817,456)
        play=await_frame(frame,lambda im:not modal(im) and count(im,(204,35,360,58),(246,245,220))>155,
                         "explicit new run begins")
        artifact(play,"suspend-real-fresh-run.png")
        assert p.poll() is None
        unchanged()
    unchanged()
    print("PASS actual mismatch: 960px card, mouse/F10, default Keep, Back and held Enter through focus loss cannot act; deliberate fresh starts separately, saved bytes unchanged.",flush=True)



def exercise_discard(g,window,game,env,scratch,out):
    profile=scratch/"discard-profile"
    group=profile/"campaign-suspend"
    selected=group/"standard"
    selected.mkdir(parents=True)
    leaf=selected/"latest.suspend"
    empty=env|{"REWIND_SAVE_DIR":""}
    subprocess.run([str(game),"--fixture-suspend",str(leaf),"1"],env=empty,check=True,timeout=15)
    packet=leaf.read_bytes()
    for suffix in ("previous.suspend","auto.suspend"):
        (selected/suffix).write_bytes(packet)
    other=group/"hard"; other.mkdir()
    old=(other/"latest.suspend")
    old.write_bytes(b"untouched other difficulty fixture")
    pb=profile/"record-v3-0.bin"
    pb.write_bytes(b"untouched campaign record fixture")
    def all_intact():
        assert selected.exists() and len(list(selected.iterdir()))==3
        assert all(f.read_bytes()==packet for f in selected.iterdir())
        assert old.read_bytes()==b"untouched other difficulty fixture"
        assert pb.read_bytes()==b"untouched campaign record fixture"

    f9=0xFFC6
    with window(g,game,env,scratch,profile) as (proc,key,tap,resize,grab):
        def frame(): return grab((0,0,1280,720))
        def discard(im):
            return count(im,HEADING_BOX,GOLD)>1000
        ready=frame()
        assert count(ready,(98,231,356,263),(113,238,220))>350,"valid room-one Continue is absent"
        if out is not None: ready.save(out/"suspend-real-ready.png")
        tap(f9)
        dialog=await_frame(frame,discard,"F9 delete confirmation")
        if out is not None: dialog.save(out/"suspend-real-discard-confirm.png")

        tap(ENTER) # Affirming the default Cancel does nothing to any file.
        await_frame(frame,lambda im:not discard(im),"default Cancel")
        all_intact()
        tap(f9)
        await_frame(frame,discard,"explicit deletion dialog restored")
        tap(RIGHT); tap(BACK)
        await_frame(frame,lambda im:not discard(im),"Back cancels highlighted deletion")
        all_intact()

        tap(f9)
        original=await_frame(frame,discard,"deletion dialog for original difficulty")
        tap(ord("m")) # Never retarget the dialog to another difficulty.
        assert frame().crop((301,240,644,267)).tobytes()==original.crop((301,240,644,267)).tobytes()
        all_intact()
        tap(RIGHT)
        tap(ENTER)
        await_frame(frame,lambda im:not discard(im),"explicitly selected discard completes")
        assert not selected.exists(),"selected suspend directory was not removed"
        assert old.read_bytes()==b"untouched other difficulty fixture"
        assert pb.read_bytes()==b"untouched campaign record fixture"
        assert proc.poll() is None
    print("PASS actual selected-only discard: F9 default Cancel and Back preserve all bytes, M cannot retarget, affirmative deletion removes only the chosen difficulty, PB and other modes intact.",flush=True)

def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--game",required=True,type=Path)
    parser.add_argument("--xvfb",default="Xvfb")
    parser.add_argument("--artifacts",type=Path)
    args=parser.parse_args()
    if args.artifacts is not None: args.artifacts.mkdir(parents=True,exist_ok=True)
    game=args.game.resolve(strict=True)
    here=Path(__file__).resolve().parent
    frontend=here/"verify_frontend.py"
    runner=runpy.run_path(str(frontend))["main"]
    g=runner.__globals__
    window=runpy.run_path(str(here/"verify_perf_round_five.py"))["game_window"]
    def suite(_game,env,scratch,_unused,*flags):
        exercise(g,window,game,env,scratch,args.artifacts)
        exercise_discard(g,window,game,env,scratch,args.artifacts)
    g["run_input"]=suite
    sys.argv=[str(frontend),"--game",str(game),"--xvfb",args.xvfb]
    runner()


if __name__=="__main__":
    main()
