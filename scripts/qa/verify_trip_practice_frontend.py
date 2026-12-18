#!/usr/bin/env python3
"""Native Practice What Tripped You opt-in, illustrations and explicit input on private X11."""
import argparse
from pathlib import Path
import runpy
import sys
import time

LIGHT = (246, 245, 220)


PAPER = (15, 26, 39)
GOLD = (255, 199, 103)


def mask(mix, im, bounds, threshold=149):
    return bytes(min(c[:3])>threshold for c in mix['ink_points'](im.crop(mix['box'](*bounds,*im.size))))


def runner(mix, im, low=43, high=260):
    w, hi=im.size
    x0,y0,x1,y1=mix['box'](low,531,high,561,w,hi)
    pix=im.load()
    coords=sorted(x for x in range(x0,x1) for y in range(y0,y1) if pix[x,y][:3]==LIGHT)
    if len(coords)<6: return 0
    q=min(w/1280,hi/720)
    return (coords[len(coords)//2]-mix['point'](0,0,w,hi)[0])/q


def test(g, h, mix, window, fx, game, env, scratch, out, english):
    lang = 'en' if english else 'vi'
    profile = scratch / f'trip-{lang}'
    if english: fx['profile'](profile, fx['fnv'])
    inventory=lambda: {f.relative_to(profile):f.read_bytes() for f in profile.rglob('*') if f.is_file()}
    before=inventory()
    p,box,held,png=[mix[k] for k in ('point','box','held','png')]
    w, hi=(800,600) if english else (960,680)
    env=env | {'HOME':str(scratch/'empty-home'),'XDG_DATA_HOME':str(scratch/'empty-data')}
    with window(g,game,env,scratch,profile,allow_profile=english) as (_,key,tap,resize,grab):
        resize(w,hi)
        frame=lambda:grab((0,0,w,hi))
        click=lambda x,y:h['click_at'](g,env,*p(x,y,w,hi))
        h['expect'](frame,lambda im:im.getpixel((w//2,13))[:3]==(0,0,0),'private window actually resized')
        def chord(sym,condition,label):
            key(0xffe3,1); key(0xffe1,1)
            try: return held(h,frame,key,sym,condition,label)
            finally: key(0xffe1,0); key(0xffe3,0)
        badge=(881,541,1014,562)
        opted=lambda im:sum(mask(mix,im,badge))>22
        assert not opted(frame()),'trip coach is not opt-in by default'
        opted_in=chord(ord('y'),opted,'explicit Ctrl+Shift+Y enables trip practice')
        png(opted_in,out,f'trip-{lang}-{w}-opted-in',english)
        time.sleep(.12)
        # Ga Đổi Bến room 801 begins with the ferry parked on the far side.
        is_deck=lambda im:im.getpixel(p(17,201,w,hi))[:3]==(17,27,40) and h['count'](im,box(70,62,930,115,w,hi),LIGHT)>100
        chord(0xffc1,is_deck,'Ctrl+Shift+F4 opens the actual Switching Station picker')
        click(800,182)
        hearts=lambda im:sum(h['count'](im,box(1088+k*30,35,1114+k*30,55,w,hi),GOLD)>16 for k in range(5))
        rewind=lambda im:sum(mask(mix,im,(408,663,858,675),101))>30
        is_offer=lambda im:im.getpixel(p(486,223,w,hi))[:3]==PAPER and sum(mask(mix,im,(493,228,990,257)))>35
        is_practice=lambda im:sum(mask(mix,im,(800,121,1176,151)))>42 and not is_offer(im) and hearts(im)==0
        h['expect'](frame,lambda im:hearts(im)==5 and not is_deck(im),'normal 801 Solo begins with five lives')
        for life in (4,3):
            # Real standing departure, no synthetic death, no jump button.
            fall=held(h,frame,key,ord('d'),lambda im:hearts(im)==life and rewind(im),f'actual void fall and auto rewind at {life} lives')
            assert not is_offer(fall) and not is_practice(fall),'the coach intercepted the real rewind'
            at_rest,_=h['expect'](frame,lambda im:hearts(im)==life and not rewind(im) and runner(mix,im)>45,
                                  'automatic rewind finishes before any suggestion')
            if life==4: assert not is_offer(at_rest),'single observed failure offered practice'
        card,_=h['expect'](frame,is_offer,'two actual supported-to-off-lip failures show one opt-in offer')
        png(card,out,f'trip-{lang}-{w}-offer',english)
        assert sum(mask(mix,card,(700,109,940,130),100))>25, 'coach obscures the live ferry target row'
        for bounds in ((494,267,674,346),(681,268,1200,331),(688,340,1197,396),
                       (717,419,945,445),(987,419,1194,445)):
            assert sum(mask(mix,card,bounds,100))>34, ('unreadable card region',bounds)
        # The non-modal card must not take over a live session or activate
        # merely from navigation. Both languages use a real native edge.
        x=runner(mix,card)
        live=held(h,frame,key,ord('d'),lambda im:hearts(im)==3 and runner(mix,im)>x+9,'runner still moves with the offer present')
        assert is_offer(live) and not is_practice(live)
        time.sleep(.12)
        old=runner(mix,frame()); assert old>40
        if english:
            click(818,433)
            prac,_=h['expect'](frame,is_practice,'click Start practice explicitly makes a separate copy')
        else: prac=held(h,frame,key,0xff09,is_practice,'mapped Tab alone explicitly accepts practice')
        png(prac,out,f'trip-{lang}-{w}-practice',english)
        time.sleep(.13)
        if english: click(1100,183)
        else: tap(0xff08)
        restored,_=h['expect'](frame,lambda im:hearts(im)==3 and not is_offer(im) and not is_practice(im) and runner(mix,im)>0,
                               'Back/return restores exact regular room, not a reset')
        assert abs(runner(mix,restored)-old)<4, 'original runner position was not preserved'
        png(restored,out,f'trip-{lang}-{w}-returned',english)
    assert inventory()==before,'seeing or using the suggestion wrote to a profile'
    print(f'PASS LAN22 {lang} {w}: opt-in, two real rewinds, visible neutral evidence, no takeover, explicit practice and exact return.',flush=True)


def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument('--game',type=Path,required=True); p.add_argument('--xvfb',default='Xvfb')
    p.add_argument('--artifacts',type=Path)
    a=p.parse_args(); game=a.game.resolve(strict=True)
    if a.artifacts: a.artifacts.mkdir(parents=True,exist_ok=True)
    here=Path(__file__).resolve().parent; front=here/'verify_frontend.py'
    run=runpy.run_path(str(front))['main']; g=run.__globals__
    h=runpy.run_path(str(here/'verify_cable_frontend.py'))
    mix=runpy.run_path(str(here/'verify_momentum_frontend.py'))
    window=runpy.run_path(str(here/'verify_perf_round_five.py'))['game_window']
    fx=dict(profile=runpy.run_path(str(here/'verify_echo_links_frontend.py'))['v4_profile'],
            fnv=runpy.run_path(str(here/'verify_lien_khu_frontend.py'))['fnv32'])
    def suite(_game,env,scratch,_unused,*flags):
        d,x,_=g['connect'](env['DISPLAY'])
        try:
            for english in (False,True): test(g,h,mix,window,fx,game,env,scratch,a.artifacts,english)
        finally: x.XCloseDisplay(d)
    g['run_input']=suite
    sys.argv=[str(front),'--game',str(game),'--xvfb',a.xvfb]; run()


if __name__=='__main__': main()
