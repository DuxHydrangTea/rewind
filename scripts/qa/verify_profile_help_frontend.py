"""Run F6 through the normal executable, isolated X only and scratch saves."""
import argparse
import hashlib
from pathlib import Path
import runpy, subprocess, sys, time

parser=argparse.ArgumentParser(description=__doc__)
parser.add_argument("--game",required=True,type=Path)
parser.add_argument("--xvfb",default="Xvfb")
args=parser.parse_args()
repo=Path(__file__).resolve().parents[2]
game=args.game.resolve(strict=True)
xvfb=args.xvfb
front = repo/'scripts/qa/verify_frontend.py'
module = runpy.run_path(str(front))["main"]
g = module.__globals__
win = runpy.run_path(str(repo/'scripts/qa/verify_perf_round_five.py'))["game_window"]
gold = (255,199,103)
back = 0xFF08
enter = 0xFF0D
f6 = 0xFFC3
right = 0xFF53

def count(im,box,c):
    crop=im.crop(box)
    pixels=getattr(crop,"get_flattened_data",crop.getdata)
    return sum(p[:3]==c for p in pixels())

def check(_,env,scratch,artifacts,*flags):
    profile=scratch/'qa-save'; profile.mkdir()
    sentinel=profile/'sentinel'
    sentinel.write_bytes(b'isolated qa, no touching default')
    def inventory():
        return {p.relative_to(profile):hashlib.sha256(p.read_bytes()).hexdigest() for p in profile.rglob('*') if p.is_file()}
    before=inventory()
    version=subprocess.check_output([str(game),'--version'],text=True,env=env|{'REWIND_SAVE_DIR':''})
    assert version.split()==['Rewind','rewind-lan-6'], version
    with win(g,game,env,scratch,profile) as (p,key,tap,resize,grab):
        def capture():
            return grab((0,0,1280,720))
        def is_help(im):
            edge=im.crop((145,43,780,48))
            colors=getattr(edge,"get_flattened_data",edge.getdata)
            outlined=sum(50<=col[0]<95 and 120<=col[1]<=170 and 110<=col[2]<=170 for col in colors())
            return outlined>500 and count(im,(165,67,440,100),gold)>900
        def backdrop(im):
            return im.crop((84,125,970,635)).tobytes()
        assert not is_help(capture())
        tap(f6)
        hidden=capture()
        assert is_help(hidden), 'F6 did not open from the hub'
        ident=(169,168,1010,271)
        tap(enter)
        shown=capture()
        assert is_help(shown) and shown.crop(ident).tobytes()!=hidden.crop(ident).tobytes()
        tap(enter)
        assert capture().crop(ident).tobytes()==hidden.crop(ident).tobytes(), 'Hide did not fully restore masking'
        tap(right)
        tap(right)
        tap(enter)
        guide=capture()
        assert is_help(guide) and count(guide,(160,345,199,565),gold)>35, 'rollback steps not visible'
        resize(960,680)
        panel960=grab((0,0,960,680))
        y=int((680-720*0.75)/2)
        assert count(panel960,(120,y+48,301,y+76),gold)>80, 'help title clipped/missing at 960'
        resize(1280,720)
        assert is_help(capture())
        tap(back)
        assert not is_help(capture())
        assert inventory()==before, 'Hub help changed scratch profile'
        tap(enter)
        time.sleep(.15)
        tap(ord('p'))
        before=inventory()  # normal Campaign may log a journey visit
        paused=capture()
        assert count(paused,(40,36,220,70),(246,245,220))>80, 'pause panel not visible'
        tap(f6)
        assert is_help(capture()), 'F6 did not open while paused'
        for sym in (ord('d'),ord(' '),ord('r'),0xFFBF,ord('t')):
            tap(sym)
        assert is_help(capture()), 'background input escaped profile modal'
        tap(back)
        assert not is_help(capture()) and backdrop(paused)==backdrop(capture()), 'closing F6 changed gameplay/clock/camera'
        tap(ord('p'))
        assert count(capture(),(40,36,220,70),(246,245,220))<80, 'could not resume play'
        assert p.poll() is None
    assert inventory()==before
    print('PASS actual normal executable: F6 Hub/Pause, reveal/mask, safe rollback tab, 960px letterbox, input blocked in Pause and exact paused scene; scratch files unchanged.',flush=True)

g['run_input']=check
sys.argv=[str(front),'--game',str(game),'--xvfb',xvfb]
module()
