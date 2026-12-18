#!/usr/bin/env python3
"""Native Dispatch chapter ferry art and bilingual routing readback on private X11."""
import argparse
import ctypes as C
from pathlib import Path
import runpy
import sys
import struct
import time

LIGHT = (246, 245, 220)
PAPER = (17, 27, 40)



def fits(mix, im, bounds, threshold=149):
    return bytes(min(c[:3]) > threshold for c in mix['ink_points'](im.crop(mix['box'](*bounds, *im.size))))


def world_x(mix, img, xl, xr, yt, yb, min_luma=0):
    w, hi = img.size
    x0, y0, x1, y1 = mix['box'](xl, yt, xr, yb, w, hi)
    im = img.load()
    xs = sorted(x for x in range(x0, x1) for y in range(y0, y1) if (min(im[x,y][:3])>=min_luma if min_luma else im[x,y][:3]==LIGHT))
    if len(xs) < 6: return 0
    return (xs[len(xs)//2]-mix['point'](0, 0, w, hi)[0])/min(w/1280, hi/720)


def ferry_x(mix, img):
    # Use the two ends of the y=550 lip, not an ink centroid biased by the
    # rider covering part of it. At 800px the lip is resampled, not exact ivory.
    w, hi = img.size
    x0, y0, x1, y1 = mix['box'](244, 549, 812, 554, w, hi)
    q = min(w/1280, hi/720)
    pix = img.load()
    xs = [x for x in range(x0, x1) if any(min(pix[x,y][:3])>120 for y in range(y0,y1))]
    if len(xs)<8 or not 93*q < xs[-1]-xs[0] < 126*q: return 0
    return ((xs[0]+xs[-1])/2-mix['point'](0,0,w,hi)[0])/q


def actor(mix, im, on_deck=False):
    return world_x(mix, im, 265, 374, 503, 526) if on_deck else world_x(mix, im, 100, 227, 533, 552)


def focus_roundtrip(g, env, key, h, frame, paused, ferry_center, resize, grab):
    d, x, _ = g['connect'](env['DISPLAY'])
    try:
        x.XGetInputFocus.argtypes = [C.c_void_p, C.POINTER(C.c_ulong), C.POINTER(C.c_int)]
        x.XDefaultRootWindow.argtypes = [C.c_void_p]
        x.XDefaultRootWindow.restype = C.c_ulong
        before, kind = C.c_ulong(), C.c_int()
        x.XGetInputFocus(d, C.byref(before), C.byref(kind))
        assert before.value > 1
        x.XSetInputFocus(d, x.XDefaultRootWindow(d), 1, 0)
        x.XFlush(d)
        h['expect'](frame, paused, 'lost focus shows a native Dispatcher pause status')
        key(ord('2'), 1)
        try:
            x.XSetInputFocus(d, before.value, 1, 0)
            x.XFlush(d)
            # Deliberately attempt resume before neutral. It must still be
            # blocked; a real fresh edge is tested separately after release.
            key(ord('p'), 1)
            try:
                time.sleep(.20)
                held_frame=frame()
                assert paused(held_frame), 'resume fired before dispatcher input went neutral'
                assert ferry_center(held_frame) < 321, 'refocused with held digit retargeted the parked ship'
            finally: key(ord('p'), 0)
        finally: key(ord('2'), 0)
        # Both synthetic edges are dispatched on another X11 connection.
        # Observe the actual release, then keep a neutral period so the
        # game's frame poll can rearm before the caller sends fresh P.
        x.XQueryKeymap.argtypes = [C.c_void_p, C.c_void_p]
        state = C.create_string_buffer(32)
        def released(im):
            x.XQueryKeymap(d, state)
            return paused(im) and not any(state.raw)
        original,_=h['expect'](frame, released, 'X11 reports all keys released while the game remains paused')
        w, hi = original.size
        # A real Pause framebuffer at a new letterbox and at the restored
        # size proves that the game's frame poll ran with all inputs up.
        resize(w-64,hi)
        h['expect'](lambda:grab((0,0,w-64,hi)), lambda im:released(im) and 309<ferry_center(im)<321,
                    'native resized Pause has been painted with the keys up')
        resize(w,hi)
        h['expect'](frame, lambda im:released(im) and 309<ferry_center(im)<321,
                    'native restored Pause remains docked with the keys up')
    finally: x.XCloseDisplay(d)


def test(g, h, mix, window, fx, game, env, scratch, out, english):
    lang = 'en' if english else 'vi'
    profile = scratch / f'dispatch-{lang}'
    if english: fx['profile'](profile, fx['fnv'])
    inventory = lambda: {p.relative_to(profile):p.read_bytes() for p in profile.rglob('*') if p.is_file()}
    before = inventory()
    pos, box, held, png = [mix[k] for k in ('point','box','held','png')]
    w, hi = (800, 600) if english else (960, 680)
    env = env | {'HOME':str(scratch/'empty-home'), 'XDG_DATA_HOME':str(scratch/'empty-data')}
    with window(g, game, env, scratch, profile, allow_profile=english) as (_, key, tap, resize, grab):
        resize(w, hi)
        frame = lambda: grab((0, 0, w, hi))
        h['expect'](frame, lambda im: im.getpixel((w//2, 13))[:3] == (0, 0, 0), 'actual resized window letterbox')
        click = lambda x, y: h['click_at'](g, env, *pos(x, y, w, hi))
        deck = lambda im: im.getpixel(pos(17, 201, w, hi))[:3] == PAPER and                          h['count'](im, box(70, 62, 930, 115, w, hi), LIGHT) > 100
        upper_role = lambda im: fits(mix, im, (86, 163, 113, 216))
        lower_role = lambda im: fits(mix, im, (86, 242, 113, 288))
        role_ink = lambda im: fits(mix, im, (990, 81, 1220, 153))
        status = lambda im: fits(mix, im, (699, 151, 973, 182))
        current = lambda im: fits(mix, im, (835, 77, 974, 107))
        target = lambda im: fits(mix, im, (835, 107, 974, 137), 99)  # gold target blue=103, ivory/gray still reads
        cen = lambda im: ferry_x(mix, im)
        gate_bars = lambda im: sum(fits(mix,im,(1078,349,1094,478),115))
        paused = lambda im: sum(fits(mix, im, (42, 34, 212, 62))) > 75 and not any(status(im))
        click(646, 551)
        baseline, _ = h['expect'](frame, deck, 'new dispatcher chapter opens from its disjoint Hub card')
        png(baseline, out, f'dispatch-{lang}-{w}-deck', english)
        if english:
            tap(0xffc4)  # F7 toggles live mode independent of other Hub shortcuts
        else: click(305, 261)
        duo_cover, _ = h['expect'](frame, lambda im: deck(im) and lower_role(im) != lower_role(baseline),
                                  'Duo gets its own focused role and control tips')
        png(duo_cover, out, f'dispatch-{lang}-{w}-duo-deck', english)
        click(306, 186)
        h['expect'](frame, lambda im: deck(im) and upper_role(im) == upper_role(baseline), 'Solo is separate from Dispatcher')
        click(802, 185)
        parked, _ = h['expect'](frame, lambda im: not deck(im) and 737<cen(im)<754 and sum(status(im))>24,
                               'actual initial parked deck and current/target dock B')
        png(parked, out, f'dispatch-{lang}-{w}-parked', english)
        bars_closed = gate_bars(parked)
        assert bars_closed > 26, 'the real room 801 gate must show visible closed bars'
        floor = max(mix['ink_points'](parked.convert('L').crop(box(690, 549, 798, 554, w, hi))))
        tower = parked.convert('L').getpixel(pos(533, 109, w, hi))
        assert floor > tower+85, (floor,tower)
        idle_role = role_ink(parked)
        parked_current, parked_target = current(parked), target(parked)
        key_d = ord('d')
        pad = held(h, frame, key, key_d, lambda im: 182<actor(mix,im)<213 and role_ink(im)!=idle_role,
                   'walk to actual left call pad; mapped Solo call appears')
        png(pad, out, f'dispatch-{lang}-{w}-solo-call', english)
        if english:
            tap(ord('e'))
            assert target(frame()) == parked_target, 'old unbound E commanded a ferry'
        call = ord('u' if english else 'e')
        moving = held(h, frame, key, call,
                      lambda im: 619<cen(im)<733 and current(im)!=parked_current and target(im)!=parked_target,
                      'real Solo call updates target A while no current dock is reported')
        assert status(moving)!=status(parked)
        png(moving, out, f'dispatch-{lang}-{w}-moving', english)
        docked, _ = h['expect'](frame, lambda im: 309<cen(im)<321 and current(im)!=current(moving) and status(im)!=status(parked),
                               'native ferry finally docks at A with distinct settled signal',timeout=7)
        png(docked, out, f'dispatch-{lang}-{w}-settled', english)
        # Board by real movement and jump, then wait with boots on the same deck.
        held(h, frame, key, key_d, lambda im: 204 < actor(mix,im) < 224, 'walk to the actual launch spot')
        key(0x20,1)
        try:
            # The dock sign at x314/y448 is not an airborne player. Use a
            # brief real movement chord, then prove the feet and context.
            key(key_d,1)
            try: time.sleep(.34)
            finally: key(key_d,0)
            aboard, _ = h['expect'](frame, lambda im: 280<actor(mix,im,on_deck=True)<356 and
                                    sum(fits(mix, im, (280, 542, 360, 550)))>5 and
                                    role_ink(im)!=role_ink(docked),
                                    'actual landing on the ferry; planted stance and next Solo dock', timeout=3)
        finally: key(0x20,0)
        # Settle visually before measuring the moving stance: the first
        # bright boots can be the last frame of the descent at fractional DPI.
        time.sleep(.16)
        aboard=frame()
        png(aboard, out, f'dispatch-{lang}-{w}-aboard', english)
        current_on, target_on = current(aboard), target(aboard)
        under_way = held(h, frame, key, call,
                         lambda im: 337<cen(im)<370 and current(im)!=current_on and target(im)!=target_on,
                         'call B from the real deck with actual current still separated')
        png(under_way, out, f'dispatch-{lang}-{w}-riding', english)
        cx=cen(under_way)
        # At fractional window sizes bilinear ink is not the exact palette
        # triplet. Look for a bright torso in the actual deck-relative box.
        runner=world_x(mix,under_way,cx-39,cx+39,501,540,158)
        assert abs(runner-cx)<37, (runner,cx)
        assert gate_bars(under_way) >= bars_closed*0.8, 'gate looked open before real arrival'
        open_gate, _ = h['expect'](frame, lambda im: 737<cen(im)<754 and current(im)==parked_current and gate_bars(im)<bars_closed*0.28,
                                   'interlock clears only after the real supported A-to-B arrival',timeout=7)
        png(open_gate,out,f'dispatch-{lang}-{w}-interlock-open',english)
        held(h, frame, key, ord('p'), paused, 'native Pause in the Ferry session')
        held(h, frame, key, 0xff08, deck, 'Back from ferry Pause returns to its picker')
        click(305, 262)
        h['expect'](frame, lambda im: deck(im) and lower_role(im)!=lower_role(baseline), 'choose real Duo mode')
        click(803, 186)
        duo, _ = h['expect'](frame, lambda im: 737<cen(im)<754 and role_ink(im)!=idle_role, 'Duo role readback shows separate Runner and Dispatcher')
        png(duo, out, f'dispatch-{lang}-{w}-duo', english)
        held(h, frame, key, ord('1'), lambda im: 619<cen(im)<733 and target(im)!=target(duo), 'actual Dispatcher digit 1 commands A')
        h['expect'](frame, lambda im: 309<cen(im)<321, 'Duo reaches the requested dock', timeout=7)
        if english:
            focus_roundtrip(g, env, key, h, frame, paused, cen, resize, grab)
            resumed = held(h, frame, key, ord('p'), lambda im: not paused(im) and sum(status(im))>30, 'deliberate focus resume after release')
            assert cen(resumed)<321, 'the held operator key was replayed after refocus'
            # Pause recovery separately rearms the dispatcher; use the real
            # live warning region, not a same-frame P release/2 press.
            h['expect'](frame, lambda im: not paused(im) and 309<cen(im)<321 and
                        sum(fits(mix,im,(994,156,1216,185)))<7,
                        'live Dispatcher release warning clears before fresh input')
            held(h, frame, key, ord('2'), lambda im: 329<cen(im)<380, 'a fresh operator key resumes a real new route')
    assert inventory() == before, 'the graphical readback run before portal wrote to a profile'
    print(f'PASS LAN21 {lang} {w}: independent roles, live calls and parked/travelling/docked/riding, closed/open interlock, no writes.', flush=True)


def test_binding_conflict(g, h, mix, window, fx, game, env, scratch, out):
    profile=scratch/'dispatch-key-conflict'
    fx['profile'](profile,fx['fnv'])
    interface=profile/'interface-v4.bin'
    data=bytearray(interface.read_bytes())
    assert len(data)==80
    struct.pack_into('<H', data, 20, 49)  # v1 Jump key at nested byte 20 -> Raylib ONE
    for start,end in ((12,56),(8,64),(4,72),(0,80)):
        data[start:end]=fx['fnv'](data[start:end-4])
    interface.write_bytes(data)
    with window(g,game,env,scratch,profile) as (_,key,_,_,grab):
        frame=lambda:grab((0,0,1280,720))
        held=mix['held']
        isdeck=lambda im:im.getpixel((17,201))[:3]==PAPER
        call_warning=lambda im:sum(fits(mix,im,(103,366,120,383)))
        h['click_at'](g,env,646,551)
        h['expect'](frame,isdeck,'enter with an actual persisted conflict fixture')
        h['click_at'](g,env,306,264)
        warning,_=h['expect'](frame,lambda im:call_warning(im)>8 and sum(fits(mix,im,(101,388,418,407),99))>80,
                              'glyph, exact conflict and F1 solution appear when choosing Duo')
        mix['png'](warning,out,'dispatch-remapped-jump-conflict',True)
        h['click_at'](g,env,803,186)
        assert isdeck(frame()),'Duo accepted an occupied physical operator key'
        assert interface.read_bytes()==data,'read-only conflict UI rewrote the actual binding fixture'
        h['click_at'](g,env,305,184)
        h['click_at'](g,env,803,186)
        h['expect'](frame,lambda im:737<ferry_x(mix,im)<754, 'Solo remains usable with the conflicting key map')
        held(h,frame,key,ord('p'),lambda im:sum(fits(mix,im,(42,34,212,62)))>75,'Pause the intact Solo entry')
        held(h,frame,key,0xff08,isdeck,'return from Solo to repair Duo binding')
        h['click_at'](g,env,306,264)
        h['expect'](frame,lambda im:isdeck(im) and call_warning(im)>8,'choose conflicted Duo again')
        settings=lambda im: h['count'](im,(179,59,453,97),LIGHT)>130 and not isdeck(im)
        held(h,frame,key,0xffbe,settings,'follow visible F1 remedy into real settings')
        teal=(113,238,220)
        for idx in (1,2):
            y=132+idx*22
            held(h,frame,key,0xff54,lambda im:h['count'](im,(185,y,506,y+22),teal)>20,
                 f'choose runner key row {idx} in actual settings')
            time.sleep(.12)  # separate same-key edges by an observed release frame
        before_footer=fits(mix,frame(),(184,647,945,673),99)
        held(h,frame,key,0xff0d,lambda im:fits(mix,im,(184,647,945,673),99)!=before_footer,
             'Enter opens the native key capture for Jump')
        held(h,frame,key,0x20,lambda im:struct.unpack_from('<H',interface.read_bytes(),20)[0]==32,
             'replace only the disposable conflicting Jump binding with Space')
        fixed=held(h,frame,key,0xffbe,lambda im:isdeck(im) and call_warning(im)<8,
                   'F1 returns to Duo with the conflict cleared')
        mix['png'](fixed,out,'dispatch-remapped-jump-resolved',True)
        h['click_at'](g,env,803,186)
        h['expect'](frame,lambda im:737<ferry_x(mix,im)<754,'Duo can now start')
        held(h,frame,key,ord('1'),lambda im:619<ferry_x(mix,im)<733,'the repaired physical 1 really dispatches')
    assert struct.unpack_from('<H',interface.read_bytes(),20)[0]==32
    print('PASS LAN21 real remap conflict: 1 blocked only Duo, visible F1 repair frees it and actual 1 moves ferry.',flush=True)


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('--game', type=Path, required=True)
    p.add_argument('--xvfb', default='Xvfb')
    p.add_argument('--artifacts', type=Path)
    a = p.parse_args()
    game = a.game.resolve(strict=True)
    if a.artifacts: a.artifacts.mkdir(parents=True, exist_ok=True)
    here = Path(__file__).resolve().parent
    front = here / 'verify_frontend.py'
    run = runpy.run_path(str(front))['main']
    g = run.__globals__
    h = runpy.run_path(str(here / 'verify_cable_frontend.py'))
    mix = runpy.run_path(str(here / 'verify_momentum_frontend.py'))
    window = runpy.run_path(str(here / 'verify_perf_round_five.py'))['game_window']
    fx = dict(profile=runpy.run_path(str(here / 'verify_echo_links_frontend.py'))['v4_profile'],
              fnv=runpy.run_path(str(here / 'verify_lien_khu_frontend.py'))['fnv32'])
    def suite(_game, env, scratch, _unused, *flags):
        d, x, _ = g['connect'](env['DISPLAY'])
        try:
            for english in (False, True): test(g, h, mix, window, fx, game, env, scratch, a.artifacts, english)
            test_binding_conflict(g, h, mix, window, fx, game, env, scratch, a.artifacts)
        finally: x.XCloseDisplay(d)
    g['run_input'] = suite
    sys.argv = [str(front), '--game', str(game), '--xvfb', a.xvfb]
    run()


if __name__ == '__main__': main()
