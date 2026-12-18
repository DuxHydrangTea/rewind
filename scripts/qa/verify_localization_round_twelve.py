#!/usr/bin/env python3
"""Exercise exact Rewind language, save visuals, and no-write mismatch in private Xvfb."""
import argparse
import hashlib
from pathlib import Path
import runpy
import shlex
import struct
import subprocess
import sys

LIGHT=(246,245,220)
TEAL=(113,238,220)
GOLD=(255,199,103)
F1,F2,F10,BACK,ENTER=0xffbe,0xffbf,0xffc7,0xff08,0xff0d
HUB_TEXT=(87,243,698,292)
THUMB=(487,238,567,291)
HEAD=(309,164,950,206)


def save(im,out,name):
    if out is not None: im.save(out/name)


def manifest(p):
    return {f.relative_to(p):hashlib.sha256(f.read_bytes()).hexdigest() for f in p.rglob('*') if f.is_file()}


def color_mask(h,im,box,color):
    return bytes(c[:3]==color for c in h['pixels'](im.crop(box)))


def posed_resize(h,grab,width,height):
    image,_=h['expect'](lambda:grab((0,0,width,height)),
                         lambda im:im.getpixel((width//2,20))[:3]==(0,0,0) and im.getpixel((width//2,height-20))[:3]==(0,0,0)
                          and max(im.getpixel((width//2,height//2))[:3])>10,
                         f'Raylib presented letterbox at {width}px')
    return image


def locale(g,h,window,game,env,scratch,out):
    profile=scratch/'new-language'; profile.mkdir()
    with window(g,game,env,scratch,profile) as (_p,_key,tap,resize,grab):
        def f(): return grab((0,0,1280,720))
        initial=f()
        vi=color_mask(h,initial,HUB_TEXT,TEAL)
        assert sum(vi)>145 and manifest(profile)=={}
        for width,height in ((960,680),(800,600)):
            resize(width,height)
            small=posed_resize(h,grab,width,height)
            # The accented line sits in the logical rectangle transformed by letterboxing.
            scale=width/1280
            off=(height-720*scale)/2
            box=(int(86*scale),int(off+245*scale),int(680*scale),int(off+289*scale))
            assert h['count'](small,box,TEAL)>50
            save(small,out,f'fresh-vi-{width}.png')
        resize(1280,720)
        tap(F2)
        editor,_=h['expect'](f,lambda im:h['count'](im,(23,20,600,53),LIGHT)>500,'localized Workshop')
        save(editor,out,'vi-workshop.png')
        tap(F2)
        h['expect'](f,lambda im:color_mask(h,im,HUB_TEXT,TEAL)==vi,'Vietnamese Hub after Workshop')
        tap(F1)
        h['expect'](f,lambda im:h['count'](im,(171,50,620,98),LIGHT)>290,'Settings title')
        save(f(),out,'vi-settings.png')
        h['click_at'](g,env,746,510)  # Explicit English choice, not the selected VI pill.
        file=profile/'interface-v3.bin'
        h['expect'](f,lambda _im:file.is_file(),'explicit English persisted')
        tap(F1)
        english,_=h['expect'](f,lambda im:sum(color_mask(h,im,HUB_TEXT,TEAL))>145 and color_mask(h,im,HUB_TEXT,TEAL)!=vi,'English in the real Hub')
        en=color_mask(h,english,HUB_TEXT,TEAL)
        save(english,out,'en-selected.png')
        original=manifest(profile)
        stamp=file.stat()
    with window(g,game,env,scratch,profile) as (_p,_key,_tap,_resize,grab):
        restarted=grab((0,0,1280,720))
        assert color_mask(h,restarted,HUB_TEXT,TEAL)==en and manifest(profile)==original
        st=file.stat()
        assert (st.st_ino,st.st_mtime_ns)==(stamp.st_ino,stamp.st_mtime_ns)
        save(restarted,out,'en-restart.png')
    # Valid older v1 settings with the language bit explicitly clear.
    leaf=scratch/'legacy-english'/'interface-v1.bin'
    leaf.parent.mkdir()
    wire=struct.pack('<I11H11BBB',0x52570101,65,68,32,69,340,80,257,258,259,72,82,4,2,7,8,11,15,6,5,13,9,16,24,24)+b'\0'
    checksum=2166136261
    for x in wire: checksum=((checksum^x)*16777619)&0xffffffff
    saved=wire+struct.pack('<I',checksum)
    leaf.write_bytes(saved)
    stamp=leaf.stat()
    with window(g,game,env,scratch,leaf.parent) as (_p,_key,_tap,_resize,grab):
        assert color_mask(h,grab((0,0,1280,720)),HUB_TEXT,TEAL)==en
    st=leaf.stat()
    assert (st.st_ino,st.st_mtime_ns)==(stamp.st_ino,stamp.st_mtime_ns)
    assert leaf.read_bytes()==saved and list(leaf.parent.iterdir())==[leaf]
    print('PASS R12 #14–15: fresh Vietnamese at 960/800, localized Workshop/settings, selected English persists, explicit v1 English preserved without rewriting either file.',flush=True)


def save_art(g,h,window,game,legacy,env,scratch,out):
    def fixture(p,exe):
        leaf=p/'campaign-suspend'/'standard'/'latest.suspend'
        leaf.parent.mkdir(parents=True)
        subprocess.run([str(exe),'--fixture-suspend',str(leaf),'1'],env=env|{'REWIND_SAVE_DIR':''},check=True,timeout=12)
        return leaf
    ready=scratch/'ready-profile'
    fixture(ready,game)
    with window(g,game,env,scratch,ready) as (_p,_key,tap,_resize,grab):
        f=lambda:grab((0,0,1280,720))
        im,_=h['expect'](f,lambda a:h['count'](a,THUMB,TEAL)>72,'verified-ready arch thumbnail')
        save(im,out,'vi-verified-continue.png')
        tap(F10)
        h['expect'](f,lambda a:h['count'](a,THUMB,TEAL)<42 and h['count'](a,(199,32,558,59),LIGHT)>95,'real Continue into current verified room')
        tap(ord('p'))
        pause,_=h['expect'](f,lambda a:h['count'](a,(47,174,74,195),LIGHT)>24,'Pause Save icon')
        save(pause,out,'vi-pause-save.png')
    source=scratch/'obsolete-profile'; leaf=fixture(source,legacy if legacy is not None else game)
    if legacy is None:
        # Unknown old build fallback. A known predecessor is supplied by the release gate.
        fnv=runpy.run_path(str(Path(__file__).with_name('verify_suspend_mismatch_frontend.py')))['fnv']
        wire=bytearray(leaf.read_bytes()); assert wire[:4]==b'RSC1'
        wire[24]^=1
        wire[72:80]=fnv(wire[80:],fnv(wire[:72])).to_bytes(8,'little')
        leaf.write_bytes(wire)
    before=manifest(source)
    with window(g,game,env,scratch,source) as (_p,_key,tap,resize,grab):
        f=lambda:grab((0,0,1280,720))
        issue=f()
        assert h['count'](issue,THUMB,TEAL)<43,'unverified save has a success thumbnail'
        tap(F10)
        issue,_=h['expect'](f,lambda im:h['count'](im,HEAD,GOLD)>225,'real mismatch warning')
        assert h['count'](issue,(307,165,339,199),GOLD)>24,'warning silhouette missing'
        if legacy is not None:
            assert h['count'](issue,(305,282,920,311),TEAL)>75,'known version/source row absent'
        resize(960,680)
        small=posed_resize(h,grab,960,680)
        warning=(229,193,253,221)  # Warning glyph, not ambient gold in the menu.
        assert h['count'](small,warning,GOLD)>15
        save(small,out,'vi-migration-read-only-960.png')
        # Remain in the confirmed 960px viewport while exercising Back.
        # A second ConfigureNotify here can discard the first key edge.
        for attempt in range(3):
            tap(BACK)
            try:
                h['expect'](lambda:grab((0,0,960,680)),lambda im:h['count'](im,warning,GOLD)<8,
                            'Back closes warning',timeout=.7)
                break
            except AssertionError:
                if attempt==2: raise
        assert manifest(source)==before
    assert manifest(source)==before
    print('PASS R12 #16–17: actual verified Continue thumbnail and Pause Save icon; warning has no false thumbnail, Back leaves predecessor bytes unchanged.',flush=True)


def replay(g,h,window,game,env,scratch,out):
    tape=scratch/'localization.rewind'
    subprocess.run([str(game),'--fixture-replay',str(tape)],env=env|{'REWIND_SAVE_DIR':''},check=True,timeout=12)
    data=tape.read_bytes()
    shim=scratch/'replay-ui'
    shim.write_text('#!/bin/sh\nexec '+shlex.quote(str(game))+' --replay '+shlex.quote(str(tape))+'\n'); shim.chmod(0o700)
    profile=scratch/'viewer-unwritten'
    with window(g,shim,env,scratch,profile,False) as (_p,_k,tap,_r,grab):
        f=lambda:grab((0,0,1280,720))
        card,_=h['expect'](f,lambda im:h['count'](im,(363,153,924,213),LIGHT)>600,'Vietnamese replay verification card')
        save(card,out,'vi-replay-preflight.png')
        tap(ENTER)
        watch,_=h['expect'](f,lambda im:h['count'](im,(32,22,402,55),TEAL)>175,'Vietnamese offline viewer')
        save(watch,out,'vi-replay-player.png')
    assert tape.read_bytes()==data and not profile.exists()
    print('PASS R12 #15: native Vietnamese offline replay preflight and playback; tape unchanged and no profile created.',flush=True)


def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--game',required=True,type=Path)
    parser.add_argument('--legacy',type=Path,help='Optional exact LAN10/LAN11 binary for known-version preview')
    parser.add_argument('--xvfb',default='Xvfb')
    parser.add_argument('--artifacts',type=Path)
    args=parser.parse_args()
    game=args.game.resolve(strict=True); legacy=args.legacy.resolve(strict=True) if args.legacy else None
    if args.artifacts is not None: args.artifacts.mkdir(parents=True,exist_ok=True)
    here=Path(__file__).resolve().parent
    frontend=here/'verify_frontend.py'
    runner=runpy.run_path(str(frontend))['main']; g=runner.__globals__
    h=runpy.run_path(str(here/'verify_cable_frontend.py'))
    window=runpy.run_path(str(here/'verify_perf_round_five.py'))['game_window']
    def suite(_game,env,scratch,_unused,*flags):
        # Keep one client connected to prevent Xvfb resetting between windows.
        d,x,_=g['connect'](env['DISPLAY'])
        try:
            locale(g,h,window,game,env,scratch,args.artifacts)
            save_art(g,h,window,game,legacy,env,scratch,args.artifacts)
            replay(g,h,window,game,env,scratch,args.artifacts)
        finally: x.XCloseDisplay(d)
    g['run_input']=suite
    sys.argv=[str(frontend),'--game',str(game),'--xvfb',args.xvfb]
    runner()


if __name__=='__main__':
    main()
