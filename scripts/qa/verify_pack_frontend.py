#!/usr/bin/env python3
"""Normal pack cover/lock test on a private Xvfb and disposable profile."""
import argparse
import ctypes as C
import hashlib
from pathlib import Path
import runpy
import subprocess
import sys
import time

from PIL import ImageOps

GOLD=(255,199,103)
LIGHT=(246,245,220)
TEAL=(113,238,220)
CTRL,F4,ENTER,DOWN,BACK=0xFFE3,0xFFC1,0xFF0D,0xFF54,0xFF08


def pixels(image):
    fn=getattr(image,"get_flattened_data",image.getdata)
    return fn()


def colors(im,box,color):
    return sum(p[:3]==color for p in pixels(im.crop(box)))


def await_frame(frame,test,label):
    until=time.monotonic()+3
    while time.monotonic()<until:
        image=frame()
        if test(image):
            return image
        time.sleep(.035)
    raise AssertionError("Missing expected view: "+label)


def exercise(g,win,game,env,scratch,artifacts):
    temporary=scratch/"pack-profile"
    temporary.mkdir()
    sentinel=temporary/"test-sentinel"
    sentinel.write_bytes(b"private Xvfb pack test")
    def inventory():
        return {p.relative_to(temporary):hashlib.sha256(p.read_bytes()).digest()
                for p in temporary.rglob("*") if p.is_file()}
    before=inventory()
    version=subprocess.check_output([str(game),"--version"],text=True,env=env|{"REWIND_SAVE_DIR":""})
    assert version.split()==["Rewind","rewind-lan-8"],version
    with win(g,game,env,scratch,temporary) as (proc,key,tap,resize,grab):
        def frame():
            return grab((0,0,1280,720))

        def artifact(im,name):
            if artifacts is not None:
                im.save(artifacts/name)

        def cover(im):
            return colors(im,(440,104,690,142),TEAL)>110 and colors(im,(72,62,555,92),LIGHT)>600

        def select(im,i):
            y=145+i*60
            return colors(im,(445,y+4,452,y+45),GOLD)>85

        def chord():
            key(CTRL,1)
            try:
                tap(F4)
            finally:
                key(CTRL,0)
            time.sleep(.1)

        def click(x,y):
            d,xlib,_=g["connect"](env["DISPLAY"])
            xt=C.CDLL("libXtst.so.6")
            try:
                xt.XTestFakeMotionEvent.argtypes=[C.c_void_p,C.c_int,C.c_int,C.c_int,C.c_ulong]
                xt.XTestFakeButtonEvent.argtypes=[C.c_void_p,C.c_uint,C.c_int,C.c_ulong]
                assert xt.XTestFakeMotionEvent(d,-1,x,y,0)
                assert xt.XTestFakeButtonEvent(d,1,1,0)
                xlib.XFlush(d)
                time.sleep(.07)
                assert xt.XTestFakeButtonEvent(d,1,0,0)
                xlib.XFlush(d)
                time.sleep(.16)
            finally:
                xlib.XCloseDisplay(d)

        assert colors(frame(),(84,613,241,631),LIGHT)>140,"missing visible Packs hub button"
        chord()
        ready=await_frame(frame,lambda im:cover(im) and select(im,0),"Ctrl+F4 pack cover and room one")
        artifact(ready,"curated-pack.png")
        grey=ImageOps.grayscale(ready)
        open_shape=grey.crop((999,158,1023,181))
        lock_shape=grey.crop((999,218,1023,241))
        assert open_shape.tobytes()!=lock_shape.tobytes()
        assert max(pixels(open_shape))>190 and max(pixels(lock_shape))>190
        tap(DOWN)
        await_frame(frame,lambda im:cover(im) and select(im,1),"keyboard selection of locked room")
        tap(ENTER)
        assert cover(frame()) and select(frame(),1),"Enter launched a locked room"
        click(827,145+3*60+24)
        locked=await_frame(frame,lambda im:cover(im) and select(im,3),"mouse selection of locked room")
        artifact(locked,"curated-locked-valve.png")
        assert inventory()==before,"viewing a locked route modified a profile"
        resize(960,680)
        im=grab((0,0,960,680))
        assert colors(im,(54,116,431,144),LIGHT)>360,"heading clipped at 960px"
        assert (im.getpixel((960//2,12))[:3]==(0,0,0) and
                im.getpixel((960//2,82))[:3]!=(0,0,0)),"viewport letterbox missing"
        artifact(im,"curated-pack-960.png")
        resize(1280,720)
        click(1141,655)
        await_frame(frame,lambda im:not cover(im),"mouse Back")
        click(134,626)
        await_frame(frame,lambda im:cover(im) and select(im,0),"mouse entry from Hub")
        tap(ENTER)
        world=await_frame(frame,lambda im:not cover(im) and colors(im,(31,252,680,510),(41,62,77))>400,
                          "room one entered and actual echo-rib background")
        artifact(world,"curated-live-room-one.png")
        chord()
        await_frame(frame,lambda im:cover(im) and select(im,0),"return to ordered rooms from live play")
        tap(BACK)
        await_frame(frame,lambda im:not cover(im),"keyboard Back to Hub")
        assert proc.poll() is None
    assert inventory()==before,"untouched room preview/play changed test profile"
    print("PASS normal pack frontend: mouse and Ctrl+F4, order/lock and grayscale shapes, 960px fit, live room motif, mouse/key Back; scratch profile unchanged.",flush=True)


def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--game",required=True,type=Path)
    parser.add_argument("--xvfb",default="Xvfb")
    parser.add_argument("--artifacts",type=Path)
    args=parser.parse_args()
    game=args.game.resolve(strict=True)
    if args.artifacts is not None:
        args.artifacts.mkdir(parents=True,exist_ok=True)
    here=Path(__file__).resolve().parent
    frontend=here/"verify_frontend.py"
    runner=runpy.run_path(str(frontend))["main"]
    g=runner.__globals__
    win=runpy.run_path(str(here/"verify_perf_round_five.py"))["game_window"]
    native_import=runpy.run_path(str(here/"verify_pack_import_frontend.py"))["native_import"]
    def suite(_game,env,scratch,_out,*flags):
        exercise(g,win,game,env,scratch,args.artifacts)
        native_import(g,win,game,env,scratch,args.artifacts)
    g["run_input"]=suite
    sys.argv=[str(frontend),"--game",str(game),"--xvfb",args.xvfb]
    runner()


if __name__=="__main__":
    main()
