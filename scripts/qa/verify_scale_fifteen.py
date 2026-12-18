#!/usr/bin/env python3
"""LAN 15 scale benchmark: serial fenced trials and render-target accounting.

Run on Linux from any directory. Starts a private Xvfb and uses isolated
HOME/XDG paths and a sentinel save profile. No game opens on the desktop.
The metric is wall time through draw/present plus the GL completion fence,
not GPU-only time, CPU cycles, or realtime FPS.
"""
import argparse
from contextlib import contextmanager
import hashlib
import json
import math
import os
from pathlib import Path
import re
import select
import statistics
import subprocess
import tempfile
import time

SCALES=(100,75,50)
LOGICAL=(1280,720)
BUDGET_MS=16.7
ORDERS=((100,75,50),(75,50,100),(50,100,75))
ACK=re.compile(r"^RENDER_SCALE benchmark requested=(\d+) actual=(\d+) "
               r"world=(\d+)x(\d+) hud=(\d+)x(\d+) alloc_ok=(\d+) alloc_fail=(\d+)(?: .*)?$",re.M)
HEADER=re.compile(r"^(\d+) warmup / (\d+) measured frames, hidden drawing, "
                  r"FPS limiter OFF; GL completion fence: true$",re.M)
DENSE=re.compile(r"^LAST RETURN dense renderer: (\d+) visible echoes \+ (\d+) fading, "
                 r"(\d+) ambient \+ (\d+) shatter particles$",re.M)
SAMPLES=re.compile(r"^RENDER_SCALE_SAMPLES (.+)$",re.M)
SLOW=re.compile(r"^Above 16\.7ms: (\d+)/(\d+) \(",re.M)
AGGREGATE=re.compile(r"^wall ms/frame: p50 ([0-9.]+) \| p95 ([0-9.]+) \|",re.M)
SOAK=re.compile(r"^RENDER_SCALE soak(?: .*)?$",re.M)


class Check_Failed(RuntimeError):
    pass


def check(value,message):
    if not value:
        raise Check_Failed(message)


def one(pattern,stdout,label):
    found=list(pattern.finditer(stdout))
    check(len(found)==1,f"Expected one {label}, got {len(found)}:\n{stdout[-2400:]}")
    return found[0]


def run(args,env,cwd,timeout=150):
    p=subprocess.run([str(a) for a in args],env=env,cwd=cwd,capture_output=True,text=True,
                     encoding="utf-8",errors="replace",timeout=timeout)
    check(p.returncode==0,f"{p.args}: exit {p.returncode}\n{p.stdout[-1800:]}\n{p.stderr[-1800:]}")
    return p.stdout


def tree(root):
    stamp={".":root.stat().st_mtime_ns}
    for p in root.rglob("*"):
        k=p.relative_to(root).as_posix()
        if p.is_dir() and not p.is_symlink():
            stamp[k]=p.stat().st_mtime_ns
        elif p.is_file() and not p.is_symlink():
            info=p.stat()
            stamp[k]=(info.st_ino,info.st_mode,info.st_mtime_ns,hashlib.sha256(p.read_bytes()).hexdigest())
        else:
            raise Check_Failed("Unexpected special entry in disposable profile: "+k)
    return stamp


@contextmanager
def private_display(xvfb,scratch):
    save=scratch/"profile"
    save.mkdir(mode=0o700)
    (save/"sentinel").write_bytes(b"Disposable LAN 15 QA profile; game must not edit it.\n")
    home=scratch/"home"
    home.mkdir(mode=0o700)
    runtime=scratch/"runtime"
    runtime.mkdir(mode=0o700)
    alsa=scratch/"asound.conf"
    alsa.write_text("pcm.!default { type null }\nctl.!default { type hw card 99 }\n",encoding="utf-8")
    env={k:v for k,v in os.environ.items()
         if not (k in {"DISPLAY","WAYLAND_DISPLAY","XAUTHORITY","LIBGL_DRIVER_OVERRIDE","GALLIUM_DRIVER",
                       "__GL_SYNC_TO_VBLANK","REWIND_EDITOR_VERIFY_DIR"}
                 or k.startswith(("MESA_","REWIND_")))}
    env.update(HOME=str(home),REWIND_SAVE_DIR=str(save),XDG_RUNTIME_DIR=str(runtime),
               XDG_CONFIG_HOME=str(scratch/"config"),XDG_DATA_HOME=str(scratch/"data"),
               XDG_CACHE_HOME=str(scratch/"cache"),XDG_STATE_HOME=str(scratch/"state"),
               ALSA_CONFIG_PATH=str(alsa),PULSE_SERVER=f"unix:{scratch/'no-pulse'}",
               PIPEWIRE_REMOTE="rewind-qa-no-pipewire",MESA_SHADER_CACHE_DISABLE="true",
               LIBGL_ALWAYS_SOFTWARE="1",vblank_mode="0",LC_ALL="C")
    rd,wr=os.pipe()
    with (scratch/"xvfb.log").open("wb") as log:
        try:
            x=subprocess.Popen([xvfb,"-displayfd",str(wr),"-screen","0","1600x1000x24",
                                "+extension","GLX","-nolisten","tcp"],
                               pass_fds=(wr,),env=env,stdout=log,stderr=subprocess.STDOUT)
        finally:
            os.close(wr)
        try:
            check(bool(select.select([rd],[],[],8)[0]),"Private Xvfb did not start.")
            display=os.read(rd,32).decode("ascii","strict").strip()
            check(display.isdecimal() and x.poll() is None,"Private Xvfb failed before display assignment.")
            env["DISPLAY"]=":"+display
            yield env,save
        finally:
            os.close(rd)
            if x.poll() is None:
                x.terminate()
                try:
                    x.wait(timeout=6)
                except subprocess.TimeoutExpired:
                    x.kill()
                    x.wait(timeout=6)


def backend(glxinfo,env,scratch):
    gl=run([glxinfo,"-B"],env,scratch,timeout=12)
    out={}
    for field in ("direct rendering","OpenGL vendor string","OpenGL renderer string","OpenGL version string"):
        m=re.search(r"^"+re.escape(field)+r":\s*(.+)$",gl,re.M)
        check(m is not None,f"GLX probe did not report {field}:\n{gl}")
        out[field]=m[1].strip()
    return out


def parse_benchmark(stdout,requested):
    req,actual,w,h,uiw,uih,ok,fail=map(int,one(ACK,stdout,"native render-target acknowledgement").groups())
    warm,n=map(int,one(HEADER,stdout,"uncapped/fenced frame header").groups())
    workload=tuple(map(int,one(DENSE,stdout,"native dense workload").groups()))
    check(req==actual==requested,f"Requested {requested}%, native renderer used {actual}%.")
    check((w,h)==tuple(x*requested//100 for x in LOGICAL),f"Wrong actual world dimensions: {w}x{h}.")
    check((uiw,uih)==LOGICAL,f"HUD was scaled: {uiw}x{uih}.")
    check(fail==0 and (requested==100 or ok>0),"A timed sample fell back instead of using its measured target.")
    check(warm>=30 and n>=100 and workload==(12,1,42,32),
          f"Unexpected workload or insufficient samples: {workload}, {warm} warmed, {n} timed.")
    try:
        values=[float(v) for v in one(SAMPLES,stdout,"measured wall-ms stream")[1].split()]
    except ValueError as ex:
        raise Check_Failed("Invalid raw wall-time sample.") from ex
    check(len(values)==n and all(math.isfinite(v) and v>0 for v in values),"Missing or invalid raw wall-time samples.")
    native_k,native_n=map(int,one(SLOW,stdout,"native frame budget counts").groups())
    check(native_n==n and native_k==sum(v>BUDGET_MS for v in values),"Raw samples disagree with native threshold count.")
    return dict(scale=requested,world=[w,h],hud=[uiw,uih],warmup=warm,frames=n,
                scene=list(workload),alloc_ok=ok,alloc_fail=fail,samples_ms=values)


def summarize(values):
    ordered=sorted(values)
    n=len(ordered)
    check(n>0,"No samples.")
    count=sum(ms>BUDGET_MS for ms in ordered)
    return dict(frames=n,p50_ms=statistics.median(ordered),p95_ms=ordered[math.ceil(.95*n)-1],
                slower=count,slower_pct=100.0*count/n)


def legacy_trial(game,env,scratch,lap):
    text=run([game,"--benchmark"],env,scratch)
    warm,n=map(int,one(HEADER,text,"legacy uncapped/fenced frame header").groups())
    workload=tuple(map(int,one(DENSE,text,"legacy dense workload").groups()))
    k,n2=map(int,one(SLOW,text,"legacy budget counts").groups())
    p50,p95=map(float,one(AGGREGATE,text,"legacy aggregate sample").groups())
    check(workload==(12,1,42,32) and n==n2 and 0<=k<=n and 0<p50<=p95,
          "Legacy baseline failed the comparable default renderer checks.")
    out=dict(lap=lap+1,warmup=warm,frames=n,scene=list(workload),p50_ms=p50,p95_ms=p95,slower=k)
    print(f"Trial {lap+1} LAN14 full / native aggregate only: {p50:.3f} p50, "
          f"{p95:.3f} p95, {k}/{n} >{BUDGET_MS}ms",flush=True)
    return out


def trials(game,env,scratch,repeat,pause,old=None):
    result,legacy=[],[]
    for lap in range(repeat):
        slate=list(ORDERS[lap%len(ORDERS)])
        if old is not None:
            slate.insert(lap%4,None)
        for slot,scale in enumerate(slate):
            if pause and (lap or slot):
                time.sleep(pause)
            if scale is None:
                legacy.append(legacy_trial(old,env,scratch,lap))
                continue
            metrics=parse_benchmark(run([game,"--benchmark","--scale",scale],env,scratch),scale)
            metrics.update(lap=lap+1,order=slot+1)
            if result:
                for field in ("hud","warmup","frames","scene"):
                    check(metrics[field]==result[0][field],f"Benchmark workload changed within the study: {field}.")
            result.append(metrics)
            s=summarize(metrics["samples_ms"])
            print(f"Trial {lap+1}.{slot+1} {scale:3d}%: {s['p50_ms']:.3f} p50, "
                  f"{s['p95_ms']:.3f} p95, {s['slower']}/{s['frames']} >{BUDGET_MS}ms",flush=True)
    for trial in legacy:
        for field in ("warmup","frames","scene"):
            check(trial[field]==result[0][field],f"Legacy default benchmark has different {field}.")
    pooled={}
    for scale in SCALES:
        actual=[t for t in result if t["scale"]==scale]
        check(len(actual)==repeat,"Trial balance mismatch.")
        stats=summarize([v for t in actual for v in t["samples_ms"]])
        medians=[summarize(t["samples_ms"])["p50_ms"] for t in actual]
        p95s=[summarize(t["samples_ms"])["p95_ms"] for t in actual]
        stats.update(trial_p50_range_ms=[min(medians),max(medians)],trial_p95_range_ms=[min(p95s),max(p95s)])
        pooled[scale]=stats
        print(f"POOLED {scale:3d}%: p50 {stats['p50_ms']:.3f}ms | p95 {stats['p95_ms']:.3f}ms | "
              f">{BUDGET_MS}ms {stats['slower']}/{stats['frames']} "
              f"({stats['slower_pct']:.2f}%) | trial p50 {min(medians):.3f}–{max(medians):.3f}ms | "
              f"trial p95 {min(p95s):.3f}–{max(p95s):.3f}ms",flush=True)
    return result,pooled,legacy


def verify_soak(stdout):
    # Exact numeric contract supplied by the renderer; no inferred memory.
    marker=one(SOAK,stdout,"native renderer soak")[0]
    numbers={k:int(v) for k,v in re.findall(r"([a-z_]+)=(\d+)",marker)}
    required={"cycles","alloc_ok","alloc_fail","unloads","peak_live","peak_pixels","cap_pixels",
              "fallbacks","final_live","final_pixels","resizes"}
    check(required<=numbers.keys(),f"Missing target ownership metrics: {marker}")
    v=numbers
    check(v["cycles"]>=90 and v["alloc_ok"]>=v["cycles"]//3,"Stress did not actually switch/reallocate enough targets.")
    check(v["cycles"]//2<=v["resizes"]<=v["cycles"],"Too few native window resizes were confirmed.")
    check(v["alloc_fail"]>=1 and v["fallbacks"]>=1,"Failure fallback was not exercised.")
    expected_cap=sum((LOGICAL[0]*scale//100)*(LOGICAL[1]*scale//100) for scale in (75,50))
    check(v["cap_pixels"]==expected_cap and 0<v["peak_live"]<=2 and 0<v["peak_pixels"]<=expected_cap,
          "Renderer exceeded its reduced target count/pixel budget.")
    check(v["alloc_ok"]==v["unloads"] and v["final_live"]==0 and v["final_pixels"]==0,
          "Renderer retained a target after cleanup.")
    print(marker,flush=True)
    print("Reduced world-target ownership balanced; fixed UI target excluded. Not a driver VRAM/RSS or leak claim.",flush=True)
    return numbers


def self_test():
    one_frame=" ".join("15" if n<196 else "17" for n in range(200))
    example=("RENDER_SCALE benchmark requested=75 actual=75 world=960x540 hud=1280x720 alloc_ok=1 alloc_fail=0\n"
             "60 warmup / 200 measured frames, hidden drawing, FPS limiter OFF; GL completion fence: true\n"
             "LAST RETURN dense renderer: 12 visible echoes + 1 fading, 42 ambient + 32 shatter particles\n"
             f"Above 16.7ms: 4/200 (2.00%)\nRENDER_SCALE_SAMPLES {one_frame}\n")
    output=parse_benchmark(example,75)
    check(summarize(output["samples_ms"])==dict(frames=200,p50_ms=15.0,p95_ms=15.0,slower=4,slower_pct=2.0),
          "Percentile/share arithmetic.")
    check(summarize([1,2,16.7,60])["slower"]==1,"Budget check must be strictly greater than 16.7.")
    rejecting=[example.replace("actual=75","actual=100"),example.replace("world=960x540","world=1280x720"),
               example.replace("fence: true","fence: false"),example.replace("4/200","5/200"),
               example.replace("12 visible","11 visible"),example.replace("alloc_fail=0","alloc_fail=1"),
               example.replace(f"RENDER_SCALE_SAMPLES {one_frame}","RENDER_SCALE_SAMPLES 1.0 NaN")]
    for text in rejecting:
        try:
            parse_benchmark(text,75)
        except Check_Failed:
            continue
        raise Check_Failed("The protocol accepted an invalid or incomparable synthetic trial.")
    print("Scale QA parser self-test passes (including missed settings/fence, bounds and malformed stream).")


def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("--game",type=Path)
    p.add_argument("--baseline",type=Path,help="Optional original numbered LAN14 executable for same-scene aggregate comparison.")
    p.add_argument("--xvfb",default="Xvfb")
    p.add_argument("--glxinfo",default="glxinfo")
    p.add_argument("--repeat",type=int,choices=range(3,10),default=3,metavar="3..9")
    p.add_argument("--pause",type=float,default=.20,help="Seconds between measured processes (default .20)")
    p.add_argument("--json",type=Path,help="Optional new result file; never replaces an existing file.")
    p.add_argument("--part",choices=("all","timings","soak"),default="all")
    p.add_argument("--self-test",action="store_true",help="Exercise the parser/guard arithmetic without GL.")
    args=p.parse_args()
    if args.self_test:
        self_test()
        return
    if args.game is None or not 0<=args.pause<=5:
        p.error("Specify --game and a finite --pause between 0 and 5 seconds.")
    game=args.game.resolve(strict=True)
    old=args.baseline.resolve(strict=True) if args.baseline is not None else None
    report={}
    with tempfile.TemporaryDirectory(prefix="rewind-scale-qa-") as tmp:
        scratch=Path(tmp)
        with private_display(args.xvfb,scratch) as (env,save):
            pristine=tree(save)
            report["backend"]=backend(args.glxinfo,env,scratch)
            report["version"]=run([game,"--version"],env,scratch).strip()
            print(report["version"],report["backend"]["OpenGL renderer string"],
                  "(one private Xvfb; forced software GL; vblank/cap off; fenced wall time)",flush=True)
            if args.part in {"timings","all"}:
                if old is not None:
                    check(run([old,"--version"],env,scratch).split()==["Rewind","rewind-lan-14"],
                          "Optional baseline must be the unchanged LAN14 default renderer.")
                report["trials"],report["pooled"],report["legacy"]=trials(game,env,scratch,args.repeat,args.pause,old)
                check(backend(args.glxinfo,env,scratch)==report["backend"],"GL backend changed during the comparison.")
            if args.part in {"soak","all"}:
                report["soak"]=verify_soak(run([game,"--verify-render-scale"],env,scratch))
            check(tree(save)==pristine,"Benchmark/stress changed disposable profile files.")
    report["profile_unchanged"]=True
    if args.json is not None:
        with args.json.open("x",encoding="utf-8") as file:
            json.dump(report,file,ensure_ascii=False,indent=2,allow_nan=False)
            file.write("\n")
    print("PASS: disposable save profile unchanged. No assertions that a lower scale must be faster on every host.",flush=True)


if __name__=="__main__":
    try:
        main()
    except (Check_Failed,OSError,subprocess.TimeoutExpired) as error:
        raise SystemExit("Scale QA failed: "+str(error)) from error
