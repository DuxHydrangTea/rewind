#!/usr/bin/env python3
"""Real Story Hub, captions, modal input and bilingual radio in private Xvfb."""
import argparse
from pathlib import Path
import runpy
import sys
import time

from PIL import ImageOps

CTRL,F3,BACK,ENTER,SPACE=0xffe3,0xffc0,0xff08,0xff0d,0x20
LIGHT=(246,245,220)
CARD=(17,27,43)
MAI=(128,223,216)
BODY=(260,213,1134,309)
PORTRAIT=(146,159,223,254)


def save(im,path,leaf,gray=False):
    if path is not None: (ImageOps.grayscale(im) if gray else im).save(path/leaf)


def world(x,y,w,h):
    q=min(w/1280,h/720)
    return round((w-1280*q)/2+x*q),round((h-720*q)/2+y*q)


def clip(box,w,h): return (*world(*box[:2],w,h),*world(*box[2:],w,h))


def modal(h,im):
    w,hi=im.size
    return im.getpixel(world(113,158,w,hi))[:3]==CARD and \
        h['count'](im,clip(BODY,w,hi),LIGHT)>max(33,int(124*(w/1280)**2))


def body(im): return im.crop(clip(BODY,*im.size)).tobytes()


def files(profile): return {p.relative_to(profile):p.read_bytes() for p in profile.rglob('*') if p.is_file()}


def until(h,frame,key,sym,check,label):
    key(sym,1)
    try: return h['expect'](frame,check,label)[0]
    finally: key(sym,0)


def test(g,h,fx,game,env,scratch,window,out,english):
    profile=scratch/('en-large-noflash-quiet' if english else 'vi-no-save')
    if english: fx['profile'](profile,fx['fnv'])  # explicit English, U instead of E, 50%, mute
    before=files(profile)
    lang='en' if english else 'vi'
    action=ord('u' if english else 'e')
    with window(g,game,env,scratch,profile,allow_profile=english) as (_p,key,tap,resize,grab):
        f=lambda:grab((0,0,1280,720))
        key(CTRL,1)
        try: first=until(h,f,key,F3,lambda im:modal(h,im),'Ctrl+F3 starts story and opens Mai’s caption')
        finally: key(CTRL,0)
        time.sleep(.12)  # capture a stable frame after the current target transition
        first=f()
        save(first,out,f'{lang}-mai-prologue.png',english)
        assert h['count'](first,(721,147,1131,180),LIGHT)>130,'proper story title is not on the native card'
        char=LIGHT if english else MAI
        assert h['count'](first,PORTRAIT,char)>135,'Mai uses a readable radio icon'
        # The standard teal has red=128; the high-contrast 50% pass
        # interpolates its ivory edges, so use calibrated separate predicates.
        speaker_box=(202,490,236,530)
        if english:
            speaker_ink=sum(min(p[:3])>135 for p in h['pixels'](first.crop(speaker_box)))
        else:
            speaker_ink=h['count'](first,speaker_box,MAI)
        assert speaker_ink>38,'Mai has a fixed world speaker, not an NPC body'
        old_pose=g['sample'](first)[:2]
        assert old_pose[0] is not None
        key(ENTER,1)
        try:
            second,_=h['expect'](f,lambda im:modal(h,im) and body(im)!=body(first),'fresh Confirm moves one line to Linh')
            time.sleep(.28)
            assert body(f())==body(second),'holding Confirm consumed multiple dialogue lines'
        finally: key(ENTER,0)
        assert first.crop(PORTRAIT).tobytes()!=second.crop(PORTRAIT).tobytes()
        assert g['sample'](second)[:2]==old_pose,'story advances while simulation is frozen'
        save(second,out,f'{lang}-linh-prologue.png',english)
        time.sleep(.08)
        key(SPACE,1)  # the actual displayed Skip key, held into the resume window
        try:
            after,_=h['expect'](f,lambda im:not modal(h,im),'displayed Space skips this full beat')
            time.sleep(.31)
            assert g['sample'](after)[:2]==old_pose==g['sample'](f())[:2], 'held skip leaked into game as a jump'
        finally: key(SPACE,0)
        time.sleep(.12)
        marker=lambda im:h['count'](im,(180,437,347,461),LIGHT)>63
        approach=until(h,f,key,ord('d'),marker,'reach the real intercom using movement')
        save(approach,out,f'{lang}-reachable-radio.png',english)
        if english:
            tap(ord('e'))
            assert not modal(h,f()),'old E activated the remapped story intercom'
        key(action,1)
        try:
            on,_=h['expect'](f,lambda im:modal(h,im),'grounded mapped action opens contact')
            time.sleep(.31)
            assert body(f())==body(on),'the opening held Action skipped/advanced the contact'
        finally: key(action,0)
        save(on,out,f'{lang}-contact.png',english)
        w,hi=(800,600) if english else (960,680)
        resize(w,hi)
        small=lambda:grab((0,0,w,hi))
        panel,_=h['expect'](small,lambda im:modal(h,im) and im.getpixel((w//2,18))[:3]==(0,0,0),
                             'real resized caption and interior text under the letterbox')
        save(panel,out,f'{lang}-captions-{w}.png',english)
        for tgt in (PORTRAIT,(261,149,655,197),(937,330,1165,366),(671,330,899,366)):
            crop=panel.crop(clip(tgt,w,hi))
            # The glyph and labels stay understandable, not merely present
            # in source. High contrast can make the marker pure white.
            assert max(max(p[:3]) for p in h['pixels'](crop))>=205
        h['click_at'](g,env,*world(1035,343,w,hi))
        h['expect'](small,lambda im:modal(h,im) and body(im)!=body(panel),'Next clicks at 800/960 logical positions')
        h['click_at'](g,env,*world(778,343,w,hi))
        h['expect'](small,lambda im:not modal(h,im),'explicit Skip target only closes dialogue')
        resize(1280,720)
        pause,_=h['expect'](f,lambda im:not modal(h,im) and g['sample'](im)[0] is not None,'story returns to the same in-world room')
        tap(ord('p'))
        h['expect'](f,lambda im:h['count'](im,(459,139,811,171),LIGHT)>100,'true Story Pause has a localized Resume hint')
        tap(BACK)
        h['expect'](f,lambda im:h['count'](im,(94,29,318,54),LIGHT)>46,'Back from Pause safely returns to original Hub')
        h['click_at'](g,env,172,36)
        h['expect'](f,lambda im:modal(h,im),'explicit Story Hub card re-enters fresh prologue')
    assert files(profile)==before, 'story wrote unrelated settings or save files'
    print(f'PASS LAN19 {lang} {w}px: real Story shortcut/Hub, radio and Linh, mapped modal and held-input grace, mouse Next/Skip, no save writes.',flush=True)


def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument('--game',type=Path,required=True); p.add_argument('--xvfb',default='Xvfb')
    p.add_argument('--artifacts',type=Path)
    a=p.parse_args(); game=a.game.resolve(strict=True)
    if a.artifacts is not None: a.artifacts.mkdir(parents=True,exist_ok=True)
    here=Path(__file__).resolve().parent; front=here/'verify_frontend.py'
    runner=runpy.run_path(str(front))['main']; g=runner.__globals__
    h=runpy.run_path(str(here/'verify_cable_frontend.py'))
    window=runpy.run_path(str(here/'verify_perf_round_five.py'))['game_window']
    fx=dict(profile=runpy.run_path(str(here/'verify_echo_links_frontend.py'))['v4_profile'],
            fnv=runpy.run_path(str(here/'verify_lien_khu_frontend.py'))['fnv32'])
    def suite(_game,env,scratch,_unused,*flags):
        d,x,_=g['connect'](env['DISPLAY'])
        try:
            for english in (False,True): test(g,h,fx,game,env,scratch,window,a.artifacts,english)
        finally: x.XCloseDisplay(d)
    g['run_input']=suite
    sys.argv=[str(front),'--game',str(game),'--xvfb',a.xvfb]
    runner()


if __name__=='__main__': main()
