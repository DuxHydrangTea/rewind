#!/usr/bin/env python3
"""Normal private X11: opt-in, two real failures, honest cue, explicit practice, exact return."""
import argparse
from pathlib import Path
import runpy
import struct
import sys
import time

CTRL, SHIFT, F4, ENTER, TAB, BACK = 0xFFE3, 0xFFE1, 0xFFC1, 0xFF0D, 0xFF09, 0xFF08
D, MAPPED_PRACTICE, MAPPED_BACK = map(ord,"dub")
LIGHT = (246,245,220)
CARD = (15,26,39)


def files(profile):
    return {p.relative_to(profile):p.read_bytes() for p in profile.rglob("*") if p.is_file()}


def remapped_profile(profile,fnv):
    # Native V4 wire: ordinary navigation/runner controls, no legacy
    # aliases, but Practice is U and Back is B for the opted-in run.
    keys=[65,68,32,69,340,80,257,85,66,72,82]
    a=fnv(struct.pack("<I11H11BBB",0x52570101,*keys,4,2,7,8,11,15,6,5,13,9,16,24,40)+b"\0")
    b=fnv(struct.pack("<I",0x52570201)+a+bytes((0,0,0,2)))
    c=fnv(struct.pack("<I",0x52570301)+b+bytes((60,100,1,0)))
    (profile/"interface-v4.bin").write_bytes(fnv(struct.pack("<I",0x52570401)+c+bytes((100,0,0,0))))


def exercise(g,h,window,ferry,fnv,game,env,scratch,out):
    profile=scratch/"coach-controls-profile"
    profile.mkdir()
    (profile/"canary.bin").write_bytes(b"private LAN22 acceptance fixture")
    before=files(profile)
    env=env|{"HOME":str(scratch/"no-home"),"XDG_DATA_HOME":str(scratch/"no-data")}
    count=h["count"]
    deck_x,lives,meter=[ferry[n] for n in ("deck_x","hearts","meter")]
    save=lambda im,n: im.save(out/f"coach-{n}.png") if out is not None else None
    # In the ferry chapter the nonmodal panel is 108 px lower, below
    # the real Current/Target berth HUD. Its title and paper must both match.
    cue=lambda im: im.getpixel((486,225))[:3]==CARD and count(im,(493,227,960,258),LIGHT)>95
    target_mask=lambda im: bytes(min(c[:3])>96 for c in h["pixels"](im.crop((835,107,974,137))))
    practice=lambda im: count(im,(800,121,1202,151),LIGHT)>95 and count(im,(1021,170,1190,195),LIGHT)>65 and lives(im)==0
    badge=lambda im: count(im,(880,540,1012,562),LIGHT)
    actor=lambda im: ferry["actor"](im,520,577,36,465)
    # The Turn pad at y552 is gold, like the scarf; exclude that strip.
    drill_actor=lambda im: ferry["actor"](im,516,547,36,465)

    def observe(frame,condition,label,timeout=4):
        try:
            return h["expect"](frame,condition,label,timeout)
        except AssertionError:
            im=frame()
            save(im,"unexpected")
            print(f"Coach diagnostic: {label}; deck={deck_x(im)}, actor={actor(im)}, "
                  f"lives={lives(im)}, bar={meter(im)}, cue={cue(im)}, practice={practice(im)}.",flush=True)
            raise

    def press(frame,key,c,condition,label,timeout=4):
        key(c,1)
        try:
            return observe(frame,condition,label,timeout)[0]
        finally:
            key(c,0)
            time.sleep(.11)

    def launch(frame,key,tap):
        ferry["open_chapter"](key,tap)
        observe(frame,lambda im: im.getpixel((17,201))[:3]==(17,27,40) and
                    count(im,(72,62,930,117),LIGHT)>140,"native Dispatch room picker")
        press(frame,key,ENTER,lambda im: deck_x(im)==686 and lives(im)==5 and actor(im) is not None,
              "normal-life Room 801 with ferry at far dock")
        time.sleep(.10)

    def fall(frame,key,remaining,expected_cue,out_name):
        key(D,1)
        try:
            first,_=observe(frame,lambda im:meter(im) and lives(im)==remaining,
                               "ordinary void fall starts automatic rewind",5)
        finally:
            key(D,0)
        assert not cue(first),"coach appeared on the death frame"
        save(first,out_name+"-rewind")
        count_frames=1
        stop=time.monotonic()+2
        while time.monotonic()<stop:
            im=frame()
            if meter(im):
                assert lives(im)==remaining and not cue(im),"coach appeared during the actual rewind"
                count_frames+=1
            else:
                break
            time.sleep(.015)
        assert count_frames>=3,("not enough real rewind frames",count_frames)
        restored,_=observe(frame,lambda im:not meter(im) and lives(im)==remaining and
                               deck_x(im)==686 and actor(im) is not None and actor(im)<150 and
                               cue(im)==expected_cue,"real restored run, exact expected advice visibility")
        if not expected_cue:
            time.sleep(.2)
            assert not cue(frame()),"a delayed unwarranted coach offer appeared"
        save(restored,out_name+"-restored")
        print(f"PASS {out_name}: {count_frames} real rewind frames without coaching, then "
              f"{remaining} lives with offer={expected_cue}.",flush=True)
        return restored

    # No start-up coaching, and two genuine failures cannot accidentally
    # collect/show coaching before the opt-in. Restart on the same disposable
    # profile to prove that no persistent setting or private trace was written.
    with window(g,game,env,scratch,profile,allow_profile=True) as (_,key,tap,_resize,grab):
        frame=lambda:grab((0,0,1280,720))
        assert not cue(frame())
        launch(frame,key,tap)
        fall(frame,key,4,False,"disabled-first")
        fall(frame,key,3,False,"disabled-second")
    assert files(profile)==before,"disabled chapter runs wrote unexpected data"
    remapped_profile(profile,fnv)
    before=files(profile)

    with window(g,game,env,scratch,profile,allow_profile=True) as (_,key,tap,_resize,grab):
        frame=lambda:grab((0,0,1280,720))
        off=frame()
        key(CTRL,1)
        key(SHIFT,1)
        try:
            on=press(frame,key,ord("y"),lambda im:badge(im)>badge(off)+24,"explicit native coach opt-in")
        finally:
            key(SHIFT,0)
            key(CTRL,0)
        save(on,"hub-opt-in")
        launch(frame,key,tap)
        no_offer=fall(frame,key,4,False,"enabled-first")
        coached=fall(frame,key,3,True,"enabled-second")
        berth=target_mask(no_offer)
        assert sum(berth)>60 and target_mask(coached)==berth,"coach card hid or changed the live target berth"
        live_x=actor(coached)
        time.sleep(.21)
        assert cue(frame()) and not practice(frame()),"the offer auto-launched practice"

        tap(TAB)
        time.sleep(.15)
        assert cue(frame()) and not practice(frame()),"unmapped Tab entered the practice copy"
        # Hold the real mapped Practice key across the transition. It is
        # one request, not repeated entry or a leaked runner action.
        key(MAPPED_PRACTICE,1)
        try:
            fork,_=observe(frame,practice,"user-selected official practice copy")
            save(fork,"explicit-practice")
            x0=drill_actor(fork)
            assert x0 is not None and deck_x(fork) is None
            time.sleep(.23)
            held=frame()
            assert practice(held) and abs(drill_actor(held)-x0)<=4
        finally:
            key(MAPPED_PRACTICE,0)
        time.sleep(.14)
        tap(BACK)
        time.sleep(.15)
        assert practice(frame()),"unmapped Backspace returned from the practice copy"

        # Move in the real drill, then press Back while D is still down.
        # The prior expedition must remain frozen until release/rearm.
        key(D,1)
        try:
            observe(frame,lambda im: practice(im) and (x:=drill_actor(im)) is not None and x>x0+20,
                        "fresh native D moves the actual practice avatar")
            returned=press(frame,key,MAPPED_BACK,lambda im:not practice(im) and lives(im)==3 and
                           deck_x(im)==686 and (x:=actor(im)) is not None and abs(x-live_x)<=3,
                           "explicit Back returns to the exact previous world")
            save(returned,"still-held-return")
            for _ in range(6):
                im=frame()
                assert abs(actor(im)-live_x)<=3 and deck_x(im)==686 and lives(im)==3 and not cue(im), \
                    "held practice key leaked into the real run"
                time.sleep(.04)
        finally:
            key(D,0)
        time.sleep(.16)
        press(frame,key,D,lambda im:(x:=actor(im)) is not None and x>live_x+12 and lives(im)==3,
              "a fresh runner edge still works after release")
    assert files(profile)==before,"opt-in, genuine fall coaching, or official practice wrote player files"
    print("PASS native coach: mapped U/B work, old Tab/Backspace inert; held input isolated, real runner and parked ferry "
          "restored, live input rearmed, private profile byte-identical.",flush=True)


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
        exercise(g,h,window,ferry,fnv,game,env,scratch,a.artifacts)
    g["run_input"]=suite
    sys.argv=[str(front),"--game",str(game),"--xvfb",a.xvfb]
    run()


if __name__=="__main__":
    main()
