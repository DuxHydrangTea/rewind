#!/usr/bin/env python3
"""Same native X11 window: dry-run keyboard bank observation, not a hardware diagnosis."""
import argparse
import ctypes as C
from pathlib import Path
import runpy
import struct
import sys
import time

F1, F7, F8 = 0xFFBE, 0xFFC4, 0xFFC5
BACK, DOWN, ENTER, SPACE = 0xFF08, 0xFF54, 0xFF0D, 32
LIGHT, TEAL, GOLD = (246,245,220), (113,238,220), (255,199,103)
PAPER = (17,27,40)
ONE, TWO, THREE, KP_ONE = ord("1"), ord("2"), ord("3"), 0xFFB1
LEFT, RIGHT, JUMP = ord("a"), ord("d"), SPACE


def bindings(profile,fnv,remapped):
    profile.mkdir(mode=0o700)
    (profile/"private-canary").write_bytes(b"dispatch desk private fixture")
    if not remapped:
        return
    # Actual V4 interface scope: no aliases, L moves right, X jumps, other defaults unchanged.
    keys=[65,76,88,69,340,80,257,258,259,72,82]
    a=fnv(struct.pack("<I11H11BBB",0x52570101,*keys,4,2,7,8,11,15,6,5,13,9,16,24,40)+b"\0")
    b=fnv(struct.pack("<I",0x52570201)+a+bytes((0,0,0,2)))
    c=fnv(struct.pack("<I",0x52570301)+b+bytes((60,100,1,0)))
    (profile/"interface-v4.bin").write_bytes(fnv(struct.pack("<I",0x52570401)+c+bytes((100,0,0,0))))


def inventory(profile):
    return {p.relative_to(profile): (p.stat().st_mtime_ns,p.read_bytes() if p.is_file() else None)
            for p in (profile,*profile.rglob("*"))}


def focus_and_keys(g,env):
    d,x,_key=g["connect"](env["DISPLAY"])
    xt=C.CDLL("libXtst.so.6")
    xt.XTestFakeKeyEvent.argtypes=[C.c_void_p,C.c_uint,C.c_int,C.c_ulong]
    xt.XTestFakeMotionEvent.argtypes=[C.c_void_p,C.c_int,C.c_int,C.c_int,C.c_ulong]
    x.XGetInputFocus.argtypes=[C.c_void_p,C.POINTER(C.c_ulong),C.POINTER(C.c_int)]
    x.XDefaultRootWindow.argtypes=[C.c_void_p]
    x.XDefaultRootWindow.restype=C.c_ulong
    x.XQueryKeymap.argtypes=[C.c_void_p,C.c_void_p]
    x.XSync.argtypes=[C.c_void_p,C.c_int]
    win,kind=C.c_ulong(),C.c_int()
    x.XGetInputFocus(d,C.byref(win),C.byref(kind))
    root=x.XDefaultRootWindow(d)
    assert win.value>1 and win.value!=root
    def move_focus(window):
        x.XSetInputFocus(d,window,1,0)
        x.XSync(d,0)
        value=C.c_ulong()
        x.XGetInputFocus(d,C.byref(value),C.byref(kind))
        assert value.value==window
    def batch(*changes):
        for symbol,down in changes:
            code=x.XKeysymToKeycode(d,symbol)
            assert code and xt.XTestFakeKeyEvent(d,code,down,0)
        x.XSync(d,0)  # One flush of both banks on this private X server, not a rollover test.
    def mouse(x_at,y_at):
        assert xt.XTestFakeMotionEvent(d,-1,x_at,y_at,0)
        x.XSync(d,0)
    def neutral():
        state=C.create_string_buffer(32)
        x.XQueryKeymap(d,state)
        return not any(state.raw)
    return batch,mouse,neutral,lambda:move_focus(root),lambda:move_focus(win.value),lambda:x.XCloseDisplay(d)


def installed(g,h,ferry,env,key,tap,resize,grab,remapped,out):
    del resize
    frame=lambda:grab((0,0,1280,720))
    count=h["count"]
    label="remapped" if remapped else "stock"
    button_x=1090
    run,jump=(ord("l"),ord("x")) if remapped else (RIGHT,JUMP)
    dock=THREE if remapped else TWO
    selected_y=261 if remapped else 159
    capture=lambda im,suffix: im.save(out/f"desk-{label}-{suffix}.png") if out is not None else None
    picker=lambda im:im.getpixel((17,201))[:3]==PAPER and count(im,(72,62,935,117),LIGHT)>140
    desk=lambda im:im.getpixel((19,212))[:3]==(12,20,30) and count(im,(76,55,665,102),LIGHT)>110
    def focused(im,x,y):
        return picker(im) and count(im,(x+5,y+5,x+21,y+8),LIGHT)>10
    chosen=lambda im: focused(im,85,236) and focused(im,493,selected_y)
    settings=lambda im:count(im,(181,56,538,96),LIGHT)>160 and not picker(im)

    def observe(predicate,note,timeout=3):
        try:
            return h["expect"](frame,predicate,note,timeout)[0]
        except AssertionError:
            capture(frame(),"unexpected")
            print(f"{label}: failed native state {note}",flush=True)
            raise

    def press(symbol,predicate,note):
        key(symbol,1)
        try:
            return observe(predicate,note)
        finally:
            key(symbol,0)
            time.sleep(.10)

    ferry["open_chapter"](key,tap)
    observe(lambda im: focused(im,85,159),"actual Solo picker")
    tap(F8)
    observe(lambda im: focused(im,85,159) and not desk(im),"F8 never opens Desk in Solo")
    press(F7,lambda im:focused(im,85,236),"native Duo focus after remappable choice")
    if remapped:
        press(DOWN,chosen,"select real room 802 with the third berth")
    else:
        observe(chosen,"room 801 with two berths")
    opened=press(F8,desk,"actual Desk opens from chosen Duo room")
    batch,mouse,neutral,blur,refocus,close=focus_and_keys(g,env)
    try:
        ready_box=(78,646,715,677)
        waiting=opened.crop(ready_box).tobytes()
        armed=observe(lambda im:desk(im) and neutral() and im.crop(ready_box).tobytes()!=waiting,
                      "actual Desk changes from release-required banner to ready")
        ready=armed.crop(ready_box).tobytes()
        rearm_button=(788,648,949,676)
        clear_caption=armed.crop(rearm_button).tobytes()
        last=lambda im: bytes(min(c[:3])>149 for c in h["pixels"](im.crop((654,322,1173,352))))
        not_yet=last(armed)
        assert sum(not_yet)>30,"the native initial Last accepted line must be visibly present"
        # This text/icon strip is item-local; no live pawn or hover region.
        def rows(im):
            return tuple(bytes(min(c[:3])>149 for c in h["pixels"](im.crop((952,y-13,978,y+13))))
                         for y in (470,525,580))
        none=rows(armed)
        assert all(any(mask) for mask in none),"Desk row oracle found no pending glyphs"
        def marks(im):
            return tuple(a!=b for a,b in zip(rows(im),none))
        def expect_marks(expected,why):
            return observe(lambda im:desk(im) and marks(im)==expected,why)
        def unlocked_frame():
            # Verify real X events are released, then observe the game's
            # non-action native hover turn on and off. These are render/input
            # polls with keys up, not simply a sleep or presumed release.
            observe(lambda im:desk(im) and neutral() and im.crop(ready_box).tobytes()==ready,
                    "all keys released in X11 and game readback rearmed")
            mouse(22,22)
            baseline=frame().crop((975,641,1199,684)).tobytes()
            mouse(button_x,662)
            observe(lambda im:desk(im) and im.crop((975,641,1199,684)).tobytes()!=baseline,"native Back hover rendered with neutral keys")
            mouse(22,22)
            observe(lambda im:desk(im) and neutral() and im.crop((975,641,1199,684)).tobytes()==baseline,"native neutral state repainted")
        def chord(pressed,expected,reason):
            batch(*[(p,1) for p in pressed])
            try:
                if expected==(False,False,False):
                    time.sleep(.20)
                im=expect_marks(expected,reason)
            finally:
                batch(*[(p,0) for p in pressed])
            unlocked_frame()
            return im

        unlocked_frame()
        if remapped:
            chord((RIGHT,ONE),(False,False,False),"old D cannot substitute for mapped L")
            chord((run,JUMP,dock),(False,False,False),"unmapped space cannot satisfy the third row")
            chord((run,jump,TWO),(False,False,False),"actual room 802 third row takes berth 3, not berth 2")
        else:
            tap(run)
            unlocked_frame()
            chord((ONE,),(False,False,False),"runner earlier and dispatcher later do not combine")
            batch((ONE,1))
            try:
                time.sleep(.16)
                batch((run,1))
                try:
                    time.sleep(.18)
                    expect_marks((False,False,False),"direction arriving after held operator has no fresh edge")
                finally:
                    batch((run,0))
            finally:
                batch((ONE,0))
            unlocked_frame()

        chord((run,KP_ONE),(False,False,False),"keypad 1 is never top-row 1")
        chosen_case=(run,jump,ONE,TWO) if not remapped else (run,jump,ONE,dock)
        only_first=chord(chosen_case,(True,False,False),"same-poll competing digit edges credit only lowest priority number")
        capture(only_first,"ordered-native-edges")
        chord((LEFT,TWO),(True,True,False),"actual same-window left runner + fresh dispatcher edge")
        all_seen=chord((run,jump,dock),(True,True,True),"actual same-window mapped right+jump + current berth edge")
        capture(all_seen,"all-observed")
        print(f"PASS {label}: separated/top-row/keypad and mapped same-poll edges, third berth {3 if remapped else 2}.",flush=True)

        h["click_at"](g,env,850,663)
        expect_marks((False,False,False),"actual Clear empties only the dry-run marks")
        mouse(22,22)
        unlocked_frame()
        def waiting_no_receipt(im):
            return (desk(im) and marks(im)==(False,False,False) and last(im)==not_yet and
                    im.crop(ready_box).tobytes() not in (ready,waiting) and
                    im.crop(rearm_button).tobytes()!=clear_caption)

        batch((run,1),(ONE,1))
        try:
            marked=expect_marks((True,False,False),"fresh valid observation after Clear")
            assert last(marked)!=not_yet,"the real accepted top-row edge must change its own readback"
            blur()
            observe(waiting_no_receipt,"actual focus loss wipes observations and Last accepted while its keys remain down")
            batch((run,0),(ONE,0))
            observe(lambda im:waiting_no_receipt(im) and neutral(),"actual X server sees release while blurred")
            batch((run,1),(ONE,1))
            time.sleep(.17)
            observe(waiting_no_receipt,"new unfocused presses are not sampled")
            refocus()
            assert not neutral(),"the private X server did not preserve held controls"
            # This interval includes real OS repeat but no explicit re-arm.
            # Both the separate dispatcher readback and chord marks stay empty.
            time.sleep(.60)
            inert=observe(waiting_no_receipt,"held refocus cannot fabricate Last accepted or an observed combo")
            assert not neutral()
            capture(inert,"held-refocus-no-combo")
        finally:
            batch((run,0),(ONE,0))

        observe(lambda im:waiting_no_receipt(im) and neutral(),"release alone cannot rearm the blurred Desk")
        batch((run,1),(ONE,1))
        try:
            time.sleep(.20)
            observe(waiting_no_receipt,"even a standalone fresh combo is ignored until explicit rearm")
        finally:
            batch((run,0),(ONE,0))
        observe(lambda im:waiting_no_receipt(im) and neutral(),"all actual X controls released before rearm button")
        h["click_at"](g,env,850,665)
        mouse(22,22)
        unlocked_frame()
        chord((run,ONE),(True,False,False),"fresh edge counts only after explicit rearm")
        assert last(frame())!=not_yet
        back=press(BACK,chosen,"mapped Back restores exact previous Duo picker and selected room")
        capture(back,"exact-return")
        press(F1,settings,"existing F1 Settings remains reachable")
        press(F1,chosen,"closing existing Settings restores exact prior picker again")
    finally:
        close()
    print(f"PASS {label}: Clear, blur/held/refocus without Last accepted, explicit rearm, exact picker and old Settings.",flush=True)


def run_cases(g,h,window,ferry,fnv,game,env,scratch,out):
    for remapped in (False,True):
        profile=scratch/("desk-remapped" if remapped else "desk-stock")
        bindings(profile,fnv,remapped)
        frozen=inventory(profile)
        with window(g,game,env,scratch,profile) as (_,key,tap,resize,grab):
            installed(g,h,ferry,env,key,tap,resize,grab,remapped,out)
        assert inventory(profile)==frozen,"the dry-run wrote user data"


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
    ferry=runpy.run_path(str(here/"verify_ferry_coop_controls_frontend.py"))
    window=runpy.run_path(str(here/"verify_perf_round_five.py"))["game_window"]
    fnv=runpy.run_path(str(here/"verify_lien_khu_frontend.py"))["fnv32"]
    def suite(_game,env,scratch,_unused,*_flags):
        private=env|{"HOME":str(scratch/"no-home"),"XDG_DATA_HOME":str(scratch/"no-data")}
        run_cases(g,h,window,ferry,fnv,game,private,scratch,a.artifacts)
    g["run_input"]=suite
    sys.argv=[str(front),"--game",str(game),"--xvfb",a.xvfb]
    run()


if __name__=="__main__":
    main()
