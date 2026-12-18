#!/usr/bin/env python3
"""Native read-only version catalogue, localized layouts and safe launch handoff."""
import argparse
from pathlib import Path
import runpy
import subprocess
import sys
import tkinter as tk

from PIL import ImageOps

F6,TAB,ENTER,BACK,DOWN,DELETE=0xffc3,0xff09,0xff0d,0xff08,0xff54,0xffff
LIGHT=(246,245,220)
PANEL=(18,30,47)
RUNNING=(640,197,917,224)
PROFILE_TYPE=(928,197,1193,222)
SELECTED=(640,271,915,299)
SENTINEL='private-test-clipboard'
HEADER=b'REWIND_VERSIONS\t1\n'


def scaled(x,y,w,hi):
    s=min(w/1280,hi/720)
    return round((w-1280*s)/2+x*s),round((hi-720*s)/2+y*s)


def clip(box,w,hi):
    return (*scaled(*box[:2],w,hi),*scaled(*box[2:],w,hi))


def opened(h,im,w=1280,hi=720):
    return im.getpixel(scaled(74,168,w,hi))[:3]==PANEL and \
        h['count'](im,clip((75,63,658,116),w,hi),LIGHT)>int(260*(w/1280)**2)


def pixel_mask(h,im,region,col=LIGHT):
    return bytes(p[:3]==col for p in h['pixels'](im.crop(region)))


def save(im,out,name,gray=False):
    if out is not None: (ImageOps.grayscale(im) if gray else im).save(out/name)


def snapshot(p):
    return {f.relative_to(p):f.read_bytes() for f in p.rglob('*') if f.is_file()}


def ink(h,im,region): return sum(pixel_mask(h,im,region))


def sample_file(path):
    path.write_bytes(HEADER+b'13\tverified\tpackage\n15\tunknown\tdist\n18\tverified\tdist\n'
                     b'16\tmismatch\tpackage\n12\tconsistent\tdist\n17\tmissing-archive\tdist\n')


def run_rows(g,h,fx,window,game,env,scratch,leaf,out,english):
    mode='en' if english else 'vi'
    profile=scratch/(mode+'-person-path-must-not-appear')
    if english: fx['english_contrast'](profile)
    before=snapshot(profile); original=leaf.read_bytes()
    clipper=tk.Tk(screenName=env['DISPLAY']); clipper.withdraw()
    clipper.clipboard_clear(); clipper.clipboard_append(SENTINEL); clipper.update()
    def current_clipboard():
        # X11 SelectionClear is queued; Tk must process it before requesting
        # text from the game rather than returning its previous local value.
        clipper.update()
        return clipper.clipboard_get()
    try:
        with window(g,game,env|{'REWIND_VERSION_CATALOGUE':str(leaf)},scratch,profile,allow_profile=english) as (_p,key,tap,resize,grab):
            f=lambda:grab((0,0,1280,720))
            tap(F6); tap(TAB)
            im,_=h['expect'](f,lambda im:opened(h,im),'normal F6 then mapped Tab opens version catalogue')
            running=im.crop(RUNNING).tobytes(); kind=im.crop(PROFILE_TYPE).tobytes()
            assert ink(h,im,RUNNING)>150 and ink(h,im,PROFILE_TYPE)>90
            save(im,out,mode+'-four-statuses.png',english)
            signs=[pixel_mask(h,im,(96,243+i*49,129,267+i*49)) for i in range(4)]
            assert min(map(sum,signs))>22 and len(set(signs))==4
            selected=im.crop(SELECTED).tobytes()
            tap(DOWN)  # missing archive, no clipboard action
            check,_=h['expect'](f,lambda t:t.crop(SELECTED).tobytes()!=selected,'row selects different build without launching')
            assert check.crop(RUNNING).tobytes()==running and check.crop(PROFILE_TYPE).tobytes()==kind
            tap(ENTER); h['click_at'](g,env,993,573)
            assert current_clipboard()==SENTINEL,'non-verified row touched clipboard'
            tap(ord('1')); tap(ord('3'))
            one,_=h['expect'](f,lambda f:ink(h,f,(137,244,326,269))>75 and ink(h,f,(136,293,327,317))==0,
                             'typed numeric filter leaves only older verified version')
            assert one.crop(RUNNING).tobytes()==running and one.crop(SELECTED).tobytes()!=check.crop(SELECTED).tobytes()
            assert current_clipboard()==SENTINEL,'typing/choosing any row copied a command'
            h['click_at'](g,env,1010,567)
            exact='python3 scripts/rewind_versions.py preview rewind-lan-13 --profile ten-ho-so --new'
            h['expect'](f,lambda _im:current_clipboard()==exact,'explicit native Copy writes only the exact safe preview command')
            save(f(),out,mode+'-old-selected-current-unchanged.png',english)
            tap(DELETE)
            h['expect'](f,lambda im:ink(h,im,(137,293,327,317))>65,'Clear restores stable newest-first rows')
            w,hi=(800,600) if english else (960,680)
            resize(w,hi)
            small=lambda:grab((0,0,w,hi))
            display,_=h['expect'](small,lambda t:opened(h,t,w,hi) and t.getpixel((w//2,15))[:3]==(0,0,0),
                                  'real letterbox, headline and small-window glyphs')
            smallsigns=[pixel_mask(h,display,clip((96,243+i*49,129,267+i*49),w,hi)) for i in range(4)]
            assert all(sum(m)>0 for m in smallsigns)
            assert len(set(smallsigns))==4
            save(display,out,f'{mode}-catalogue-{w}.png',english)
            tap(BACK)
            h['expect'](small,lambda im:not opened(h,im,w,hi),'Back returns to Profile Help')
            h['click_at'](g,env,*scaled(1021,90,w,hi))
            h['expect'](small,lambda im:opened(h,im,w,hi),'same view opens with a resized real pointer')
            tap(F6)
            h['expect'](small,lambda im:not opened(h,im,w,hi),'F6 closes both layers')
    finally:
        clipper.destroy()
    assert snapshot(profile)==before and leaf.read_bytes()==original
    print(f'PASS R18 #14–17 {mode} {w}px: stable search, distinct status shapes, current vs selection, exact preview-only clipboard and no data writes.',flush=True)


def paused(g,h,window,game,env,scratch,leaf,out):
    probe=scratch/'empty-no-save'
    with window(g,game,env|{'REWIND_VERSION_CATALOGUE':''},scratch,probe,allow_profile=False) as (_p,key,tap,_resize,grab):
        f=lambda:grab((0,0,1280,720))
        tap(ENTER); tap(ord('p'))
        baseline=f()
        assert g['sample'](baseline)[0] is not None
        tap(F6); tap(TAB)
        im,_=h['expect'](f,lambda im:opened(h,im) and ink(h,im,(100,250,570,284))>140 and
                         ink(h,im,(654,370,1190,497))==0,'no-snapshot paused view is honestly empty')
        save(im,out,'paused-absent.png')
        tap(DOWN); tap(ENTER); h['click_at'](g,env,1010,567)
        tap(F6)
        result=f()
        assert g['sample'](result)[:2]==g['sample'](baseline)[:2]
        assert result.crop((43,36,1018,94)).tobytes()==baseline.crop((43,36,1018,94)).tobytes()
    assert not probe.exists()
    corrupt=scratch/'invalid-catalogue.tsv'; corrupt.write_bytes(HEADER+b'17\tverified\tdist\n17\tunknown\tpackage\n')
    with window(g,game,env|{'REWIND_VERSION_CATALOGUE':str(corrupt)},scratch,probe,allow_profile=False) as (_p,key,tap,_resize,grab):
        f=lambda:grab((0,0,1280,720))
        tap(F6); tap(TAB)
        im,_=h['expect'](f,lambda im:opened(h,im) and ink(h,im,(100,250,570,284))>120 and
                         ink(h,im,(654,370,1190,497))==0,'invalid snapshot fails closed, no command')
        save(im,out,'invalid-no-launch.png')
    assert not probe.exists() and leaf.is_file()
    print('PASS R18 empty and invalid: read-only guard remains active while paused; closing restores the exact pose and pause UI.',flush=True)


def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument('--game',type=Path,required=True); p.add_argument('--xvfb',default='Xvfb')
    p.add_argument('--artifacts',type=Path)
    a=p.parse_args(); game=a.game.resolve(strict=True)
    if a.artifacts is not None: a.artifacts.mkdir(parents=True,exist_ok=True)
    here=Path(__file__).resolve().parent; front=here/'verify_frontend.py'
    runner=runpy.run_path(str(front))['main']; g=runner.__globals__
    h=runpy.run_path(str(here/'verify_cable_frontend.py'))
    fx=runpy.run_path(str(here/'verify_lien_khu_frontend.py'))
    window=runpy.run_path(str(here/'verify_perf_round_five.py'))['game_window']
    def suite(_game,env,scratch,_unused,*flags):
        d,x,_=g['connect'](env['DISPLAY'])
        try:
            tag=subprocess.check_output([str(game),'--version'],env=env|{'REWIND_SAVE_DIR':''},text=True).split()
            assert len(tag)==2 and tag[1].startswith('rewind-lan-'),tag
            leaf=scratch/'rewind-versions.tsv'; sample_file(leaf)
            for english in (False,True): run_rows(g,h,fx,window,game,env,scratch,leaf,a.artifacts,english)
            paused(g,h,window,game,env,scratch,leaf,a.artifacts)
        finally: x.XCloseDisplay(d)
    g['run_input']=suite
    sys.argv=[str(front),'--game',str(game),'--xvfb',a.xvfb]
    runner()


if __name__=='__main__': main()
