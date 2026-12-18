#!/usr/bin/env python3
"""Exercise Tide from the actual window on private Xvfb and disposable saves."""
import argparse
from collections import Counter
import ctypes as C
from pathlib import Path
import runpy
import subprocess
import sys
import time

from PIL import ImageOps

GOLD=(255,199,103)
HOT=(255,104,94)
LIGHT=(246,245,220)
WATER=(138,227,233)
ENTER,F5,CTRL,RIGHT,BACK=0xFF0D,0xFFC2,0xFFE3,0xFF53,0xFF08


def pixels(im):
    fn=getattr(im,"get_flattened_data",im.getdata)
    return fn()


def color_count(im,box,c):
    return sum(p[:3]==c for p in pixels(im.crop(box)))


def actor(im):
    x0,y0,x1,y1=22,448,711,654
    w=x1-x0
    mask=im.crop((x0,y0,x1,y1))
    found=Counter()
    for i,c in enumerate(pixels(mask)):
        if c[:3]!=GOLD:
            continue
        x,y=x0+i%w,y0+i//w
        if y+5<y1 and im.getpixel((x,y+5))[:3]==LIGHT:
            found[x]+=1
    if not found:
        return None
    scores=[(sum(found[x+i] for i in range(-7,8)),x) for x in found]
    n,x=max(scores)
    return x if n>=10 else None


def picker(im):
    return color_count(im,(70,105,620,147),LIGHT)>950 and color_count(im,(69,60,430,86),WATER)>60


def await_frame(frame,accept,timeout,label):
    end=time.monotonic()+timeout
    while time.monotonic()<end:
        im=frame()
        if result:=accept(im):
            return im,result
        time.sleep(.018)
    raise AssertionError("Timed out: "+label)


def exercise(g,window,game,env,scratch,args):
    profile=scratch/"tide-profile"
    profile.mkdir()
    version=subprocess.check_output([str(game),"--version"],text=True,env=env|{"REWIND_SAVE_DIR":""})
    assert version.split()==["Rewind","rewind-lan-7"],version
    settings=profile/"interface-v3.bin"
    with window(g,game,env,scratch,profile,allow_profile=True) as (p,key,tap,resize,grab):
        def frame():
            return grab((0,0,1280,720))

        def chord():
            key(CTRL,1)
            try:
                tap(F5)
            finally:
                key(CTRL,0)
            time.sleep(.10)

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

        def artifact(im,name):
            if args.artifacts is not None:
                im.save(args.artifacts/name)

        hub=frame()
        assert color_count(hub,(765,208,1000,233),LIGHT)>250,"missing visible Tide chapter card"
        click(1015,249)
        stage,_=await_frame(frame,picker,2,"clicking the Tide card")
        artifact(stage,"tide-picker.png")
        resize(960,680)
        resized=grab((0,0,960,680))
        assert color_count(resized,(52,70+77,477,70+117),LIGHT)>390,"picker heading lost at 960px"
        artifact(resized,"tide-picker-960.png")
        resize(1280,720)
        tap(BACK)
        chord()
        await_frame(frame,picker,2,"Ctrl+F5 from the hub")
        for _ in range(5):
            tap(RIGHT)
        picked=frame()
        assert color_count(picked,(499,385,764,403),GOLD)>280,"not room 6 selection"
        tap(ENTER)
        start,x0=await_frame(frame,lambda im:actor(im) or 0,2,"hero on the dry starting shore")
        assert x0<200,x0
        assert color_count(start,(420,482,720,488),WATER)>250,"missing real dry/air waterline"
        gray=ImageOps.grayscale(start)
        assert gray.getpixel((550,484))-gray.getpixel((550,478))>45,"waterline not distinct in grayscale"
        artifact(start,"tide-dry-waterline.png")

        key(ord("d"),1)
        try:
            deep,xdeep=await_frame(frame,lambda im:x if (x:=actor(im)) is not None and 508<=x<=553 else 0,
                                   4.5,"real walk into room 6's deep basin")
        finally:
            key(ord("d"),0)
        assert xdeep>x0+280
        artifact(deep,"tide-underwater.png")

        low,_=await_frame(frame,lambda im:color_count(im,(895,172,1086,195),GOLD)>=125,
                          3.2,"oxygen warning from actual spent breath")
        artifact(low,"tide-low-air.png")
        seen_drown=False
        trace=[]
        first=None
        before=after=None
        end=time.monotonic()+3.6
        while time.monotonic()<end:
            im=frame()
            is_banner=color_count(im,(406,662,885,672),GOLD)>=22 or color_count(im,(406,662,885,672),(113,238,220))>=22
            seen_drown|=color_count(im,(521,126,542,146),HOT)>28
            xx=actor(im)
            if is_banner and xx is not None:
                if not trace:
                    first=im
                trace.append(xx)
                before=xx if before is None else before
            elif trace and xx is not None and xx<230:
                after=xx
                break
            time.sleep(.022)
        assert seen_drown,"no actual drown event indicator; did not force a death"
        assert len(trace)>=5 and max(trace)-min(trace)>=170,(trace,after)
        assert after is not None and before is not None and before-after>=250,(before,after)
        artifact(first,"tide-real-drowning-rewind.png")
        # While in Tide play the same shortcut reopens the room list.
        chord()
        await_frame(frame,picker,2,"Ctrl+F5 while playing the Tide chapter")
        assert p.poll() is None
    assert not settings.exists(),"normal gfx proof altered interface settings"
    print(f"PASS normal Tide UI: visible card and Ctrl+F5, seven-room picker, 960px fit, grayscale waterline; actual room 6 air warning/death and {len(trace)} rewind actor frames, x={before}→{after}; scratch-only.",flush=True)


def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--game",required=True,type=Path)
    parser.add_argument("--xvfb",default="Xvfb")
    parser.add_argument("--artifacts",type=Path)
    args=parser.parse_args()
    if args.artifacts is not None:
        args.artifacts.mkdir(parents=True,exist_ok=True)
    game=args.game.resolve(strict=True)
    here=Path(__file__).resolve().parent
    frontend=here/"verify_frontend.py"
    runner=runpy.run_path(str(frontend))["main"]
    g=runner.__globals__
    window=runpy.run_path(str(here/"verify_perf_round_five.py"))["game_window"]
    g["run_input"]=lambda _game,env,scratch,_out,*flags:exercise(g,window,game,env,scratch,args)
    sys.argv=[str(frontend),"--game",str(game),"--xvfb",args.xvfb]
    runner()


if __name__=="__main__":
    main()
