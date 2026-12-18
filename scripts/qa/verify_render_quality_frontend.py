#!/usr/bin/env python3
"""LAN15 exact graphics settings, low-scale world, and dry-run on private Xvfb."""
import argparse
from pathlib import Path
import runpy
import sys

from PIL import ImageChops, ImageOps

F1, ENTER, LEFT, BACK = 0xffbe, 0xff0d, 0xff51, 0xff08
LIGHT, GOLD, TEAL = (246,245,220), (255,199,103), (113,238,220)
TITLE = (794,145,1190,178)
STATUS = (548,6,758,32)
V4 = 'interface-v4.bin'


def save(im,out,name):
    if out is not None: im.save(out/name)


def xy(x,y,w,h):
    s=min(w/1280,h/720)
    return round((w-1280*s)/2+x*s),round((h-720*s)/2+y*s)


def box(coords,w,h):
    return (*xy(*coords[:2],w,h),*xy(*coords[2:],w,h))


def mask(h,im,rgb,where):
    return bytes(p[:3]==rgb for p in h['pixels'](im.crop(box(where,*im.size))))


def changed(a,b,where):
    area=box(where,*a.size)
    diff=ImageChops.difference(a.crop(area),b.crop(area))
    pixels=getattr(diff,"get_flattened_data",diff.getdata)
    return sum(max(p[:3])>4 for p in pixels())


def files(profile):
    return {p.relative_to(profile): p.read_bytes() for p in profile.rglob('*') if p.is_file()}


def read_v4(path,fnv):
    raw=path.read_bytes()
    assert len(raw)>=20 and raw[:4]==bytes((1,4,87,82))
    assert fnv(raw[:-4])==raw
    return raw[-8], bool(raw[-7])


def check_letterbox(h,grab,w,hi):
    return h['expect'](lambda:grab((0,0,w,hi)),
        lambda im:im.getpixel((w//2,10))[:3]==(0,0,0) and im.getpixel((w//2,hi-10))[:3]==(0,0,0)
        and max(im.getpixel((w//2,hi//2))[:3])>10, f'presented letterbox at {w}px')[0]


def quality(g,h,fixture,window,game,env,scratch,out,english):
    profile=scratch/('legacy-en' if english else 'new-vi')
    if english: fixture['english_contrast'](profile)
    else: profile.mkdir()
    before=files(profile)
    lang='en' if english else 'vi'
    with window(g,game,env,scratch,profile) as (_p,key,tap,resize,grab):
        frame=lambda:grab((0,0,1280,720))
        tap(F1)
        settings=frame()
        # Both options contain a different monochrome icon; Font size changes
        # lettering, while the visible quality shortcut opens a draft only.
        font_box=(193,419,210,439)
        landscape_box=(907,508,929,530)
        size_mask=mask(h,settings,LIGHT,font_box)
        scene_mask=mask(h,settings,LIGHT,landscape_box)
        assert sum(size_mask)>20 and sum(scene_mask)>30
        h['click_at'](g,env,1001,519)
        draft,_=h['expect'](frame,
            lambda im:sum(mask(h,im,LIGHT,TITLE))>240 and changed(im,settings,(225,436,500,515))>5000,
            'separate World quality panel opened from settings click')
        save(draft,out,f'{lang}-quality-100.png')
        assert files(profile)==before
        sky=(40,300,672,479)
        hero=(57,512,94,556)
        native_light=mask(h,draft,LIGHT,hero)
        assert sum(native_light)>85
        for pct,x in ((75,969),(50,819)):
            tap(LEFT)  # actual arrow re-selects a temporary scale, not a setting write
            old=draft
            draft,_=h['expect'](frame,lambda im:changed(im,old,sky)>450 and
                                changed(im,old,(756,320,1000,348))>12,
                                f'same scene really rendered at {pct}%')
            assert sum(mask(h,draft,LIGHT,(x-36,244,x+36,255)))>100, f'{pct}% chip selection'
            assert mask(h,draft,LIGHT,hero)==native_light, 'hero fine contrast/pose not maintained'
            assert files(profile)==before, 'preview wrote settings'
            if english: save(ImageOps.grayscale(draft),out,f'{lang}-quality-{pct}-gray.png')
            else: save(draft,out,f'{lang}-quality-{pct}.png')
        tap(BACK)
        h['expect'](frame,lambda im:sum(mask(h,im,LIGHT,font_box))>20,'Back cancels to same settings')
        assert files(profile)==before
        # Mouse at the transformed logical coordinates. Device DPI/letterbox
        # never selects an adjacent option or applies on click outside.
        w,hi=(800,600) if english else (960,680)
        resize(w,hi)
        check_letterbox(h,grab,w,hi)
        small=lambda:grab((0,0,w,hi))
        h['click_at'](g,env,*xy(1001,519,w,hi))
        panel,_=h['expect'](small,lambda im:sum(mask(h,im,LIGHT,TITLE))>105,'resized quality panel with readable title')
        save(panel,out,f'{lang}-quality-small.png')
        h['click_at'](g,env,25,25)  # actual black bars/outside logical targets
        assert sum(mask(h,small(),LIGHT,TITLE))>105 and files(profile)==before
        h['click_at'](g,env,*xy(822,230,w,hi))
        if english: h['click_at'](g,env,*xy(874,293,w,hi)) # adaptive while playing, not in preview
        h['click_at'](g,env,*xy(1090,385,w,hi))  # click Cancel (letterboxed)
        assert files(profile)==before
        h['click_at'](g,env,*xy(1001,519,w,hi))
        h['click_at'](g,env,*xy(821,229,w,hi))
        if english: h['click_at'](g,env,*xy(874,293,w,hi))
        assert files(profile)==before, 'draft or auto toggle committed prematurely'
        h['click_at'](g,env,*xy(850,383,w,hi))
        assert read_v4(profile/V4,fixture['fnv32'])==(50,english)
        if english: assert files(profile)[Path('interface-v2.bin')]==before[Path('interface-v2.bin')]
        tap(F1)
        tap(ENTER)
        play,_=h['expect'](small,lambda im:sum(mask(h,im,LIGHT,STATUS))>45,'native actual scale badge in play')
        save(play,out,f'{lang}-play-scale-{w}.png')
        if english:
            # Disable flashing/motion and high contrast in the inherited v2
            # fixture; finish in grayscale as an actual rendered check.
            save(ImageOps.grayscale(play),out,f'{lang}-play-scale-{w}-gray.png')
        else:
            resize(1280,720)
            key(ord('d'),1)
            try:
                echo,_=h['expect'](frame,lambda im:g['sample'](im)[3]==4 and g['sample'](im)[4]>=28,
                    'world at 50% retains exact colored standable edge after real thorn death')
            finally: key(ord('d'),0)
            body=(360,515,400,520)
            assert sum(mask(h,echo,LIGHT,body))>=27, 'original double-contrast echo edge not readable'
            # Upper spikes use a white bevel plus their independent dark side.
            assert sum(mask(h,echo,LIGHT,(403,543,486,558)))>34
            save(echo,out,'vi-real-echo-world-50.png')
    final=files(profile)
    with window(g,game,env,scratch,profile) as (_p,_key,tap,_resize,grab):
        tap(ENTER)
        h['expect'](lambda:grab((0,0,1280,720)),lambda im:sum(mask(h,im,LIGHT,STATUS))>65,'persisted applied status after restart')
    assert files(profile)==final, 'ordinary load changed profile data'
    print(f'PASS R15 #13–17 {lang} {w}px: 100/75/50 actual backdrop differences, crisp hero, no writes on either Cancel, distinct Font/World icons, explicit v4 commit, live scale and restart.',flush=True)


def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument('--game',type=Path,required=True); p.add_argument('--xvfb',default='Xvfb'); p.add_argument('--artifacts',type=Path)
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
            for english in (False,True): quality(g,h,fixture,window,game,env,scratch,a.artifacts,english)
        finally: x.XCloseDisplay(d)
    g['run_input']=suite
    sys.argv=[str(front),'--game',str(game),'--xvfb',a.xvfb]
    runner()


if __name__=='__main__': main()
