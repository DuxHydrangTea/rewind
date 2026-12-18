#!/usr/bin/env python3
"""Exercise the actual Dấu Vọng chapter, sensor and active gate on private Xvfb."""
import argparse
from pathlib import Path
import runpy
import struct
import sys
import time

from PIL import ImageOps

CTRL,F10,BACK,TAB=0xffe3,0xffc7,0xff08,0xff09
LIGHT,TEAL,TRACE=(246,245,220),(113,238,220),(213,222,250)


def artifact(im,out,name,gray=False):
    if out is not None:
        im.save(out/name)
        if gray: ImageOps.grayscale(im).save(out/f'{name[:-4]}-gray.png')


def chord(key,tap):
    key(CTRL,1)
    try: tap(F10)
    finally: key(CTRL,0)


def changes(h,a,b,box,col):
    return [(box[0]+i%(box[2]-box[0]),box[1]+i//(box[2]-box[0]))
            for i,(u,v) in enumerate(zip(h['pixels'](a.crop(box)),h['pixels'](b.crop(box))))
            if u[:3]==col and v[:3]!=col]


def snapshot(profile):
    return {p.relative_to(profile):p.read_bytes() for p in profile.rglob('*') if p.is_file()}


def standable_crest(h,im):
    # Default echo has two exact teal rows; high contrast uses ivory at
    # the same y. The adjacent stripe is alpha-blended, not exact LIGHT.
    return all(h['count'](im,(380,y,452,y+1),TEAL)+h['count'](im,(380,y,452,y+1),LIGHT)>=30
               for y in (532,533))


def cover(h,im):
    return (im.getpixel((98,258))[:3]==(19,35,50) and
            h['count'](im,(72,58,495,119),LIGHT)>470 and
            h['count'](im,(512,548,1140,586),LIGHT)>75)


def xform(x,y,w,hi):
    s=min(w/1280,hi/720)
    return round((w-s*1280)/2+x*s),round((hi-s*720)/2+y*s)


def clip(box,w,hi):
    return (*xform(*box[:2],w,hi),*xform(*box[2:],w,hi))


def english_low(profile,fixture):
    v2=fixture['english_contrast'](profile) # EN, no flashes, reduced motion, high contrast, silent
    fnv=fixture['fnv32']
    v3=fnv(struct.pack('<I',0x52570301)+v2+bytes((60,100,1,0)))
    v4=fnv(struct.pack('<I',0x52570401)+v3+bytes((50,0,0,0)))
    (profile/'interface-v4.bin').write_bytes(v4)


def qa(g,h,fixture,window,game,env,scratch,out,low):
    lang='en50' if low else 'vi100'
    profile=scratch/lang
    if low: english_low(profile,fixture)
    else: profile.mkdir()
    original=snapshot(profile)
    with window(g,game,env,scratch,profile) as (_p,key,tap,resize,grab):
        frame=lambda:grab((0,0,1280,720))
        hub=frame()
        assert h['count'](hub,(582,27,712,54),LIGHT)>45,'visible Dấu Vọng Hub link'
        chord(key,tap)
        menu,_=h['expect'](frame,lambda im:cover(h,im),'Ctrl+F10 opens seven-room Dấu Vọng cover, not Continue')
        artifact(menu,out,f'{lang}-cover.png',low)
        tap(ord('d'))  # mapped Right selects room 2
        selected,_=h['expect'](frame,lambda im:h['count'](im,(507,226,526,246),LIGHT)>38,
                               'distinct focus outline follows the mapped direction')
        assert h['count'](menu,(507,226,526,246),LIGHT)<24
        tap(BACK)
        after_back,_=h['expect'](frame,lambda im:not cover(h,im) and
            h['count'](im,(582,27,712,54),LIGHT)>45,'mapped Back returns to Hub')
        artifact(after_back,out,f'{lang}-back.png',low)
        w,hi=(800,600) if low else (960,680)
        resize(w,hi)
        small=lambda:grab((0,0,w,hi))
        h['expect'](small,lambda im:im.getpixel((w//2,15))[:3]==(0,0,0) and
            im.getpixel((w//2,hi-15))[:3]==(0,0,0),'actual rescaled letterbox')
        h['click_at'](g,env,*xform(646,47,w,hi))
        card,_=h['expect'](small,lambda im:h['count'](im,clip((74,61,495,118),w,hi),LIGHT)>150 and
            h['count'](im,clip((512,548,1140,586),w,hi),LIGHT)>35,'same mouse link with seven cards at smaller size')
        artifact(card,out,f'{lang}-cover-{w}.png',low)
        h['click_at'](g,env,18,24)
        assert h['count'](small(),clip((74,61,495,118),w,hi),LIGHT)>150,'letterbox clicked a room'
        # Seventh card is truly accessible without unlock. This also makes
        # mouse hit testing on the last logical rectangle part of the gate.
        h['click_at'](g,env,*xform(668,568,w,hi))
        h['expect'](small,lambda im:h['count'](im,clip((205,33,660,62),w,hi),LIGHT)>40 and
            im.getpixel(xform(98,258,w,hi))[:3]!=(19,35,50),'click enters actual seventh room')
        chord(key,tap)
        h['click_at'](g,env,*xform(1098,667,w,hi))
        h['expect'](small,lambda im:h['count'](im,clip((582,27,712,54),w,hi),LIGHT)>20,'click Back at resized logical coordinates')
        resize(1280,720)
        chord(key,tap)
        h['expect'](frame,lambda im:cover(h,im),'second room-select entry')
        # At 100% the latch proof is Room 1; at 50% use Room 3 so the gate
        # also shows a true timer which freezes under Pause and then expires.
        if low:
            tap(ord('d')); tap(ord('d'))
        tap(TAB)  # same native obstacles and trace mechanics, explicitly read-only practice
        time.sleep(.19)
        before_death=frame()
        assert not cover(h,before_death)
        # This bright real floor lies in front of muted, fully stationary
        # ribs on both sides of the window. No mirrored hero pixels.
        assert h['count'](before_death,(8,581,376,585),LIGHT)>440
        assert h['count'](before_death,(8,175,475,535),(48,83,99))>40
        artifact(before_death,out,f'{lang}-walkable-glass.png',low)
        key(ord('d'),1)
        try:
            death,_=h['expect'](frame,lambda im:im.getpixel((412,667))[:3] in (TEAL,(255,199,103)),
                                'physical walk into marked thorns causes automatic rewind')
        finally: key(ord('d'),0)
        h['expect'](frame,lambda im:im.getpixel((412,667))[:3] not in (TEAL,(255,199,103)),
                    'recorded death completes normal rewind')
        ready=lambda im:h['count'](im,(1050,184,1212,221),LIGHT)>48
        key(ord('d'),1)
        try: pre,_=h['expect'](frame,ready,'actual Ready trace enters mapped E radius')
        finally: key(ord('d'),0)
        time.sleep(.1)
        pre=frame()
        assert ready(pre)
        assert standable_crest(h,pre),'real standing echo crest is visible before playback'
        artifact(pre,out,f'{lang}-ready-button.png',low)
        if low:
            timer=(643,240,805,265)
            active=lambda im:h['count'](im,timer,LIGHT)>55
        else:
            timer=(676,226,825,251)
            active=lambda im:h['count'](im,timer,LIGHT)>68
        assert not active(pre),'gate opened before the trace sensor was touched'
        key(ord('e'),1)
        actor_box=(57,531,146,577)
        tint=LIGHT if low else TRACE
        try:
            motion,_=h['expect'](frame,lambda im:len(changes(h,im,pre,actor_box,tint))>19,
                                'real E shows moving hollow trace not present in prior frame')
        finally: key(ord('e'),0)
        # Real outline is discontinuous; at no row in this crop does the
        # recording offer the 30+ flat bright pixels of a standable echo.
        trace_px=changes(h,motion,pre,actor_box,tint)
        assert max(sum(y==i for _,y in trace_px) for i in range(531,576))<25
        assert standable_crest(h,motion),'real solid echo still shows separate crest'
        artifact(motion,out,f'{lang}-echo-and-track.png',low)
        opened,_=h['expect'](frame,active,'played trace hits sensor and opens linked actual gate')
        assert not ready(opened),'spent/playing trace still shows activation prompt'
        artifact(opened,out,f'{lang}-sensor-open.png',low)
        if low:
            tap(ord('p'))
            paused,_=h['expect'](frame,lambda im:active(im) and h['count'](im,(33,33,376,63),LIGHT)>160,
                                  'actual pause during finite gate window')
            frozen=paused.crop(timer).tobytes()
            time.sleep(.43)
            assert frame().crop(timer).tobytes()==frozen,'gate countdown moved while simulation paused'
            tap(ord('p'))
            h['expect'](frame,lambda im:not active(im),'gate timer expires after resuming native ticks')
    after=snapshot(profile)
    assert after==original, ('graphical practice changed isolated profile data',
                            [str(p) for p in after.keys() | original.keys() if after.get(p)!=original.get(p)])
    print(f'PASS R16 #14–17 {lang}: {w}px deck, actual marked death, separate solid/track outlines, linked real sensor ' +
          ('and timer freezes/expires.' if low else 'and latched gate.'),flush=True)


def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument('--game',type=Path,required=True); p.add_argument('--xvfb',default='Xvfb')
    p.add_argument('--artifacts',type=Path)
    a=p.parse_args(); game=a.game.resolve(strict=True)
    if a.artifacts is not None: a.artifacts.mkdir(parents=True,exist_ok=True)
    here=Path(__file__).resolve().parent; front=here/'verify_frontend.py'
    runner=runpy.run_path(str(front))['main']; g=runner.__globals__
    h=runpy.run_path(str(here/'verify_cable_frontend.py'))
    fixture=runpy.run_path(str(here/'verify_lien_khu_frontend.py'))
    window=runpy.run_path(str(here/'verify_perf_round_five.py'))['game_window']
    def suite(_game,env,scratch,_unused,*flags):
        d,x,_=g['connect'](env['DISPLAY'])
        try:
            for low in (False,True): qa(g,h,fixture,window,game,env,scratch,a.artifacts,low)
        finally: x.XCloseDisplay(d)
    g['run_input']=suite
    sys.argv=[str(front),'--game',str(game),'--xvfb',a.xvfb]
    runner()


if __name__=='__main__': main()
