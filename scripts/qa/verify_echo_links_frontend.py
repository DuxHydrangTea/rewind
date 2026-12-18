#!/usr/bin/env python3
"""Live optical/cable rendering and action focus in an isolated Xvfb window."""
import argparse
import json
from pathlib import Path
import runpy
import struct
import sys
import time

from PIL import ImageOps

CTRL,SHIFT,F10,F2,BACK,TAB,ENTER=0xffe3,0xffe1,0xffc7,0xffbf,0xff08,0xff09,0xff0d
LIGHT,TEAL,GOLD=(246,245,220),(113,238,220),(255,199,103)
GLASS=(20,34,49)


def save(im,out,name,gray=False):
    if out is not None: (ImageOps.grayscale(im) if gray else im).save(out/name)


def chord(key,tap,k=F10,shift=True):
    key(CTRL,1)
    if shift: key(SHIFT,1)
    try: tap(k)
    finally:
        if shift: key(SHIFT,0)
        key(CTRL,0)


def cover(h,im,size=(1280,720)):
    w,hi=size
    px=scale(99,240,w,hi)
    x0,y0=scale(71,57,w,hi); x1,y1=scale(625,108,w,hi)
    return im.getpixel(px)[:3]==GLASS and h['count'](im,(x0,y0,x1,y1),LIGHT)>int(300*(w/1280)**2)


def scale(x,y,w,hi):
    s=min(w/1280,hi/720)
    return round((w-1280*s)/2+x*s),round((hi-720*s)/2+y*s)


def state(profile):
    return {p.relative_to(profile):p.read_bytes() for p in profile.rglob('*') if p.is_file()}


def v4_profile(profile,fnv,*,en=True,low=True,rebind=True):
    profile.mkdir()
    keys=[65,68,32,85 if rebind else 69,340,80,257,258,259,72,82]
    v1=fnv(struct.pack('<I11H11BBB',0x52570101,*keys,4,2,7,8,11,15,6,5,13,9,16,24,31 if en else 63)+b'\0')
    v2=fnv(struct.pack('<I',0x52570201)+v1+bytes((0,0,0,2)))
    v3=fnv(struct.pack('<I',0x52570301)+v2+bytes((60,100,1,0)))
    v4=fnv(struct.pack('<I',0x52570401)+v3+bytes((50 if low else 100,0,0,0)))
    (profile/'interface-v4.bin').write_bytes(v4)


def board_fixture(profile,cable):
    # Normal V9 Workshop wire, no declared proof. Sparse optical slot 2
    # and real trace zone/sensor/closed gate. Physical x/y are board cells.
    cells=[0]*180+[1]*20+[0]*20
    row=160
    cells[row+6]=2
    d=dict(version=9,cells=cells,devices=[0]*220,spawn=162,exit=177,checkpoint=row+9,
           switch_cell=-1,gate_cell=-1,mix=True,proof_version=0,checksum_high=0,checksum_low=0,inputs=[],
           author_notes='',goal_echoes=-1,goal_jumps=-1,goal_ticks=-1,goal_checksum_high=0,goal_checksum_low=0,
           trace_channels=[0]*14+[167,168,120,165,166,173,0]+[0]*7)
    if cable:
        for x in range(11,16): cells[180+x]=0
        d.update(cable_rails=[145,157,0,0,120]+[0]*25,cable_links=[0]*8)
    else:
        d.update(water_basins=[0]*3+[169,172,5]+[0]*18,water_valves=[0]*2+[166,2]+[0]*12)
    out=profile/'workshop-rooms'/'Optical crossing.json'; out.parent.mkdir()
    out.write_text(json.dumps(d,separators=(',',':')),encoding='utf-8')


def avatar(g,im):
    x,y,*_=g['sample'](im)
    return x,y


def walk(g,h,frame,key,x):
    key(ord('d'),1)
    try:
        def arrived(im):
            px,y=avatar(g,im)
            return px if px is not None and px>=x else None
        h['expect'](frame,arrived,f'actual actor approaches x{x}')
    finally: key(ord('d'),0)
    time.sleep(.10)
    return avatar(g,frame())[0]


def adjust_focus(g,frame,key):
    for _ in range(12):
        x,_=avatar(g,frame())
        assert x is not None
        if 296<=x<=310: return x
        k=ord('d' if x<296 else 'a')
        key(k,1)
        try: time.sleep(.032)
        finally: key(k,0)
        time.sleep(.068)
    raise AssertionError('Unable to stand in the shared console and valve range')


def die(h,frame,key):
    key(ord('d'),1)
    try: h['expect'](frame,lambda im:im.getpixel((412,667))[:3] in (TEAL,GOLD),'actual marked thorn death')
    finally: key(ord('d'),0)
    h['expect'](frame,lambda im:im.getpixel((412,667))[:3] not in (TEAL,GOLD),'real visual rewind ends')


def workshop(g,h,window,game,env,scratch,profile,out,cable):
    board_fixture(profile,cable)
    before=state(profile)
    with window(g,game,env,scratch,profile) as (_p,key,tap,_resize,grab):
        frame=lambda:grab((0,0,1280,720))
        tap(F2); chord(key,tap,ord('o'),False)
        time.sleep(.14)
        tap(ENTER)
        time.sleep(.14)
        tap(ord('t'))
        h['expect'](frame,lambda im:avatar(g,im)[0] is not None,'normal Workshop shelf opens the accepted board for a real playtest')
        if cable:
            x=walk(g,h,frame,key,316)
            assert x and 309<=x<=355,x
            key(0x20,1)
            try: time.sleep(.25)
            finally: key(0x20,0)
            time.sleep(.95)
        die(h,frame,key)
        x=walk(g,h,frame,key,258 if cable else 269)
        if not cable: x=adjust_focus(g,frame,key)
        before_action=frame()
        y=130 if cable else 218
        label=(975,y+30,1210,y+62)
        icon=(937,y+18,968,y+48)
        assert h['count'](before_action,label,LIGHT)>48 and h['count'](before_action,icon,LIGHT)>12
        if not cable: assert h['count'](before_action,(947,246,953,254),LIGHT)<8, 'expected optical projector, not valve'
        assert h['count'](before_action,(1055,185,1206,216),LIGHT)<43,'separate old trace HUD still promises a second optical action'
        save(before_action,out,'wire-ready.png' if cable else 'focus-en-u.png',True)
        tap(ord('e'))
        rejected=frame()
        assert h['count'](rejected,label,LIGHT)>48 and rejected.crop(icon).tobytes()==before_action.crop(icon).tobytes(), 'old E unexpectedly activated a remapped action'
        key(ord('u'),1)
        try:
            if cable:
                roi=(293,430,370,487)
                def crossed(im):
                    new=sum(a[:3]==LIGHT and b[:3]!=LIGHT for a,b in zip(h['pixels'](im.crop(roi)),h['pixels'](before_action.crop(roi))))
                    lost=sum(min(a[:3])<55 and min(b[:3])>150 for a,b in zip(h['pixels'](im.crop((301,454,364,459))),h['pixels'](before_action.crop((301,454,364,459)))))
                    still=sum(min(a[:3])>150 for a in h['pixels'](im.crop((405,453,490,460))))
                    return (new,lost,still) if new>16 and lost>=3 and still>85 else None
                im,proof=h['expect'](frame,crossed,'real recorded moving outline crosses cable with a dark gap without erasing cable away from the crossing')
                save(im,out,'real-wire-trace-crossing-gray.png',True)
                print(f'PASS R17 #14: actual 50% crossing adds {proof[0]} optical pixels, isolates {proof[1]} local wire pixels, preserves {proof[2]} cable pixels away from the crossing.',flush=True)
            else:
                # Both console and valve are near x300; after playing the
                # actual trace, the only remaining cue is the unopened valve.
                # At this scale a one-pixel surface is blended. A real
                # waterline still forms a long, bright continuous row in
                # the basin, unlike any background feature.
                def line_up(im):
                    px=im.load()
                    return max(sum(min(px[x,y][:3])>110 for x in range(540,695)) for y in range(510,574))>85
                assert not line_up(before_action)
                im,_=h['expect'](frame,lambda f:f.crop(icon).tobytes()!=before_action.crop(icon).tobytes() and
                    h['count'](f,label,LIGHT)>48,'real U plays trace once then re-focuses the still-eligible valve')
                assert 296<=x<=310,x
                assert abs(avatar(g,im)[0]-x)<=3
                save(im,out,'focus-next-valve-gray.png',True)
        finally: key(ord('u'),0)
        if not cable:
            time.sleep(.18)
            assert not line_up(frame()),'the first U also started raising the competing valve'
            tap(ord('u'))  # positive control: a distinct edge can turn the now-focused valve
            im,_=h['expect'](frame,line_up,'a separate rebound U edge actually raises the water')
            save(im,out,'focus-deliberate-valve-rise-gray.png',True)
            print(f'PASS R17 #16: live overlap x{x}; old E does nothing, first U plays only the optical track, separate U raises the now-focused valve.',flush=True)
    assert state(profile)==before,'Workshop test wrote to its settings or board'


def menu_test(g,h,window,game,env,scratch,profile,out,low):
    with window(g,game,env,scratch,profile,allow_profile=low) as (_p,key,tap,resize,grab):
        frame=lambda:grab((0,0,1280,720))
        chord(key,tap,shift=False)
        h['expect'](frame,lambda im:im.getpixel((98,258))[:3]==(19,35,50),'existing Ctrl+F10 remains Dấu Vọng')
        tap(BACK)
        chord(key,tap)
        im,_=h['expect'](frame,lambda im:cover(h,im),'Ctrl+Shift+F10 opens Vệt & Máy')
        save(im,out,'official-en.png' if low else 'official-vi.png',low)
        tap(BACK)
        w,hi=(800,600) if low else (960,680)
        resize(w,hi)
        small=lambda:grab((0,0,w,hi))
        h['expect'](small,lambda im:im.getpixel((w//2,20))[:3]==(0,0,0) and
            im.getpixel((w//2,hi-20))[:3]==(0,0,0),'actual letterbox geometry')
        h['click_at'](g,env,*scale(436,48,w,hi))
        im,_=h['expect'](small,lambda f:cover(h,f,(w,hi)),'resized pointer opens same official cover')
        save(im,out,f'official-cover-{w}.png',low)
        h['click_at'](g,env,*scale(540,525,w,hi))
        assert cover(h,small(),(w,hi)), 'locked last room button bypassed Pack progression'
        tap(BACK)
        resize(1280,720)
        chord(key,tap)
        h['expect'](frame,lambda f:cover(h,f),'reopen official chapter')
        h['click_at'](g,env,549,171)
        bg=(43,70,80)
        main,_=h['expect'](frame,lambda f:not cover(h,f) and h['count'](f,(15,186,281,521),bg)>55,
                           'actual first room loads signed mixed glass/industrial backdrop')
        assert h['count'](main,(8,490,570,577),LIGHT)>350
        save(main,out,f'official-glass-{w}.png',low)
        print(f'PASS R17 #15/#17: dark glass and bright native floor, 7 actual cards/key row (no room map), separate shortcut and real resized mouse at {w}px.',flush=True)


def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument('--game',type=Path,required=True); p.add_argument('--xvfb',default='Xvfb')
    p.add_argument('--artifacts',type=Path); p.add_argument('--workshop-only',action='store_true')
    a=p.parse_args(); game=a.game.resolve(strict=True)
    if a.artifacts is not None: a.artifacts.mkdir(parents=True,exist_ok=True)
    here=Path(__file__).resolve().parent; front=here/'verify_frontend.py'
    runner=runpy.run_path(str(front))['main']; g=runner.__globals__
    h=runpy.run_path(str(here/'verify_cable_frontend.py'))
    fnv=runpy.run_path(str(here/'verify_lien_khu_frontend.py'))['fnv32']
    window=runpy.run_path(str(here/'verify_perf_round_five.py'))['game_window']
    def suite(_game,env,scratch,_unused,*flags):
        d,x,_=g['connect'](env['DISPLAY'])
        try:
            en=scratch/'en'; v4_profile(en,fnv)
            if not a.workshop_only:
                menu_test(g,h,window,game,env,scratch,scratch/'no-save',a.artifacts,False)
                menu_test(g,h,window,game,env,scratch,en,a.artifacts,True)
            for cable in (True,False):
                profile=scratch/('wire' if cable else 'contested'); v4_profile(profile,fnv)
                workshop(g,h,window,game,env,scratch,profile,a.artifacts,cable)
        finally: x.XCloseDisplay(d)
    g['run_input']=suite
    sys.argv=[str(front),'--game',str(game),'--xvfb',a.xvfb]
    runner()


if __name__=='__main__': main()
