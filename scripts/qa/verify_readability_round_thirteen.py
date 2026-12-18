#!/usr/bin/env python3
"""Actual 960/800 Ga Gió, focus/lock marks and live echo edge on private Xvfb."""
import argparse
import math
from pathlib import Path
import runpy
import sys
import time

from PIL import ImageOps

ENTER,TAB,F12,BACK=0xff0d,0xff09,0xffc9,0xff08
TEAL=(113,238,220)
LIGHT=(246,245,220)
TAG=(90,392,268,414)
FOCUS=(77,314,101,343)
ROOM_X,ROOM_Y=783,385  # Ga Gió room seven, lower right.


def logical(bounds,width,height):
    x0,y0,x1,y1=bounds
    z=min(width/1280,height/720)
    ox=(width-1280*z)*.5
    oy=(height-720*z)*.5
    return (math.floor(ox+x0*z),math.floor(oy+y0*z),math.ceil(ox+x1*z),math.ceil(oy+y1*z))


def luma(im,box,at=161):
    gray=ImageOps.grayscale(im.crop(box))
    data=gray.get_flattened_data() if hasattr(gray,'get_flattened_data') else gray.getdata()
    n=gray.width
    found=[i for i,p in enumerate(data) if p>=at]
    return (len(found),max(found)//n-min(found)//n+1) if found else (0,0)


def snapshot(im,out,name):
    if out is not None: im.save(out/name)


def exercise(g,h,window,game,env,scratch,out,before=False):
    stats={}
    lbl='before' if before else 'after'
    with window(g,game,env,scratch,scratch/f'no-profile-{lbl}',False) as (_proc,key,tap,resize,grab):
        def frame(): return grab((0,0,1280,720))
        def small(width,height):
            resize(width,height)
            im,_=h['expect'](lambda:grab((0,0,width,height)),
              lambda im: im.getpixel((width//2,18))[:3]==(0,0,0) and im.getpixel((width//2,height-18))[:3]==(0,0,0)
                         and max(im.getpixel((width//2,height//2))[:3])>10,
              f'real {width}px letterboxed texture presented')
            return im
        def click(x,y): h['click_at'](g,env,x,y)
        for width,height in ((960,680),(800,600)):
            im=small(width,height)
            stats[width]=luma(im,logical(TAG,width,height),158)
            snapshot(im,out,f'{lbl}-hub-{width}.png')
        resize(1280,720)
        hub,_=h['expect'](frame,lambda im:luma(im,(170,106,563,204),170)[0]>2500,'full Hub before shortcuts')
        stats['focus']=luma(hub,FOCUS,186)[0]
        tap(TAB)
        practice,_=h['expect'](frame,lambda im:luma(im,(54,100,610,166),165)[0]>800,'actual Practice room picker')
        snapshot(practice,out,f'{lbl}-practice.png')
        if not before:
            assert luma(practice,(81,244,109,271),185)[0]>28,'selected focus corners missing'
            assert luma(practice,(343,286,375,323),185)[0]>65,'locked card lacks a recognizable light shackle/body'
            snapshot(ImageOps.grayscale(practice),out,'after-practice-gray.png')
        tap(TAB)
        h['expect'](frame,lambda im:luma(im,(170,106,563,204),170)[0]>2500,'back to Hub')
        tap(F12)
        picker,_=h['expect'](frame,lambda im:luma(im,(65,106,520,166),165)[0]>640,'actual Ga Gió picker')
        if not before:
            x,y=ROOM_X,ROOM_Y
            # Both title lines fit the same 270x128 box; its icon, tag, & click map don't move.
            assert luma(picker,(x+15,y+47,x+239,y+76),173)[0]>100
            assert luma(picker,(x+15,y+76,x+239,y+101),173)[0]>100,'long Vietnamese title failed to reach the second row'
            assert luma(picker,(x+249,y+55,x+267,y+101),173)[0]==0,'name spills past title lanes'
        for width,height in ((960,680),(800,600)):
            im=small(width,height)
            snapshot(im,out,f'{lbl}-wind-{width}.png')
        if not before:
            # Physical 800px coordinates for room 7 using the letterbox inverse.
            click(574,356)
            h['expect'](lambda:grab((0,0,800,600)),lambda im:luma(im,(126,89,317,114),166)[0]>120,
                        'resized room 7 is still clickable')
        resize(1280,720)
        # Restart with a separate clean launch so the old Wind shortcut cannot
        # carry a selected card or practice state into the baseline echo case.
    with window(g,game,env,scratch,scratch/f'no-echo-profile-{lbl}',False) as (_proc,key,tap,_resize,grab):
        f=lambda:grab((0,0,1280,720))
        tap(ENTER)
        key(ord('d'),1)
        try: h['expect'](f,lambda im:g['sample'](im)[2],'actual thorn death rewinds',timeout=5)
        finally: key(ord('d'),0)
        im,_=h['expect'](f,lambda im:(not g['sample'](im)[2]) and g['sample'](im)[3]==4 and g['sample'](im)[4]>12,
                         'actual live echo after rewind')
        cols=[x for x in range(334,412) if im.getpixel((x,513))[:3]==TEAL]
        assert len(cols)>=15
        x=(cols[0]+cols[-1])//2
        stats['echo_y2']=luma(im,(x-11,514,x+12,516),210)[0]
        stats['echo_col']=x
        snapshot(im,out,f'{lbl}-actual-echo.png')
        if not before:
            assert stats['echo_y2']>=35,'ivory footing lane missing immediately beneath teal edge'
            assert ImageOps.grayscale(im).getpixel((x,517))<75,'dark contour missing'
    return stats


def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--game',type=Path,required=True)
    parser.add_argument('--before',type=Path,help='Optional exact predecessor binary for A/B')
    parser.add_argument('--xvfb',default='Xvfb')
    parser.add_argument('--artifacts',type=Path)
    args=parser.parse_args()
    game=args.game.resolve(strict=True)
    before=args.before.resolve(strict=True) if args.before else None
    if args.artifacts is not None: args.artifacts.mkdir(parents=True,exist_ok=True)
    here=Path(__file__).resolve().parent
    front=here/'verify_frontend.py'
    runner=runpy.run_path(str(front))['main']; g=runner.__globals__
    h=runpy.run_path(str(here/'verify_cable_frontend.py'))
    window=runpy.run_path(str(here/'verify_perf_round_five.py'))['game_window']
    def suite(_game,env,scratch,_unused,*flags):
        d,x,_=g['connect'](env['DISPLAY'])
        try:
            old=exercise(g,h,window,before,env,scratch,args.artifacts,True) if before else None
            new=exercise(g,h,window,game,env,scratch,args.artifacts)
            for width in (960,800):
                assert new[width][1]>=8,(width,new[width])
                if old is not None: assert new[width][0]>old[width][0]+30,(width,new[width],old[width])
            if old is not None:
                assert new['focus']>old['focus']+24 and new['echo_y2']>old['echo_y2']+28,(new,old)
            print(f'PASS R13 native #14–17: 960/800 text, selection/lock in grayscale, wrapped room still clickable, actual rewind/standable edge. Before={old}; after={new}.',flush=True)
        finally: x.XCloseDisplay(d)
    g['run_input']=suite
    sys.argv=[str(front),'--game',str(game),'--xvfb',args.xvfb]
    runner()


if __name__=='__main__':
    main()
