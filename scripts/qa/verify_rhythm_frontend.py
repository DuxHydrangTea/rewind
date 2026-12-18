#!/usr/bin/env python3
"""Normal Rhythm window and real gate crossing on private Xvfb only."""
import argparse
import ctypes as C
import hashlib
from pathlib import Path
import runpy
import subprocess
import sys
import time
from collections import Counter

from PIL import ImageOps

GOLD=(255,199,103)
LIGHT=(246,245,220)
TEAL=(113,238,220)
ENTER,F7,CTRL,BACK=0xFF0D,0xFFC4,0xFFE3,0xFF08


def pixels(im):
    fn=getattr(im,"get_flattened_data",im.getdata)
    return fn()


def color_count(im,box,col):
    return sum(p[:3]==col for p in pixels(im.crop(box)))


def locate(im):
    left,top,right,bottom=24,504,700,580
    width=right-left
    x_hist=Counter()
    for i,col in enumerate(pixels(im.crop((left,top,right,bottom)))):
        if col[:3]!=GOLD: continue
        x,y=left+i%width,top+i//width
        if y+5<bottom and im.getpixel((x,y+5))[:3]==LIGHT:
            x_hist[x]+=1
    if not x_hist: return None
    n,x=max((sum(x_hist[j] for j in range(x-7,x+8)),x) for x in x_hist)
    return x if n>=10 else None


def expect(frame,check,label,timeout=3):
    end=time.monotonic()+timeout
    while time.monotonic()<end:
        im=frame()
        if val:=check(im): return im,val
        time.sleep(.018)
    raise AssertionError("Missing expected frame: "+label)


def run_ui(g,window,game,env,scratch,out):
    profile=scratch/"rhythm-profile"; profile.mkdir()
    (profile/"untouched.bin").write_bytes(b"dust-free test fixture")
    def inventory():
        return {p.name:hashlib.sha256(p.read_bytes()).hexdigest() for p in profile.rglob("*") if p.is_file()}
    before=inventory()
    version=subprocess.check_output([str(game),"--version"],text=True,env=env|{"REWIND_SAVE_DIR":""})
    assert version.split()==["Rewind","rewind-lan-9"],version

    with window(g,game,env,scratch,profile) as (p,key,tap,resize,grab):
        def frame(): return grab((0,0,1280,720))
        def picker(im):
            return color_count(im,(68,104,765,149),LIGHT)>1100 and color_count(im,(68,59,439,86),TEAL)>80
        def blocked(im):
            return color_count(im,(435,343,474,575),GOLD)>180
        def artifact(im,name):
            if out is not None: im.save(out/name)
        def chord():
            key(CTRL,1)
            try: tap(F7)
            finally: key(CTRL,0)
            time.sleep(.11)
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
                time.sleep(.15)
            finally:
                xlib.XCloseDisplay(d)

        hub=frame()
        artifact(hub,"rhythm-real-hub.png")
        assert color_count(hub,(556,613,629,639),LIGHT)>60,"missing visible Rhythm card"
        click(608,626)
        expect(frame,picker,"mouse opens actual seven-room picker")
        resize(960,680)
        scaled=grab((0,0,960,680))
        assert color_count(scaled,(51,147,590,184),LIGHT)>420,"title clipped at 960"
        artifact(scaled,"rhythm-real-picker-960.png")
        resize(1280,720)
        tap(BACK)
        expect(frame,lambda im:not picker(im),"Back returns to Hub")
        chord()
        expect(frame,picker,"actual Ctrl+F7 returns to Rhythm picker")
        tap(ENTER)
        initial,x=expect(frame,lambda im:locate(im) if blocked(im) else None,"closed gate and hero in room one")
        assert x<220,x
        artifact(initial,"rhythm-real-closed.png")
        tap(ord("p"))
        paused,_=expect(frame,lambda im:color_count(im,(40,34,212,63),LIGHT)>140 and blocked(im),
                        "paused clock and stable closed gate")
        cut=(835,218,1233,299)
        assert color_count(paused,cut,LIGHT)>210,"no visible phase card on Pause"
        time.sleep(.55)
        still=frame()
        assert still.crop(cut).tobytes()==paused.crop(cut).tobytes(),"paused deadline changed"
        artifact(still,"rhythm-real-pause.png")
        tap(ord("p"))
        key(ord("d"),1)
        try:
            waited=False
            seen_open=False
            end=time.monotonic()+8
            last=0
            while time.monotonic()<end:
                im=frame(); now=locate(im)
                if now is None: continue
                last=now
                if now>379 and now<434 and blocked(im): waited=True
                if now>=402 and not blocked(im) and not seen_open:
                    seen_open=True
                    artifact(im,"rhythm-real-open.png")
                    gray=ImageOps.grayscale(im.crop((435,343,474,575)))
                    initial_gray=ImageOps.grayscale(initial.crop((435,343,474,575)))
                    assert sum(pixels(initial_gray))>sum(pixels(gray))+1500
                if now>505 and seen_open: break
                time.sleep(.018)
            assert waited and seen_open and last>505,(waited,seen_open,last)
        finally:
            key(ord("d"),0)
        assert p.poll() is None
    assert inventory()==before
    print("PASS normal Rhythm: mouse and Ctrl+F7, 960px seven-room picker, paused countdown frozen, actual shutter blocks then opens and is crossed, grayscale distinction; scratch unchanged.",flush=True)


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
    g["run_input"]=lambda _game,env,scratch,_unused,*flags:run_ui(g,window,game,env,scratch,args.artifacts)
    sys.argv=[str(frontend),"--game",str(game),"--xvfb",args.xvfb]
    runner()


if __name__=="__main__":
    main()
