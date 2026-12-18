#!/usr/bin/env python3
"""Normal Ga Cáp Hub, real lever/rider and accessible route frames on private Xvfb."""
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
TEAL=(113,238,220)
LIGHT=(246,245,220)
RIB=(43,64,75)
ENTER,F8,CTRL,BACK=0xff0d,0xffc5,0xffe3,0xff08


def pixels(im):
    fn=getattr(im,"get_flattened_data",im.getdata)
    return fn()


def count(im,box,col):
    return sum(p[:3]==col for p in pixels(im.crop(box)))


def expect(frame,test,label,timeout=4):
    stop=time.monotonic()+timeout
    while time.monotonic()<stop:
        im=frame()
        if value:=test(im): return im,value
        time.sleep(.018)
    raise AssertionError("Expected actual frame: "+label)


def click_at(g,env,x,y):
    d,xlib,_=g["connect"](env["DISPLAY"])
    xt=C.CDLL("libXtst.so.6")
    try:
        xt.XTestFakeMotionEvent.argtypes=[C.c_void_p,C.c_int,C.c_int,C.c_int,C.c_ulong]
        xt.XTestFakeButtonEvent.argtypes=[C.c_void_p,C.c_uint,C.c_int,C.c_ulong]
        assert xt.XTestFakeMotionEvent(d,-1,x,y,0)
        assert xt.XTestFakeButtonEvent(d,1,1,0)
        xlib.XFlush(d); time.sleep(.085)
        assert xt.XTestFakeButtonEvent(d,1,0,0)
        xlib.XFlush(d); time.sleep(.13)
    finally:
        xlib.XCloseDisplay(d)


def ground_actor(im,floor):
    top,bottom=floor-24,floor-10
    data=pixels(im.crop((29,top,285,bottom)))
    xs=sorted(29+i%256 for i,c in enumerate(data) if c[:3]==GOLD)
    return xs[len(xs)//2] if len(xs)>=12 else None


def rewind_rider(im):
    # Actual authored room 6 path (top of the player, not its feet).
    # Require a helmet/body and separately the raised white arms above it.
    if im.getpixel((412,667))[:3] not in (GOLD,TEAL): return None
    px=im.load()
    lit=[]
    for x in range(205,625):
        y=round(532-27*(x-186)/478)
        for z in range(y+6,y+25):
            if px[x,z][:3]==LIGHT: lit.append(x)
    if len(lit)<=50: return None
    x=lit[len(lit)//2]; y=round(532-27*(x-186)/478)
    return x if count(im,(x-17,y-6,x+18,y+7),LIGHT)>25 else None


def exercise(g,window,game,env,scratch,out):
    profile=scratch/"cable-window-profile"; profile.mkdir()
    (profile/"untouched.bin").write_bytes(b"isolated graphical fixture")
    def inventory():
        return {p.relative_to(profile):hashlib.sha256(p.read_bytes()).hexdigest()
                for p in profile.rglob("*") if p.is_file()}
    before=inventory()
    assert subprocess.check_output([str(game),"--version"],text=True,env=env|{"REWIND_SAVE_DIR":""}).split()==["Rewind","rewind-lan-11"]
    with window(g,game,env,scratch,profile) as (proc,key,tap,resize,grab):
        def frame(): return grab((0,0,1280,720))
        def picker(im):
            return count(im,(67,103,697,152),LIGHT)>1400 and count(im,(67,55,488,87),TEAL)>140
        def artifact(im,name):
            if out is not None: im.save(out/name)
        def chord():
            key(CTRL,1)
            try: tap(F8)
            finally: key(CTRL,0)
            time.sleep(.10)
        def click(x,y): click_at(g,env,x,y)
        def walk_to(x):
            key(ord("d"),1)
            try: expect(frame,lambda im:(ground_actor(im,580) or 0)>=x,"ground avatar reaches the actual control")
            finally: key(ord("d"),0)
            time.sleep(.12)

        hub=frame()
        assert count(hub,(765,29,942,55),LIGHT)>140,"missing visible Cable chapter card"
        artifact(hub,"cable-real-hub.png")
        chord()
        expect(frame,picker,"Ctrl+F8 opens actual Cable chapter")
        tap(BACK)
        expect(frame,lambda im:not picker(im),"Back to Hub")
        click(1000,49)
        expect(frame,picker,"mouse opens actual seven-room picker")
        resize(960,680)
        small,_=expect(lambda:grab((0,0,960,680)),
                       lambda im:im.getpixel((479,30))[:3]==(0,0,0) and im.getpixel((479,650))[:3]==(0,0,0) and max(im.getpixel((479,340))[:3])>10,
                       "letterboxed 960px redraw")
        assert count(small,(49,143,586,188),LIGHT)>1000,"title clipped at 960"
        artifact(small,"cable-real-picker-960.png")
        # Third card center mapped through actual 960x680 letterbox.
        click(581,302)
        resize(1280,720)
        a,b=(700,521),(748,421)  # Authored Switchyard endpoints, above player top coordinates.
        primary,_=expect(frame,lambda im:im.getpixel(a)[:3]==TEAL and im.getpixel(b)[:3]!=TEAL,
                         "room 3 actual selected round A")
        assert count(primary,(0,141,1280,149),RIB)>2900,"industrial cable station beam missing"
        artifact(primary,"cable-real-primary.png")
        walk_to(133)
        tap(ord("e"))
        alternate,_=expect(frame,lambda im:im.getpixel(b)[:3]==TEAL and im.getpixel(a)[:3]!=TEAL,
                           "real lever changes solid route to square B")
        artifact(alternate,"cable-real-alternate.png")
        shade_a=ImageOps.grayscale(primary)
        shade_b=ImageOps.grayscale(alternate)
        assert shade_a.getpixel(a)>shade_b.getpixel(a)+45 and shade_b.getpixel(b)>shade_a.getpixel(b)+45
        artifact(shade_b,"cable-real-alternate-gray.png")

        chord()
        expect(frame,picker,"Ctrl+F8 reopens chapter during a cable room")
        click(200,306)
        expect(frame,lambda im:im.getpixel((795,504))[:3]==TEAL,"room 1 marked endpoint")
        walk_to(140)
        tap(ord("e"))
        def ride(im):
            return sum(im.getpixel((880+i,175))[:3]==TEAL for i in range(315))
        grip,progress=expect(frame,lambda im:ride(im) if 26<ride(im)<120 else None,
                             "actual attached pose and fixed-tick rail progress")
        u=progress/315
        x,y=round(151+644*u),round(532-20*u)
        assert count(grip,(x-19,y-7,x+20,y+8),LIGHT)>8,"gripping arms missing above the helmet"
        artifact(grip,"cable-real-rider.png")
        expect(frame,lambda im:ride(im)>240,"rail moves the rider toward actual destination")
        exit_frame,_=expect(frame,lambda im:ride(im)==0,"natural release leaves no false gripping HUD")
        artifact(exit_frame,"cable-real-release.png")

        # Room 6's deliberate late landing hits the real thorn belt. The
        # live ride is gone, so this pose can only come from history samples.
        chord()
        expect(frame,picker,"return to picker for late landing")
        # The Play entry records actual deaths in its own scoped journal.
        # Use the normal remappable Practice action for this non-writing case.
        for left_edge in (783,497):  # From room 1, wrap left to rooms 7 then 6.
            tap(0xff51)
            expect(frame,lambda im:count(im,(left_edge+4,389,left_edge+17,405),LIGHT)>12,
                   "equivalent keyboard/pad navigation selection marker")
        tap(0xff09)
        expect(frame,lambda im:im.getpixel((664,497))[:3]==TEAL,"room 6 practice marked endpoint")
        walk_to(162)
        tap(ord("e"))
        expect(frame,lambda im:ride(im)>220,"room 6 is ridden into late landing")
        im,first=expect(frame,rewind_rider,"thorn death rewinds in physical grip pose")
        artifact(im,"cable-real-grip-rewind.png")
        _,older=expect(frame,lambda later:(x if (x:=rewind_rider(later)) is not None and x<=first-105 else None),
                          "historical grip genuinely travels back down cable")
        assert first-older>=105
        assert proc.poll() is None
    assert inventory()==before
    print("PASS normal Ga Cáp: Hub mouse and Ctrl+F8, 960px resized room click, real lever and A/B in grayscale, industrial truss, actual grip and end release, backswept real historical grip, no profile writes.",flush=True)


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
    g["run_input"]=lambda _game,env,scratch,_unused,*flags:exercise(g,window,game,env,scratch,args.artifacts)
    sys.argv=[str(frontend),"--game",str(game),"--xvfb",args.xvfb]
    runner()


if __name__=="__main__":
    main()
