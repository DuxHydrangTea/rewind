#!/usr/bin/env python3
"""Native bilingual Linh's Station Log Hub, locked/readable pages and verified resume in private X11."""
import argparse
from pathlib import Path
import runpy
import struct
import sys
import time

LIGHT = (246, 245, 220)
COVER = (12, 20, 32)



def receipt(chapter):
    # Disposable reader fixture only. The separate receipt frontend gate
    # creates a receipt through a real Story portal and chapter completion.
    payload=struct.pack('<4sBBBBQ',b'RSR1',1,chapter,0,0,1)
    h=14695981039346656037
    for byte in payload: h=((h^byte)*1099511628211)&0xffffffffffffffff
    return payload+struct.pack('<Q',h)


def mask(mix,im,r):
    pixels=mix['ink_points'](im.crop(mix['box'](*r,*im.size)))
    return bytes(min(c[:3])>148 for c in pixels)


def exercise(g,h,mix,window,fx,game,env,scratch,out,english):
    lang='en' if english else 'vi'
    world,box,held,png=[mix[n] for n in ('point','box','held','png')]
    w,hi=(800,600) if english else (960,680)
    env=env|{'HOME':str(scratch/'empty-home'),'XDG_DATA_HOME':str(scratch/'empty-data')}
    for earned in (False,True):
        profile=scratch/f'journal-{lang}-{earned}'
        if english: fx['profile'](profile,fx['fnv'])
        if earned or english:
            profile.mkdir(mode=0o700,exist_ok=True)
            profile.chmod(0o700)
            shelf=profile/'story-boundaries'; shelf.mkdir(mode=0o700)
            def write_specimen(name,data):
                path=shelf/name
                path.write_bytes(data)
                path.chmod(0o600)
            write_specimen('chapter-01.receipt',receipt(1) if earned else b'truncated test receipt')
            if earned and not english: write_specimen('chapter-02.receipt',b'bad second receipt')
        files=lambda:{p.relative_to(profile):p.read_bytes() for p in profile.rglob('*') if p.is_file()}
        before=files()
        with window(g,game,env,scratch,profile,allow_profile=earned or english) as (_,key,tap,resize,grab):
            resize(w,hi)
            frame=lambda:grab((0,0,w,hi))
            click=lambda x,y:h['click_at'](g,env,*world(x,y,w,hi))
            is_log=lambda im:im.getpixel(world(17,201,w,hi))[:3]==COVER and h['count'](im,box(78,57,913,113,w,hi),LIGHT)>75
            h['expect'](frame,lambda im:im.getpixel((w//2,12))[:3]==(0,0,0),'the native window observed the resized letterbox')
            click(458,95)
            journal,_=h['expect'](frame,is_log,'the new explicit Hub chip opens the reader without starting Story')
            assert sum(mask(mix,journal,(106,543,413,592)))>20, 'local save disposition is missing'
            locked=lambda im:mask(mix,im,(481,152,1196,580))
            cold_mask=locked(journal)
            png(journal,out,f'journal-{lang}-{w}-{"resume" if earned else "locked"}',english)
            # A future chapter has the same numeric lock/empty preview,
            # regardless of navigation and whether any earlier page is earned.
            click(234,495)
            tap(0xff0d)
            assert is_log(frame()) and locked(frame())==cold_mask,'locked chapter showed a title, quote or portrait'
            if not earned:
                click(1089,655)
                h['expect'](frame,lambda im:not is_log(im),'close fresh/corrupt log without triggering Story')
                key(0xffe3,1); key(0xffe1,1)
                try: held(h,frame,key,0xffc0,is_log,'Ctrl+Shift+F3 reopens the reader, not the older Story prologue')
                finally: key(0xffe1,0); key(0xffe3,0)
                assert locked(frame())==cold_mask and files()==before
                continue
            click(260,193)
            browse,_=h['expect'](frame,lambda im:is_log(im) and locked(im)!=cold_mask,'only earned chapter 1 shows its canonical scene names')
            assert sum(mask(mix,browse,(937,503,1147,554)))>75,'earned voice strip is missing'
            png(browse,out,f'journal-{lang}-{w}-earned-cover',english)
            page=lambda im:mask(mix,im,(496,324,1159,470))
            click(596,524)
            first,_=h['expect'](frame,lambda im:is_log(im) and sum(page(im))>65 and sum(mask(mix,im,(614,248,814,284)))>20,
                                'read the actual first earned canonical voice and caption')
            png(first,out,f'journal-{lang}-{w}-mai-canonical',english)
            first_mask=page(first)
            # Reader has no present Continue/Rehearse button, and Action is inert here.
            assert sum(mask(mix,first,(96,640,450,674)))<10
            tap(ord('u' if english else 'e'))
            assert is_log(frame()) and page(frame())==first_mask
            if english: click(1043,528)
            else: held(h,frame,key,ord('d'),lambda im:page(im)!=first_mask,'fresh mapped Right advances canonical reader text')
            second,_=h['expect'](frame,lambda im:is_log(im) and page(im)!=first_mask and sum(page(im))>65,
                                 'actual next page changes exact dialogue')
            assert mask(mix,first,(506,241,584,301))!=mask(mix,second,(506,241,584,301)),'canonical speaker cue did not change'
            png(second,out,f'journal-{lang}-{w}-linh-canonical',english)
            click(1081,655)
            h['expect'](frame,lambda im:is_log(im) and mask(mix,im,(506,241,584,301))!=mask(mix,second,(506,241,584,301)),'Back returns from the reader to browse')
            click(1081,655)
            h['expect'](frame,lambda im:not is_log(im),'second Back returns to Hub only')
            click(458,95)
            h['expect'](frame,lambda im:is_log(im) and locked(im)==cold_mask,'reopening reads the same receipt and safe next chapter')
            if english:
                tap(ord('e'))  # no longer bound to Action on explicit English fixture
                assert is_log(frame()),'unmapped old Action resumed Story'
                held(h,frame,key,ord('u'),lambda im:not is_log(im),'mapped Action chooses verified Continue')
            else: click(240,653)
            resume,_=h['expect'](frame,lambda im:not is_log(im) and h['count'](im,box(86,36,109,55,w,hi),(113,238,220))>2 and
                                 sum(mask(mix,im,(204,36,438,58)))>25,'native Story enters the verified start of chapter 2')
            png(resume,out,f'journal-{lang}-{w}-continued',english)
            # The only launch into rehearsal is an explicit button on an
            # earned chapter. It is a new local run without receipt writes.
            held(h,frame,key,ord('p'),lambda im:sum(mask(mix,im,(453,139,818,175)))>65,'pause regular resumed Story')
            time.sleep(.12)
            tap(0xff08)
            h['expect'](frame,lambda im:not is_log(im) and sum(mask(mix,im,(84,30,320,57)))>55,'Back from Pause restores original Hub')
            click(458,95)
            h['expect'](frame,is_log,'reopen before an explicit earned rehearsal')
            click(254,192)
            h['expect'](frame,lambda im:is_log(im) and locked(im)!=cold_mask,'choose an actually earned rehearsal chapter')
            click(640,651)
            # Original prologue can be short (especially in Vietnamese).
            # Require the original native caption paper plus the full quote
            # region, not a crop beginning halfway through the dialogue.
            rehearsal,_=h['expect'](frame,lambda im:not is_log(im) and sum(mask(mix,im,(893,81,1206,105)))>58 and
                                  im.getpixel(world(113,158,w,hi))[:3]==(17,27,43) and
                                  sum(mask(mix,im,(263,218,1133,309)))>72,
                                  'actual earned rehearsal explicitly starts and displays No saving')
            png(rehearsal,out,f'journal-{lang}-{w}-no-save-rehearsal',english)
        assert files()==before,'opening, reopening or resuming through the journal wrote a save'
    print(f'PASS LAN23 {lang} {w}: spoiler-safe locks, verified resume, canonical speaker/reader pages, reopen and no writes',flush=True)


def main():
    p=argparse.ArgumentParser(description=__doc__); p.add_argument('--game',type=Path,required=True)
    p.add_argument('--xvfb',default='Xvfb'); p.add_argument('--artifacts',type=Path)
    a=p.parse_args(); game=a.game.resolve(strict=True)
    if a.artifacts: a.artifacts.mkdir(parents=True,exist_ok=True)
    here=Path(__file__).resolve().parent; front=here/'verify_frontend.py'
    run=runpy.run_path(str(front))['main']; g=run.__globals__
    h=runpy.run_path(str(here/'verify_cable_frontend.py')); mix=runpy.run_path(str(here/'verify_momentum_frontend.py'))
    window=runpy.run_path(str(here/'verify_perf_round_five.py'))['game_window']
    fx=dict(profile=runpy.run_path(str(here/'verify_echo_links_frontend.py'))['v4_profile'],fnv=runpy.run_path(str(here/'verify_lien_khu_frontend.py'))['fnv32'])
    def suite(_game,env,scratch,_unused,*flags):
        d,x,_=g['connect'](env['DISPLAY'])
        try:
            for en in (False,True): exercise(g,h,mix,window,fx,game,env,scratch,a.artifacts,en)
        finally: x.XCloseDisplay(d)
    g['run_input']=suite; sys.argv=[str(front),'--game',str(game),'--xvfb',a.xvfb]; run()


if __name__=='__main__': main()
