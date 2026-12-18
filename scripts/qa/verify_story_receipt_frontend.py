#!/usr/bin/env python3
"""LAN23 real native Story portal, graceful close, receipt and cold resume on private X11."""
import argparse
import ctypes as C
from pathlib import Path
import runpy
import stat
import struct
import sys
import time

CTRL, F3, ENTER, SPACE = 0xFFE3, 0xFFC0, 0xFF0D, 0x20
D, E = ord("d"), ord("e")
PAPER, LIGHT, GOLD = (17,27,43), (246,245,220), (255,199,103)
REL = Path("story-boundaries/chapter-01.receipt")


def inventory(profile):
    def scan(directory):
        for path in directory.iterdir():
            s=path.lstat()
            kind=stat.S_IFMT(s.st_mode)
            if kind==stat.S_IFDIR:
                content=None
            elif kind==stat.S_IFLNK:
                content=path.readlink()
            elif kind==stat.S_IFREG:
                content=path.read_bytes()
            else:
                raise AssertionError(f"unexpected private test entry: {path.name}")
            yield path.relative_to(profile),(s.st_mode,s.st_nlink,s.st_mtime_ns,content)
            if kind==stat.S_IFDIR:
                yield from scan(path)
    return dict(scan(profile))


def fnv64(raw):
    value=0xcbf29ce484222325
    for b in raw:
        value=((value^b)*0x100000001b3)&0xffffffffffffffff
    return value


def receipt(profile):
    p=profile/REL
    s=p.lstat()
    wire=p.read_bytes()
    assert stat.S_ISREG(s.st_mode) and s.st_nlink==1 and stat.S_IMODE(s.st_mode)==0o600
    assert len(wire)==24 and wire[:8]==b"RSR1\x01\x01\x00\x00" and struct.unpack("<QQ",wire[8:])==(1,fnv64(wire[:16]))
    return wire


class Client_Data(C.Union):
    _fields_=[("b",C.c_char*20),("s",C.c_short*10),("l",C.c_long*5)]


class Client_Message(C.Structure):
    _fields_=[("type",C.c_int),("serial",C.c_ulong),("send_event",C.c_int),("display",C.c_void_p),
              ("window",C.c_ulong),("message_type",C.c_ulong),("format",C.c_int),("data",Client_Data)]


class Event(C.Union):
    _fields_=[("client",Client_Message),("pad",C.c_long*24)]


def close_window(g,env,process):
    # Actual WM_PROTOCOLS/WM_DELETE_WINDOW delivered to the private
    # Raylib window; don't kill the process to simulate this boundary.
    d,x,_=g["connect"](env["DISPLAY"])
    window=C.c_ulong()
    focus=C.c_int()
    try:
        x.XGetInputFocus.argtypes=[C.c_void_p,C.POINTER(C.c_ulong),C.POINTER(C.c_int)]
        x.XGetInputFocus(d,C.byref(window),C.byref(focus))
        assert window.value>1 and process.poll() is None
        x.XInternAtom.argtypes=[C.c_void_p,C.c_char_p,C.c_int]
        x.XInternAtom.restype=C.c_ulong
        protocols=x.XInternAtom(d,b"WM_PROTOCOLS",0)
        delete=x.XInternAtom(d,b"WM_DELETE_WINDOW",0)
        event=Event()
        event.client=Client_Message(type=33,display=d,window=window.value,message_type=protocols,format=32)
        event.client.data.l[0]=delete
        x.XSendEvent.argtypes=[C.c_void_p,C.c_ulong,C.c_int,C.c_long,C.POINTER(Event)]
        assert x.XSendEvent(d,window.value,0,0,C.byref(event))
        x.XFlush(d)
        assert process.wait(timeout=5)==0,"existing app did not close cleanly via the normal window protocol"
    finally:
        x.XCloseDisplay(d)


def exercise(g,h,window,legacy,game,env,scratch,out):
    env=env|{"HOME":str(scratch/"no-home"),"XDG_DATA_HOME":str(scratch/"no-data")}
    profile=scratch/"story-progress-private-profile"
    profile.mkdir(mode=0o700)
    (profile/"engine-canary").write_bytes(b"unrelated save must not change")
    previous=inventory(profile)
    chapter={}
    poll=legacy["poll"]
    panel=lambda grab: grab((113,158,114,159)).getpixel((0,0))[:3]==PAPER
    whole=lambda grab: grab((0,0,1280,720))
    save=lambda im,name: im.save(out/f"story-receipt-{name}.png") if out is not None else None
    title=lambda im: bytes(p[:3] in (LIGHT,(113,238,220)) for p in h["pixels"](im.crop((77,34,389,63))))
    lives=lambda im: sum(im.getpixel((1093+k*30,39))[:3]==GOLD for k in range(5))

    def open_story(key,tap):
        key(CTRL,1)
        try:
            tap(F3)
        finally:
            key(CTRL,0)

    def verify_pre_ack(name,im):
        assert inventory(profile)==previous,f"{name} wrote a receipt before the exit acknowledgement"
        if name=="physical-radio":
            chapter[1]=title(im)
        elif name=="first-real-portal":
            save(im,"real-exit-before-ack")

    with window(g,game,env,scratch,profile) as (process,key,tap,_resize,grab):
        legacy["journey"](key,tap,grab,None,stop_at_portal=True,check=verify_pre_ack)
        assert panel(grab) and sum(chapter[1])>100
        time.sleep(.22)
        assert inventory(profile)==previous
        close_window(g,env,process)
    assert inventory(profile)==previous,"quit before exit dialogue acknowledgement wrote progress"
    print("PASS actual Room 1 portal, contact and one echo/rewind cannot earn a receipt; graceful window close wrote nothing.",flush=True)

    def verify_ack(name,im):
        if name!="next-room-live":
            verify_pre_ack(name,im)
            return
        after=inventory(profile)
        assert set(after)-set(previous)=={REL.parent,REL} and all(after[p]==v for p,v in previous.items())
        assert receipt(profile)
        assert title(im)!=chapter[1] and lives(im)==5
        chapter[2]=title(im)
        save(im,"completed-exit-fresh-next")

    with window(g,game,env,scratch,profile) as (process,key,tap,_resize,grab):
        legacy["journey"](key,tap,grab,None,check=verify_ack)
        close_window(g,env,process)
    earned=inventory(profile)
    accepted=receipt(profile)
    print("PASS second real Room 1 route + complete exit dialogue writes only bounded 24-byte RSR1 credit.",flush=True)

    def resume(grab,key,tap):
        open_story(key,tap)
        fresh,_=h["expect"](lambda:whole(grab),lambda im:title(im)==chapter[2] and lives(im)==5 and not panel(grab),
                             "fresh Room 2 from the verified same-profile boundary")
        spawn=legacy["actor"](grab,(39,485,130,575))
        assert spawn is not None and spawn[0]<120,"cold resume restored a historical instead of a fresh actor"
        tap(E)
        assert not panel(grab),"Room 2 opened remote audio without an actual contact"
        return fresh

    with window(g,game,env,scratch,profile) as (process,key,tap,_resize,grab):
        fresh=resume(grab,key,tap)
        save(fresh,"cold-room-2")
        # The foreground has to cross the real higher bank to reach the
        # unused Room 2 primary intercom, not the optional left note.
        key(D,1)
        try:
            def approach():
                xy=legacy["actor"](grab,(136,491,244,573))
                return xy if xy is not None and xy[0]>=197 else None
            poll(approach,"real Room 2 runner reached jumping approach")
            key(SPACE,1)
            try:
                contact=lambda: sum(p[:3]==LIGHT for p in h["pixels"](grab((372,413,649,437))))>100
                poll(lambda: True if contact() else None,"real Room 2 jump lands and contact becomes available")
            finally:
                key(SPACE,0)
        finally:
            key(D,0)
        time.sleep(.10)
        tap(E)
        poll(lambda: True if panel(grab) else None,"cold Room 2 required greeting is unused and opens physically")
        save(whole(grab),"cold-unused-contact")
        assert inventory(profile)==earned,"merely opening next chapter's contact changed the receipt"
        close_window(g,env,process)
    assert inventory(profile)==earned
    print("PASS cold same-profile start restores Room 2 fresh, five lives, and a still-unused physical contact; no further writes.",flush=True)

    def starts_unearned(folder,name,allow=True):
        frozen=inventory(folder)
        with window(g,game,env,scratch,folder,allow_profile=allow) as (process,key,tap,_resize,grab):
            open_story(key,tap)
            im,_=h["expect"](lambda:whole(grab),lambda im: title(im)==chapter[1] and lives(im)==5 and panel(grab),
                              f"{name} starts unearned at real Room 1, not the credited Room 2")
            save(im,name)
            close_window(g,env,process)
        assert inventory(folder)==frozen,f"{name} unexpectedly repaired or modified the input files"

    other=scratch/"story-different-profile"
    other.mkdir(mode=0o700)
    starts_unearned(other,"different-profile")
    starts_unearned(profile,"explicit-storage-disabled",allow=False)

    for name in ("truncated","future-wire","linked-leaf","missing-first"):
        folder=scratch/f"story-{name}"
        folder.mkdir(mode=0o700)
        leaf=folder/REL
        leaf.parent.mkdir(mode=0o700)
        if name=="truncated":
            leaf.write_bytes(accepted[:-1])
        elif name=="future-wire":
            front=accepted[:4]+bytes((accepted[4]+1,))+accepted[5:16]
            leaf.write_bytes(front+struct.pack("<Q",fnv64(front)))
        elif name=="linked-leaf":
            leaf.symlink_to(profile/REL)
        starts_unearned(folder,name)
        assert inventory(profile)==earned,"invalid/link case modified the valid source profile"
    print("PASS different, disabled, missing, truncated, future and linked profiles cannot masquerade as earned; all bytes preserved.",flush=True)


def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("--game",type=Path,required=True)
    p.add_argument("--xvfb",default="Xvfb")
    p.add_argument("--artifacts",type=Path)
    a=p.parse_args()
    game=a.game.resolve(strict=True)
    if a.artifacts is not None:
        a.artifacts=a.artifacts.resolve()
        a.artifacts.mkdir(parents=True,exist_ok=True)
    here=Path(__file__).resolve().parent
    front=here/"verify_frontend.py"
    run=runpy.run_path(str(front))["main"]
    g=run.__globals__
    h=runpy.run_path(str(here/"verify_cable_frontend.py"))
    legacy=runpy.run_path(str(here/"story_route"/"window.py"))
    window=runpy.run_path(str(here/"verify_perf_round_five.py"))["game_window"]
    def suite(_game,env,scratch,_unused,*_flags):
        exercise(g,h,window,legacy,game,env,scratch,a.artifacts)
    g["run_input"]=suite
    sys.argv=[str(front),"--game",str(game),"--xvfb",a.xvfb]
    run()


if __name__=="__main__":
    main()
