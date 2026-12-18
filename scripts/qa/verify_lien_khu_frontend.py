#!/usr/bin/env python3
"""Actual Liên Khu cover and one E on a contested V8 Workshop board on private Xvfb."""
import argparse
from pathlib import Path
import json
import runpy
import struct
import sys
import time

from PIL import ImageOps

LIGHT=(246,245,220)
TEAL=(113,238,220)
GOLD=(255,199,103)
WATER=(138,227,233)
CTRL,F2,F9,BACK,ENTER=0xffe3,0xffbf,0xffc6,0xff08,0xff0d


def save(im,out,name):
    if out is not None: im.save(out/name)


def fnv32(raw):
    h=2166136261
    for b in raw: h=((h^b)*16777619)&0xffffffff
    return raw+struct.pack('<I',h)


def english_contrast(profile):
    profile.mkdir()
    # V2 codec: explicit EN, high contrast, large text, reduced motion, no
    # flashes, zero audio. Scratch-only settings, not the desktop profile.
    v1=struct.pack('<I11H11BBB',0x52570101,65,68,32,69,340,80,257,258,259,72,82,4,2,7,8,11,15,6,5,13,9,16,24,31)+b'\0'
    raw=fnv32(struct.pack('<I',0x52570201)+fnv32(v1)+bytes((0,0,0,2)))
    (profile/'interface-v2.bin').write_bytes(raw)
    return raw


def workshop_fixture(profile):
    # Same accepted Basin + Cable template obstruction warning as the CPU
    # test; its valve in sparse slot 2 sits on the rail entry at x480.
    folder=profile/'workshop-rooms'; folder.mkdir(parents=True)
    floor=[0]*220
    for x in range(20): floor[180+x]=0 if 8<=x<14 else 1
    d=dict(version=8,cells=floor,devices=[0]*220,spawn=162,exit=177,checkpoint=175,
           switch_cell=-1,gate_cell=-1,mix=True,proof_version=0,checksum_high=0,checksum_low=0,inputs=[],
           author_notes='',goal_echoes=-1,goal_jumps=-1,goal_ticks=-1,goal_checksum_high=0,goal_checksum_low=0,
           water_basins=[0]*6+[165,167,5]+[0]*15,water_valves=[0]*4+[168,1]+[0]*10,
           cable_rails=[168,175,177,4,120]+[0]*25,cable_links=[0]*6+[166,0])
    leaf=folder/'Mixed Cue.json'
    leaf.write_text(json.dumps(d,separators=(',',':')),encoding='utf8')
    return leaf


def real_small(frame,h,width,height):
    return h['expect'](frame,lambda im:im.getpixel((width//2,25))[:3]==(0,0,0)
                      and im.getpixel((width//2,height-25))[:3]==(0,0,0)
                      and max(im.getpixel((width//2,height//2))[:3])>10,
                      f'presented {width}px letterbox')[0]


def chord(key,tap,k):
    key(CTRL,1)
    try: tap(k)
    finally: key(CTRL,0)
    time.sleep(.075)


def cover(g,h,window,game,env,scratch,out):
    def has_cover(im):
        return (h['count'](im,(66,56,494,113),LIGHT)>240
                and h['count'](im,(91,167,408,199),LIGHT)>100
                and h['count'](im,(1000,215,1028,241),LIGHT)>19)
    with window(g,game,env,scratch,scratch/'cover-no-profile',False) as (_p,key,tap,resize,grab):
        f=lambda:grab((0,0,1280,720))
        assert h['count'](f(),(584,100,714,139),LIGHT)>85,'visible optional Liên Khu card missing'
        chord(key,tap,F9)
        native,_=h['expect'](f,has_cover,'Ctrl+F9 Liên Khu cover')
        save(native,out,'district-vi-cover.png')
        # The seven click rows remain fixed; row one has a doorway and
        # row two a lock. Both use silhouette on top of the same dark fill.
        first=native.crop((1000,155,1028,181)); second=native.crop((1000,215,1028,241))
        assert first.tobytes()!=second.tobytes()
        assert h['count'](native,(1000,215,1028,241),LIGHT)>19
        resize(960,680)
        small=real_small(lambda:grab((0,0,960,680)),h,960,680)
        assert h['count'](small,(49,111,415,157),LIGHT)>160
        save(small,out,'district-vi-cover-960.png')
        tap(BACK)
        h['expect'](lambda:grab((0,0,960,680)),lambda im:h['count'](im,(45,150,405,223),LIGHT)>700,
                    'actual Back from resized chapter cover')
        resize(1280,720)
        h['click_at'](g,env,649,145)
        h['expect'](f,has_cover,'mouse opens the same cover')
        # Select a visibly locked slot; even double confirmation cannot
        # introduce a new room or bypass the real prerequisite.
        h['click_at'](g,env,810,227); tap(ENTER)
        locked,_=h['expect'](f,has_cover,'locked room remains in cover')
        save(ImageOps.grayscale(locked),out,'district-locked-gray.png')
        h['click_at'](g,env,804,169)
        # Base first room art features cable trusses/pulleys, but nothing
        # read or leaked the room terrain before entering the actual game.
        stage,_=h['expect'](f,lambda im:h['count'](im,(195,31,560,59),LIGHT)>110 and
                            h['count'](im,(0,157,1280,239),(27,46,61))>790 and not has_cover(im),
                            'actual first room after click')
        save(stage,out,'district-first-world.png')
        assert h['count'](stage,(0,157,1280,239),(27,46,61))>790
    assert not (scratch/'cover-no-profile').exists()
    p=scratch/'en-high-contrast'; raw=english_contrast(p)
    with window(g,game,env,scratch,p) as (_p,key,tap,resize,grab):
        f=lambda:grab((0,0,1280,720))
        chord(key,tap,F9)
        h['expect'](f,has_cover,'English high contrast via explicit settings')
        resize(800,600)
        small=real_small(lambda:grab((0,0,800,600)),h,800,600)
        assert h['count'](small,(40,109,355,148),LIGHT)>135
        save(ImageOps.grayscale(small),out,'district-en-contrast-800.png')
    assert (p/'interface-v2.bin').read_bytes()==raw
    print('PASS LAN14 #15/#17 native: Ctrl+F9 and click, seven rooms, locked stays locked; Vietnamese 960 and explicit English large/high-contrast 800.',flush=True)


def actor_x(im):
    # Floor is y576; the hero's narrow gold belt is directly above ivory
    # legs. The similarly colored valve disc is outside that band.
    xs=[]
    px=im.load()
    for y in range(554,567):
        for x in range(128,568):
            if px[x,y][:3]==GOLD and px[x,y+5][:3]==LIGHT:
                xs.append(x)
    if len(xs)<20: return 0
    xs.sort()
    return xs[len(xs)//2]


def contest(g,h,window,game,env,scratch,out):
    s=scratch/'contested-workshop'; leaf=workshop_fixture(s); raw=leaf.read_bytes()
    with window(g,game,env,scratch,s) as (_p,key,tap,_resize,grab):
        f=lambda:grab((0,0,1280,720))
        tap(F2)
        h['expect'](f,lambda im:h['count'](im,(22,15,581,52),LIGHT)>320,'Workshop renderer')
        chord(key,tap,ord('o'))
        h['expect'](f,lambda im:h['count'](im,(326,173,737,209),LIGHT)>200,'open scratch Workshop room')
        tap(ENTER)
        h['expect'](f,lambda im:h['count'](im,(543,60,788,87),LIGHT)>60,'accepted mixed named fixture')
        tap(ord('t'))
        h['expect'](f,lambda im:121<actor_x(im)<240,'native Test inputs')
        key(ord('d'),1)
        try: h['expect'](f,lambda im:actor_x(im)>=462,'actual walk into overlap of valve and cable')
        finally: key(ord('d'),0)
        time.sleep(.11)
        def focus(im):
            # Static remappable E affordance plus the closed valve's circle
            # and its centered spokes; a cable icon cannot pass both cuts.
            return h['count'](im,(976,226,1220,244),TEAL)>58 and h['count'](im,(946,236,956,242),LIGHT)>5 and h['count'](im,(946,258,956,264),LIGHT)>5
        before,_=h['expect'](f,focus,'the exact one focused Water Valve label/icon')
        x=actor_x(before); assert 440<=x<=515,x
        assert h['count'](before,(405,483,564,511),LIGHT)<38,'obsolete duplicate world prompt'
        save(before,out,'district-actual-valve-winner.png')
        tap(ord('e'))
        after,_=h['expect'](f,lambda im:focus(im) and h['count'](im,(495,539,560,568),WATER)>12,
                            'one actual E opens valve while remaining on original pose')
        time.sleep(.31)
        after2=f()
        assert focus(after2) and abs(actor_x(after2)-x)<3,'the losing cable attach also moved the actor'
        assert h['count'](before,(495,539,560,568),WATER)<5
        save(after,out,'district-win-water-after-e.png')
        save(ImageOps.grayscale(after),out,'district-win-water-gray.png')
    assert leaf.read_bytes()==raw
    print(f'PASS LAN14 #16 native: accepted V8 test at x{x}, overlapping cable and water; exact Water Valve icon, real E opens only the valve, zero actor movement or fixture writes.',flush=True)


def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument('--game',type=Path,required=True); p.add_argument('--xvfb',default='Xvfb'); p.add_argument('--artifacts',type=Path)
    a=p.parse_args(); game=a.game.resolve(strict=True)
    if a.artifacts is not None: a.artifacts.mkdir(parents=True,exist_ok=True)
    here=Path(__file__).resolve().parent; front=here/'verify_frontend.py'
    runner=runpy.run_path(str(front))['main']; g=runner.__globals__
    h=runpy.run_path(str(here/'verify_cable_frontend.py'))
    window=runpy.run_path(str(here/'verify_perf_round_five.py'))['game_window']
    def suite(_game,env,scratch,_unused,*flags):
        d,x,_=g['connect'](env['DISPLAY'])
        try:
            cover(g,h,window,game,env,scratch,a.artifacts)
            contest(g,h,window,game,env,scratch,a.artifacts)
        finally: x.XCloseDisplay(d)
    g['run_input']=suite
    sys.argv=[str(front),'--game',str(game),'--xvfb',a.xvfb]
    runner()


if __name__=='__main__': main()
