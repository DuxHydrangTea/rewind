#!/usr/bin/env python3
"""Actual two-role Desk at VI960 and remapped English/high-contrast 800 on private X11."""
import argparse
from pathlib import Path
import runpy
import struct
import sys
import time

DESK=(12,20,30)
F8=0xffc5

def english_profile(profile,fnv):
    profile.mkdir(mode=0o700)
    # Current validated interface format: L moves right, X jumps, U interacts,
    # B goes back; large/contrast/reduced, with aliases explicitly off.
    keys=[65,76,88,85,340,80,257,258,66,72,82]
    v1=fnv(struct.pack('<I11H11BBB',0x52570101,*keys,4,2,7,8,11,15,6,5,13,9,16,24,15)+b'\0')
    v2=fnv(struct.pack('<I',0x52570201)+v1+bytes((0,0,0,2)))
    v3=fnv(struct.pack('<I',0x52570301)+v2+bytes((60,100,1,0)))
    (profile/'interface-v4.bin').write_bytes(fnv(struct.pack('<I',0x52570401)+v3+bytes((50,0,0,0))))

def exercise(g,h,mix,window,fnv,game,env,scratch,out,english):
    lang='en' if english else 'vi'
    w,hi=(800,600) if english else (960,680)
    profile=scratch/f'ferry-desk-{lang}'
    if english: english_profile(profile,fnv)
    before={p:p.read_bytes() for p in profile.rglob('*') if p.is_file()}
    env=env|{'HOME':str(scratch/'empty-home'),'XDG_DATA_HOME':str(scratch/'empty-data')}
    pos,box,held,png=[mix[n] for n in ('point','box','held','png')]
    with window(g,game,env,scratch,profile,allow_profile=english) as (_,key,tap,resize,grab):
        resize(w,hi)
        frame=lambda:grab((0,0,w,hi))
        click=lambda x,y:h['click_at'](g,env,*pos(x,y,w,hi))
        at=lambda im,x,y:im.getpixel(pos(x,y,w,hi))[:3]
        ink=lambda im,r:bytes(min(c[:3])>149 for c in h['pixels'](im.crop(box(*r,w,hi))))
        is_desk=lambda im:at(im,17,211)==DESK and sum(ink(im,(85,57,571,110)))>100
        is_picker=lambda im:at(im,17,211)==(17,27,40) and sum(ink(im,(75,60,644,118)))>75
        h['expect'](frame,lambda im:im.getpixel((w//2,13))[:3]==(0,0,0),'native resized letterbox')
        click(646,551)
        h['expect'](frame,is_picker,'Switching Station opens from normal Hub')
        click(305,262)
        click(255,656)
        cold,_=h['expect'](frame,is_desk,'Duo control test opens from its real picker link')
        png(cold,out,f'ferry-desk-{lang}-{w}-pending',english)
        p1=(465,276,539,333); row=(954,455,978,484)
        still=ink(cold,p1); pending=ink(cold,row)
        assert sum(pending)>7,'pending is visible even without its color'
        assert sum(ink(cold,(95,149,128,181)))>10 and sum(ink(cold,(659,149,697,181)))>10,'both role icons are visible'
        right=ord('l' if english else 'd')
        if english:
            key(ord('d'),1)
            try:
                time.sleep(.19)
                assert is_desk(frame()) and ink(frame(),p1)==still,'old D moves the remapped readback'
            finally: key(ord('d'),0)
        key(right,1)
        try:
            h['expect'](frame,lambda im:is_desk(im) and ink(im,p1)!=still,'true net right changes Linh pose')
            key(ord('a'),1)
            try: h['expect'](frame,lambda im:is_desk(im) and ink(im,p1)==still,'opposite directions cancel to the same neutral Linh pose')
            finally: key(ord('a'),0)
            key(ord('1'),1)
            try:
                seen,_=h['expect'](frame,lambda im:is_desk(im) and ink(im,row)!=pending,'fresh berth 1 + actual right updates first observation')
            finally: key(ord('1'),0)
        finally: key(right,0)
        png(seen,out,f'ferry-desk-{lang}-{w}-seen',english)
        # Returning to net zero does not erase observations. Explicit Clear does.
        h['expect'](frame,lambda im:is_desk(im) and ink(im,p1)==still and ink(im,row)!=pending,'readback survives key release')
        click(845,663)
        h['expect'](frame,lambda im:is_desk(im) and ink(im,row)==pending,'Clear restores pending glyph')
        click(1076,662)
        h['expect'](frame,is_picker,'Back returns to the Duo picker, not a run')
        held(h,frame,key,F8,is_desk,'F8 reopens the Duo test')
        held(h,frame,key,ord('b') if english else 0xff08,is_picker,'mapped Back closes the Desk')
    assert {p:p.read_bytes() for p in profile.rglob('*') if p.is_file()}==before, 'the input test wrote profile files'
    print(f'PASS LAN24 visual {lang} {w}: role readback, cancellation, berth result shape, Clear/Back, no writes',flush=True)

def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument('--game',type=Path,required=True)
    p.add_argument('--xvfb',default='Xvfb')
    p.add_argument('--artifacts',type=Path)
    a=p.parse_args(); game=a.game.resolve(strict=True)
    base=Path(__file__).resolve().parent; front=base/'verify_frontend.py'
    run=runpy.run_path(str(front))['main']; g=run.__globals__
    h=runpy.run_path(str(base/'verify_cable_frontend.py'))
    mix=runpy.run_path(str(base/'verify_momentum_frontend.py'))
    window=runpy.run_path(str(base/'verify_perf_round_five.py'))['game_window']
    fnv=runpy.run_path(str(base/'verify_lien_khu_frontend.py'))['fnv32']
    if a.artifacts: a.artifacts.mkdir(parents=True,exist_ok=True)
    def suite(_game,env,scratch,_opts,*flags):
        d,x,_=g['connect'](env['DISPLAY'])
        try:
            for english in (False,True): exercise(g,h,mix,window,fnv,game,env,scratch,a.artifacts,english)
        finally: x.XCloseDisplay(d)
    g['run_input']=suite
    sys.argv=[str(front),'--game',str(game),'--xvfb',a.xvfb]
    run()

if __name__=='__main__': main()
