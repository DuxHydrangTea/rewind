#!/usr/bin/env python3
"""Normal Momentum picker -> clear 701 -> two visible automatic rewinds, private X11."""
import argparse
from pathlib import Path
import re
import runpy
import struct
import sys
import time

GOLD, TEAL, LIGHT = (255, 199, 103), (113, 238, 220), (246, 245, 220)
DECK = (12, 22, 34)
CTRL, SHIFT, F5, ENTER, BACK = 0xFFE3, 0xFFE1, 0xFFC2, 0xFF0D, 0xFF08
TAB, UP, DOWN = 0xFF09, 0xFF52, 0xFF54
RIGHT = ord("d")


def lives(im):
    return sum(im.getpixel((1093 + i*30, 39))[:3] == GOLD for i in range(5))


def bar(im):
    # The native rewind meter is the gold/teal line on the bottom card.
    return im.getpixel((412, 667))[:3] in (GOLD, TEAL)


def actor(im):
    # Same visible bright coat and gold belt predicate as Campaign, over
    # the extra room's deeper ledge and full falling/retracing corridor.
    data = im.load()
    area = im.crop((28, 448, 691, 703))
    get_pixels = getattr(area, "get_flattened_data", area.getdata)
    spots = []
    for i, c in enumerate(get_pixels()):
        if c[:3] != GOLD:
            continue
        x, y = 28+i%663, 448+i//663
        if data[x, y+6][:3] == LIGHT:
            spots.append((x,y))
    if len(spots) < 15:
        return None
    return tuple(sorted(s[k] for s in spots)[len(spots)//2] for k in (0,1))


def files(profile):
    return {p.relative_to(profile):p.read_bytes() for p in profile.rglob("*") if p.is_file()}


def exercise(g,h,window,game,env,scratch,artifacts):
    profile = scratch/"momentum-private-profile"
    profile.mkdir()
    (profile/"canary.bin").write_bytes(b"disposable momentum GUI acceptance profile")
    before = files(profile)
    env = env | {"HOME":str(scratch/"empty-home"), "XDG_DATA_HOME":str(scratch/"empty-data")}
    picker = lambda im: im.getpixel((17,201))[:3]==DECK and h["count"](im,(72,62,875,117),LIGHT)>140
    review = lambda im: h["count"](im,(510,531,770,562),LIGHT)>400 and \
                        h["count"](im,(510,567,770,596),TEAL)>150
    save = lambda im,name: im.save(artifacts/name) if artifacts is not None else None
    room_two = lambda im: not picker(im) and lives(im)==5 and (
        h["count"](im,(490,588,660,600),DECK)<200 and
        h["count"](im,(210,588,448,600),DECK)>550 and
        h["count"](im,(702,588,842,600),DECK)>350
    )

    def chord(key,tap):
        key(CTRL,1)
        key(SHIFT,1)
        try:
            tap(F5)
        finally:
            key(SHIFT,0)
            key(CTRL,0)

    def run_to_review(key,frame):
        key(RIGHT,1)
        try:
            try:
                h["expect"](frame,review,"finish room 701 by walking to the real portal",timeout=10)
            except AssertionError:
                im=frame()
                save(im,"momentum-review-unexpected.png")
                print("Review detector counts:",
                      h["count"](im,(510,531,770,562),LIGHT),
                      h["count"](im,(510,567,770,596),TEAL),
                      "lives",lives(im),"bar",bar(im),flush=True)
                raise
        finally:
            key(RIGHT,0)

    with window(g,game,env,scratch,profile,allow_profile=True) as (_,key,tap,_resize,grab):
        frame = lambda: grab((0,0,1280,720))
        chord(key,tap)
        h["expect"](frame,picker,"real mapped Ctrl+Shift+F5 Momentum room menu")

        tap(TAB)
        h["expect"](frame,lambda im:not picker(im) and lives(im)==0,"actual unlimited practice entry")
        run_to_review(key,frame)
        assert files(profile)==before,"practice completion wrote progress despite isolation"
        tap(ENTER)
        h["expect"](frame,picker,"practice returns to room picker")
        tap(DOWN)
        tap(ENTER)
        assert picker(frame()),"practice unexpectedly unlocked real room 702"
        tap(UP)
        tap(ENTER)
        h["expect"](frame,lambda im:not picker(im) and lives(im)==5,"real normal-life Vạch Hãm entry")
        assert files(profile)==before, "opening and playing never writes chapter progress"
        run_to_review(key,frame)
        after_clear = files(profile)
        assert all(after_clear.get(p)==raw for p,raw in before.items())
        scope = set(after_clear)-set(before)
        assert len(scope)==1,scope
        (leaf,)=scope
        assert re.fullmatch(r"xuong-quan-tinh/progress-v1-[0-9a-f]{16}/room-701\.clear",str(leaf)),leaf
        marker=after_clear[leaf]
        assert len(marker)==24 and marker[:4]==b"RMC1" and struct.unpack_from("<I",marker,4)[0]==701
        tap(ENTER)
        h["expect"](frame,picker,"room 702 now available after normal clear")
        tap(ENTER)
        h["expect"](frame,room_two,"actual fresh room 702 and its rendered gap")
        time.sleep(.15)

        for expected in (4,3):
            key(RIGHT,1)
            try:
                first,_ = h["expect"](frame,lambda im:bar(im) and lives(im)==expected,
                    f"unassisted real edge fall with {expected} lives",timeout=7)
            finally:
                key(RIGHT,0)
            save(first,f"momentum-true-rewind-{expected}-start.png")
            visible = []
            end = time.monotonic()+1.5
            while time.monotonic()<end:
                im=frame()
                pose=actor(im)
                if bar(im) and lives(im)==expected and pose is not None and pose[1]>=542:
                    visible.append(pose)
                elif visible and not bar(im):
                    break
                time.sleep(.015)
            assert len(visible)>=4,("rewinding actor not sampled sufficiently",expected,visible)
            assert max(p[0] for p in visible)-min(p[0] for p in visible)>180,visible
            assert visible[0][0]-visible[-1][0]>=150,visible
            assert len(set(p[0] for p in visible))>=4,visible
            returned,_=h["expect"](frame,lambda im:not bar(im) and lives(im)==expected and
                (actor(im) or (999,))[0]<140,"ordinary return to the dry ledge")
            save(returned,f"momentum-true-rewind-{expected}-return.png")
            print(f"PASS Momentum room 702: {expected} lives, {len(visible)} native avatar frames, "
                  f"x {visible[0][0]} -> {visible[-1][0]}, no skip or reset.",flush=True)
        tap(ord("p"))
        tap(BACK)
        h["expect"](frame,picker,"ordinary pause Back returns to Momentum rooms")
        tap(BACK)
        h["expect"](frame,lambda im:not picker(im),"leave chapter with no effect on Hub")
    assert files(profile)==after_clear,"rewind or return wrote outside the exact accepted room clearance"
    with window(g,game,env,scratch,profile,allow_profile=True) as (_,key,tap,_resize,grab):
        frame = lambda: grab((0,0,1280,720))
        chord(key,tap)
        h["expect"](frame,picker,"fresh process restores the private chapter scope")
        tap(DOWN)
        tap(ENTER)
        h["expect"](frame,room_two,"actual room 702 accessible after restart")
    assert files(profile)==after_clear,"reading the restored chapter wrote user data"
    print("PASS private Momentum GUI: practice leaves 702 locked; one normal 701 clear persists; "
          "both deaths and cold reopen leave profile unchanged.",flush=True)


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("--game",type=Path,required=True)
    p.add_argument("--xvfb",default="Xvfb")
    p.add_argument("--artifacts",type=Path)
    args=p.parse_args()
    game=args.game.resolve(strict=True)
    if args.artifacts is not None:
        args.artifacts=args.artifacts.resolve()
        args.artifacts.mkdir(parents=True,exist_ok=True)
    here=Path(__file__).resolve().parent
    front=here/"verify_frontend.py"
    runner=runpy.run_path(str(front))["main"]
    g=runner.__globals__
    h=runpy.run_path(str(here/"verify_cable_frontend.py"))
    window=runpy.run_path(str(here/"verify_perf_round_five.py"))["game_window"]
    def suite(_game,env,scratch,_artifacts,*_flags):
        exercise(g,h,window,game,env,scratch,args.artifacts)
    g["run_input"]=suite
    sys.argv=[str(front),"--game",str(game),"--xvfb",args.xvfb]
    runner()


if __name__=="__main__":
    main()
