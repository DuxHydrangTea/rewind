"""Private Xvfb subtest: generate an RPK, clear its first room, export and view its exact replay."""
from collections import Counter, deque
import shlex
import subprocess
import time

GOLD=(255,199,103)
TEAL=(113,238,220)
LIGHT=(246,245,220)

def colors(im,box,c):
    return sum(p[:3]==c for p in im.crop(box).get_flattened_data())

def actor(im):
    # Only amber waist pixels with ivory coat directly beneath, in field left of portal.
    x0,y0,x1,y1=23,399,699,600
    crop=im.crop((x0,y0,x1,y1)); w=x1-x0
    pts=[]
    for i,c in enumerate(crop.get_flattened_data()):
        if c[:3]!=GOLD: continue
        x,y=x0+i%w,y0+i//w
        if y+5<y1 and im.getpixel((x,y+5))[:3]==LIGHT: pts.append((x,y))
    if len(pts)<10: return None
    xx=max(Counter(x for x,y in pts),key=lambda x:sum(abs(a-x)<7 for a,b in pts))
    ys=sorted(y for x,y in pts if abs(xx-x)<9)
    return xx,ys[len(ys)//2]

def wait(frame,accept,label,timeout=3,art=None):
    end=time.monotonic()+timeout
    im=None
    while time.monotonic()<end:
        im=frame()
        value=accept(im)
        if value: return value
        time.sleep(.015)
    if im is not None and art is not None:
        im.save(art/('failure-'+label.replace(' ','-')+'.png'))
    raise AssertionError(label)

def native_import(g,win,game,env,scratch,art):
    prof=scratch/"import-profile"
    prof.mkdir()
    sample=scratch/"fixture.rpk"
    empty=env|{"REWIND_SAVE_DIR":""}
    subprocess.run([str(game),"--fixture-pack",str(sample)],env=empty,check=True,timeout=20)
    layout=sample.read_bytes()
    def wrapper(name,*options):
        path=scratch/name
        command=" ".join(shlex.quote(str(i)) for i in (game,*options))
        path.write_text("#!/bin/sh\nexec "+command+"\n")
        path.chmod(0o700)
        return path
    cmd=wrapper("native-pack-entry","--pack",sample)
    with win(g,cmd,env,scratch,prof) as (proc,key,tap,resize,grab):
        def frame(): return grab((0,0,1280,720))
        first=frame()
        assert colors(first,(443,101,660,139),TEAL)>110
        if art is not None: first.save(art/"native-imported-cover.png")
        tap(0xFF0D)
        wait(frame,actor,"starting hero")
        key(ord("d"),1)
        try:
            wait(frame,lambda im:colors(im,(405,665,875,669),GOLD)>38 or colors(im,(405,665,875,669),TEAL)>38,
                 "first echo and rewind")
        finally: key(ord("d"),0)
        wait(frame,lambda im:p if (p:=actor(im)) and p[0]<140 else None,"return to recorded shore")
        time.sleep(.25)
        key(ord("d"),1)
        try:
            wait(frame,lambda im:a if (a:=actor(im)) and a[0]>=362 else None,"walk to launch")
        finally: key(ord("d"),0)
        key(0x20,1);key(ord("d"),1)
        try:
            wait(frame,lambda im:a if (a:=actor(im)) and a[0]>=426 else None,"reach above echo")
        finally: key(ord("d"),0)
        try:
            track=deque(maxlen=3)
            def landed(im):
                a=actor(im)
                if a and 419<=a[0]<=472 and 506<=a[1]<=518:
                    track.append(a)
                    if len(track)==3 and max(p[1] for p in track)-min(p[1] for p in track)<=2:
                        return a
                else: track.clear()
            wait(frame,landed,"land on the echo")
        finally: key(0x20,0)
        if art is not None: frame().save(art/"native-imported-echo.png")
        time.sleep(.125)
        key(0x20,1);key(ord("d"),1)
        try:
            wait(frame,lambda im:a if (a:=actor(im)) and a[0]>=563 else None,"jump from echo onto ledge")
        finally:
            key(0x20,0)
        try:
            wait(frame,lambda im:colors(im,(301,175,740,211),GOLD)>600,"room clear result",5)
        finally:
            key(ord("d"),0)
        if art is not None: frame().save(art/"native-imported-result.png")
        tap(0xFFC3)
        wait(frame,lambda im:list(prof.rglob("replays/*.rewind")),"F6 local exact pack tape")
        tape=list(prof.rglob("replays/*.rewind"))[0]
    recorded=tape.read_bytes()
    assert recorded[:8]==bytes([82,80,82,49,1,0,5,0]),"wrong native replay scope"
    assert sum(bool(command&4) for command in recorded[112:])==2,"expected exactly two jump presses in the verified tape"
    def profile_contents():
        return {p.relative_to(prof).as_posix():p.read_bytes()
                for p in prof.rglob("*") if p.is_file()}
    before=profile_contents()
    assert len(before)==2 and all(name.startswith("pack-runs/") for name in before),before.keys()
    out=subprocess.check_output([str(game),"--verify-pack-replay",str(tape),str(sample)],env=empty,text=True,timeout=20)
    assert "room 1" in out and "no profile changes" in out,out
    with win(g,wrapper("native-pack-viewer","--pack-replay",tape,sample),env,scratch,prof,allow_profile=False) as (proc,_,tap,_,grab):
        tap(0x20)
        im=grab((0,0,1280,720))
        assert proc.poll() is None and max(im.getpixel((640,360))[:3])>0
        if art is not None: im.save(art/"native-imported-viewer.png")
    assert sample.read_bytes()==layout and tape.read_bytes()==recorded and profile_contents()==before
    print("PASS native RPK import, one echo/two jump clear, F6 certified RPR tape and read-only graphical replay.",flush=True)
