#!/usr/bin/env python3
"""Actual split-bank dispatch, both modes and scoped progress on a private X11."""
import argparse
import ctypes as C
from pathlib import Path
import re
import runpy
import struct
import sys
import time

GOLD, TEAL, LIGHT = (255,199,103), (113,238,220), (246,245,220)
PAPER = (17,27,40)
CTRL, SHIFT, F4, F7 = 0xFFE3, 0xFFE1, 0xFFC1, 0xFFC4
ENTER, TAB, BACK, DOWN, UP, SPACE = 0xFF0D, 0xFF09, 0xFF08, 0xFF54, 0xFF52, 32
ONE, TWO, KP_ONE, RUN, SOLO_CALL = ord("1"), ord("2"), 0xFFB1, ord("l"), ord("u")


def files(profile):
    return {p.relative_to(profile):p.read_bytes() for p in profile.rglob("*") if p.is_file()}


def configured_profile(root, fnv, conflict=False):
    root.mkdir()
    # Stock V4 wire, but movement/right is L and Solo interact is U with
    # legacy aliases off. A second profile deliberately assigns Jump to 2.
    keys=[65,76,50 if conflict else 32,85,340,80,257,258,259,72,82]
    a=fnv(struct.pack("<I11H11BBB",0x52570101,*keys,4,2,7,8,11,15,6,5,13,9,16,24,40)+b"\0")
    b=fnv(struct.pack("<I",0x52570201)+a+bytes((0,0,0,2)))
    c=fnv(struct.pack("<I",0x52570301)+b+bytes((60,100,1,0)))
    d=fnv(struct.pack("<I",0x52570401)+c+bytes((100,0,0,0)))
    (root/"interface-v4.bin").write_bytes(d)
    (root/"canary.bin").write_bytes(b"private dispatch GUI acceptance")


def deck_x(im):
    # Use the continuous lower hull stroke, not the visible floor lip:
    # at a real docking the rider's feet can obscure the upper white line.
    # For the native 118×26 hull the two sampled bevel offsets are fixed.
    px=im.load()
    runs=[]
    for y,inset in ((575,12),(576,14)):
        start=None
        for x in range(242,1021):
            glass=px[x,y][:3]==(126,163,173)
            if glass and start is None:
                start=x
            if not glass and start is not None:
                if 85<=x-start<=99:
                    runs.append(start-inset)
                start=None
    return sorted(runs)[len(runs)//2] if runs else None


def actor(im,top=546,bottom=577,left=36,right=475):
    # In the bounded physical lane, match the scarf and nearby ivory suit
    # cluster; body animation can move pixels several rows independently.
    area=im.crop((left,top,right,bottom))
    raw=getattr(area,"get_flattened_data",area.getdata)()
    width=right-left
    gold=[(left+i%width,top+i//width) for i,col in enumerate(raw) if col[:3]==GOLD]
    if len(gold)<13:
        return None
    x=sorted(p[0] for p in gold)[len(gold)//2]
    cluster=im.crop((max(0,x-26),top,min(im.width,x+36),bottom))
    colors=getattr(cluster,"get_flattened_data",cluster.getdata)()
    return x if sum(c[:3]==LIGHT for c in colors)>=25 else None


def meter(im):
    return im.getpixel((412,667))[:3] in (TEAL,GOLD)


def hearts(im):
    return sum(im.getpixel((1093+n*30,39))[:3]==GOLD for n in range(5))


def open_chapter(key,tap):
    key(CTRL,1)
    key(SHIFT,1)
    try:
        tap(F4)
    finally:
        key(SHIFT,0)
        key(CTRL,0)


def batch_key(g,env):
    d,x,_single=g["connect"](env["DISPLAY"])
    xt=C.CDLL("libXtst.so.6")
    xt.XTestFakeKeyEvent.argtypes=[C.c_void_p,C.c_uint,C.c_int,C.c_ulong]
    def batch(*changes):
        for symbol,down in changes:
            code=x.XKeysymToKeycode(d,symbol)
            assert code and xt.XTestFakeKeyEvent(d,code,down,0)
        x.XFlush(d)  # both physical banks reach the same normal poll
    return batch, lambda: x.XCloseDisplay(d)


def progress(before,after,expected):
    assert all(after.get(p)==raw for p,raw in before.items()),"reading the chapter modified earlier files"
    current=set(after)-set(before)
    assert len(current)==len(expected),current
    seen=[]
    keys=[]
    for p in current:
        m=re.fullmatch(r"ga-doi-ben/progress-v1-([0-9a-f]{16})/(solo|duo)/room-801\.clear",str(p))
        assert m,p
        key,mode=m.groups()
        wire=after[p]
        assert len(wire)==24 and wire[:4]==b"RFC1"
        assert struct.unpack_from("<I",wire,4)[0]==801+(65536 if mode=="duo" else 0)
        assert struct.unpack_from("<Q",wire,8)[0]==int(key,16)
        seen.append(mode)
        keys.append(key)
    assert sorted(seen)==sorted(expected) and len(set(keys))<=1


def exercise(g,h,window,game,env,scratch,fx,out):
    profile=scratch/"dispatch-controls-profile"
    configured_profile(profile,fx)
    before=files(profile)
    env=env|{"HOME":str(scratch/"no-home"),"XDG_DATA_HOME":str(scratch/"no-data")}
    logpoint="opening"
    picker=lambda im: im.getpixel((17,201))[:3]==PAPER and h["count"](im,(72,62,935,117),LIGHT)>140
    review=lambda im: h["count"](im,(510,531,770,562),LIGHT)>400 and h["count"](im,(510,567,770,596),TEAL)>105
    save=lambda im,name: im.save(out/name) if out is not None else None

    def ink(im,box,threshold):
        return sum(min(p[:3])>threshold for p in h["pixels"](im.crop(box)))

    def gate_bars(im):
        # Inside the gate jambs, above its lamp: native closed bars only
        # (same mask as the bilingual Dispatch visual gate).
        return ink(im,(1078,349,1094,478),115)

    def focused(im,x,y):
        return picker(im) and h["count"](im,(x+5,y+5,x+21,y+8),LIGHT)>10

    def press_until(frame,key,symbol,test,label):
        key(symbol,1)
        try:
            return h["expect"](frame,test,label,2)[0]
        finally:
            key(symbol,0)
            time.sleep(.08)

    def wait_dock(frame,x,label,timeout=6):
        return h["expect"](frame,lambda im:(q:=deck_x(im)) is not None and abs(q-x)<=2,label,timeout)[0]

    def walk(frame,key,target):
        key(RUN,1)
        try:
            h["expect"](frame,lambda im:(p:=actor(im)) is not None and p>=target,f"mapped runner reaches x{target}")
        finally:
            key(RUN,0)

    def hop(frame,key,x,onto):
        # Native keys, no synthetic ticks: stop steering after a short timed
        # hold rather than tracking an animated scarf at the jump apex.
        # The broad legal landing is validated twice after steering stops.
        key(SPACE,1)
        key(RUN,1)
        try:
            try:
                time.sleep(.34 if onto else .47)
            finally:
                key(RUN,0)
            time.sleep(.44)
            a,b,l,r=(511,549,262,374) if onto else (547,576,827,949)
            observe=lambda im: actor(im,a,b,l,r)
            _,pose=h["expect"](frame,lambda im:(p:=observe(im)) is not None and abs(p-x)<45 and p,
                              "actual supported height after jump",2)
            time.sleep(.15)
            assert abs(observe(frame())-pose)<=4
        finally:
            key(SPACE,0)

    def clear(frame,key):
        key(RUN,1)
        try:
            h["expect"](frame,review,"real exit through Room 801's portal",7)
        finally:
            key(RUN,0)

    def solo_prompt(im):
        # This line is ivory only while the real grounded Solo resolver
        # reports an eligible action; out-of-reach / wait copy is teal.
        return h["count"](im,(1014,111,1219,134),LIGHT)

    def solo_target(im):
        return bytes(min(p[:3])>96 for p in h["pixels"](im.crop((835,107,889,135))))

    def solo_depart(frame,key,ready,start,label):
        before=solo_target(ready)
        assert deck_x(ready)==start and solo_prompt(ready)>26 and any(before)
        way=1 if start==255 else -1
        moving=press_until(frame,key,SOLO_CALL,
                           lambda im: (x:=deck_x(im)) is not None and (x-start)*way>7 and solo_target(im)!=before,
                           f"fresh mapped U really retargets and departs from the {label}")
        save(ready,f"dispatch-solo-{label}-call-ready.png")
        save(moving,f"dispatch-solo-{label}-call-moving.png")
        print(f"PASS Solo {label}: grounded call prompt {solo_prompt(ready)}px; actual mapped U "
              f"changes target and moves ferry x{start} -> {deck_x(moving)}.",flush=True)

    def call_and_board(frame,key,tap,mode,already_near=False):
        if mode=="solo":
            on_pad=lambda im:(x:=actor(im)) is not None and 174<=x<=216 and solo_prompt(im)>26 and x
            # Brake earlier than the old x194 screen threshold. Release
            # RUN and observe the real planted pose before ever sending U.
            press_until(frame,key,RUN,on_pad,"runner reaches the grounded Solo call pad")
            _,pose=h["expect"](frame,on_pad,"actual call cue remains after releasing the runner key")
            time.sleep(.13)
            ready=frame()
            assert (settled:=on_pad(ready)) and abs(settled-pose)<=4,"runner drifted off the call pad"
            assert hearts(ready)==5 and not meter(ready)
            solo_depart(frame,key,ready,686,"bank")
        else:
            if not already_near:
                tap(ONE)
            walk(frame,key,194)
        wait_dock(frame,255,"arrives exactly at the near bank")
        hop(frame,key,310,True)

    def arrive_and_clear(frame,key,tap,mode,label):
        closed=gate_bars(frame())
        assert closed>26,"Room 801 has not shown the actual closed gate before departure"
        if mode=="duo":
            tap(TWO)
        else:
            aboard,_=h["expect"](frame,lambda im:deck_x(im)==255 and solo_prompt(im)>26 and
                                 (x:=actor(im,511,549,262,374)) is not None and 277<=x<=350,
                                 "stopped cabin and grounded next-dock cue")
            solo_depart(frame,key,aboard,255,"cabin")
        # A rounded near-dock hull is not an arrival. Stay aboard until the
        # native interlock really removes its bars, then leave the ferry.
        opened,_=h["expect"](frame,lambda im:deck_x(im)==686 and gate_bars(im)<closed*.28,
                             "actual far arrival with passenger unlocks the physical gate",7)
        opened_bars=gate_bars(opened)
        save(opened,f"dispatch-{label}-interlock-open.png")
        print(f"PASS {label}: actual far dock x=686 and physical gate opens "
              f"(bar ink {closed} -> {opened_bars}) before stepping off.",flush=True)
        hop(frame,key,865,False)
        clear(frame,key)

    with window(g,game,env,scratch,profile,allow_profile=True) as (_,key,tap,_resize,grab):
        frame=lambda:grab((0,0,1280,720))
        try:
            open_chapter(key,tap)
            h["expect"](frame,picker,"Ctrl+Shift+F4 opens Dispatch Docks")
            press_until(frame,key,F7,lambda im:focused(im,85,236),"actual Duo mode is focused")
            tap(TAB)
            wait_dock(frame,686,"fresh real Duo practice starts at far dock")
            assert hearts(frame())==0 and files(profile)==before
            logpoint="neutral and keypad"
            start=actor(frame())
            assert start is not None
            tap(ord("d"))  # not the persisted mapped right
            time.sleep(.12)
            assert abs(actor(frame())-start)<=4
            tap(KP_ONE)
            time.sleep(.25)
            wait_dock(frame,686,"keypad 1 is not the dispatcher bank",.5)

            logpoint="simultaneous dual keyboard banks and lowest edge"
            start=actor(frame())
            assert start is not None
            batch,finish=batch_key(g,env)
            try:
                batch((RUN,1),(ONE,1),(TWO,1))
                h["expect"](frame,lambda im:(x:=actor(im)) is not None and x>start+28 and
                            (d:=deck_x(im)) is not None and d<664,
                            "mapped runner moved right while lowest operator edge moved ferry left",1.4)
                batch((RUN,0))
                parked=wait_dock(frame,255,"held dual edges never enqueue a second trip")
                time.sleep(.38)
                wait_dock(frame,255,"both held edges have been consumed",.45)
                save(parked,"dispatch-two-banks-near.png")
            finally:
                batch((RUN,0),(ONE,0),(TWO,0))
                finish()
            time.sleep(.10)
            logpoint="deliberate real mid-travel retarget"
            # With no runner key held, dispatch B, then make a fresh A
            # request once the ferry is visibly travelling at full speed.
            tap(TWO)
            _,turn_at=h["expect"](frame,lambda im:(x:=deck_x(im)) is not None and 359<=x<=395 and x,
                                 "see the actual deck travelling toward B",4)
            points=[turn_at]
            key(ONE,1)
            try:
                end=time.monotonic()+.52
                while time.monotonic()<end:
                    if (x:=deck_x(frame())) is not None:
                        points.append(x)
                    time.sleep(.014)
            finally:
                key(ONE,0)
            peak=max(points)
            assert len(points)>=6 and 6<=peak-turn_at<=30 and points[-1]<peak-7,points
            assert max(abs(a-b) for a,b in zip(points,points[1:]))<40,points
            wait_dock(frame,255,"real retarget brakes, turns and arrives at A")
            print(f"PASS actual in-flight retarget: x {turn_at} -> {peak} -> {points[-1]} "
                  "(continued old direction before reversing; no position jump).",flush=True)
            tap(TWO)
            wait_dock(frame,686,"a fresh operator-only request restores the far-bank setup")
            logpoint="command held through actual rewind"
            key(RUN,1)
            try:
                dead,_=h["expect"](frame,meter,"uncalled far ferry leaves a real lethal gap",5)
            finally:
                key(RUN,0)
            save(dead,"dispatch-neutral-fall.png")
            key(ONE,1)
            try:
                h["expect"](frame,lambda im:not meter(im),"actual automatic rewind ends")
                time.sleep(.68)
                wait_dock(frame,686,"held calls never restart on the return",.45)
            finally:
                key(ONE,0)
            time.sleep(.08)

            logpoint="strictly sequential accessible handoff after rewind"
            initial=actor(frame())
            assert initial is not None
            tap(ONE)  # presses/releases the dispatcher only; runner is idle
            wait_dock(frame,255,"fresh operator-only key works after full release")
            time.sleep(.65)
            assert abs(actor(frame())-initial)<=4
            wait_dock(frame,255,"operator can stop and wait before the runner takes over",.45)
            call_and_board(frame,key,tap,"duo",True)

            logpoint="pause release and a fresh call"
            paused=lambda im: ink(im,(42,34,212,62),149)>75 and ink(im,(699,151,973,182),149)==0
            press_until(frame,key,ord("p"),paused,"actual Pause before holding 2")
            key(TWO,1)
            try:
                time.sleep(.25)
                press_until(frame,key,ord("p"),lambda im:not paused(im) and ink(im,(699,151,973,182),149)>24,
                            "actual running HUD returns while 2 is held")
                time.sleep(.72)
                wait_dock(frame,255,"held paused edge did not launch after resume",.45)
            finally:
                key(TWO,0)
            time.sleep(.11)
            arrive_and_clear(frame,key,tap,"duo","duo-practice")
            assert files(profile)==before,"practice completion touched the profile"
            press_until(frame,key,ENTER,picker,"Duo practice returns to choice")
            press_until(frame,key,DOWN,lambda im:focused(im,493,261),"Room 802 is actually selected")
            tap(ENTER)
            assert focused(frame(),493,261),"practice unlocked the next official room"
            press_until(frame,key,UP,lambda im:focused(im,493,159),"Room 801 is reselected")

            logpoint="normal Duo progress only"
            tap(ENTER)
            wait_dock(frame,686,"fresh normal Duo 801")
            assert hearts(frame())==5 and files(profile)==before
            call_and_board(frame,key,tap,"duo")
            arrive_and_clear(frame,key,tap,"duo","duo-normal")
            only_duo=files(profile)
            progress(before,only_duo,("duo",))
            press_until(frame,key,ENTER,picker,"normal clear returns to picker")
            press_until(frame,key,F7,lambda im:focused(im,85,159),"actual Solo mode is focused")
            press_until(frame,key,DOWN,lambda im:focused(im,493,261),"Solo Room 802 is actually selected")
            tap(ENTER)
            assert focused(frame(),493,261),"Duo clear silently unlocked Solo room 802"
            press_until(frame,key,UP,lambda im:focused(im,493,159),"Solo Room 801 is reselected")
            tap(ENTER)

            logpoint="normal Solo progress uses a different key namespace"
            wait_dock(frame,686,"fresh Solo 801 on the identical board")
            tap(ONE)
            time.sleep(.22)
            wait_dock(frame,686,"operator keys cannot activate Solo",.5)
            call_and_board(frame,key,tap,"solo")
            arrive_and_clear(frame,key,tap,"solo","solo-normal")
            both=files(profile)
            progress(before,both,("duo","solo"))
            assert all(both[p]==raw for p,raw in only_duo.items())
        except AssertionError:
            failing=frame()
            save(failing,"dispatch-acceptance-unexpected.png")
            print("Private GUI stage:",logpoint,"deck x:",deck_x(failing),"runner x:",actor(failing),
                  "gate bar ink:",gate_bars(failing),flush=True)
            raise
    assert files(profile)==both
    print("PASS native dispatch: same X11 window and both physical banks; no keypad/D impersonation; "
          "1+2 chooses 1; strictly sequential handoff after rewind; held through pause/rewind ignored until fresh release; "
          "practice writes neither scope, real Duo/Solo clear writes only its own marker.",flush=True)

    conflict=scratch/"dispatch-conflict-profile"
    configured_profile(conflict,fx,conflict=True)
    original=files(conflict)
    with window(g,game,env,scratch,conflict,allow_profile=True) as (_,key,tap,_resize,grab):
        frame=lambda:grab((0,0,1280,720))
        open_chapter(key,tap)
        h["expect"](frame,picker,"conflict profile opens same deck")
        tap(F7)
        warn,_=h["expect"](frame,lambda im:picker(im) and h["count"](im,(126,363,436,389),LIGHT)>40,
                          "actual conflict label for mapped runner Jump on operator 2")
        tap(ENTER)
        time.sleep(.38)
        assert picker(frame()) and deck_x(frame()) is None,"conflicting Duo start was accepted"
        save(warn,"dispatch-real-conflict.png")
        tap(F7)
        tap(ENTER)
        wait_dock(frame,686,"same mapped profile still starts Solo normally")
    assert files(conflict)==original,"conflict or Solo launch remapped the saved binding"
    print("PASS real mapped runner/dispatcher conflict refuses Duo without rewriting bindings; Solo remains playable.",flush=True)


def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("--game",type=Path,required=True)
    p.add_argument("--xvfb",default="Xvfb")
    p.add_argument("--artifacts",type=Path)
    a=p.parse_args()
    game=a.game.resolve(strict=True)
    if a.artifacts:
        a.artifacts=a.artifacts.resolve()
        a.artifacts.mkdir(parents=True,exist_ok=True)
    here=Path(__file__).resolve().parent
    front=here/"verify_frontend.py"
    run=runpy.run_path(str(front))["main"]
    g=run.__globals__
    h=runpy.run_path(str(here/"verify_cable_frontend.py"))
    fx=runpy.run_path(str(here/"verify_lien_khu_frontend.py"))["fnv32"]
    window=runpy.run_path(str(here/"verify_perf_round_five.py"))["game_window"]
    def suite(_game,env,scratch,_unused,*_flags):
        exercise(g,h,window,game,env,scratch,fx,a.artifacts)
    g["run_input"]=suite
    sys.argv=[str(front),"--game",str(game),"--xvfb",a.xvfb]
    run()


if __name__=="__main__":
    main()
