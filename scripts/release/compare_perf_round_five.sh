#!/usr/bin/env bash
# Rebuild lan-4 with an extra output counter executed AFTER all timed frames.
# Compare like for like, same native display/GL and default quality; no profiles.
set -euo pipefail
# Historical source tree IDs are independent of commit author and timestamps.
ulimit -c 0
root=$1 candidate=$2 scratch=$3
before="$scratch/lan4-source"
mkdir "$before" "$scratch/lan4-frames" "$scratch/lan5-frames"
git -C "$root" archive d2322701ada162f5c2bbc41d821485d8e87c2076 | tar -x -C "$before"
(
  cd "$before"
  python3 - <<'PY'
from pathlib import Path
p = Path("benchmark.odin")
s = p.read_text()
x = "\tslice.sort(samples[:])\n"
assert s.count(x) == 1
p.write_text(s.replace(x, x + '''\tslow:=0
\tfor ms in samples { if ms>16.7 { slow+=1 } }
\tfmt.printf("Above 16.7ms: %d/%d (%.2f%%)\\n",slow,BENCH_FRAMES,100*f64(slow)/BENCH_FRAMES)
'''))
PY
  odin check . -vet -warnings-as-errors
  odin build . -o:none -thread-count:1 -out:"$scratch/lan4-benchmark"
)
export REWIND_SAVE_DIR='' XDG_CONFIG_HOME="$scratch/isolated-profile"
for i in 1 2 3; do
  if [[ $i = 2 ]]; then order=(new old); else order=(old new); fi
  for which in "${order[@]}"; do
    exe=$candidate
    if [[ $which = old ]]; then exe="$scratch/lan4-benchmark"; fi
    printf 'Dense pair %d %s\n' "$i" "$which"
    "$exe" --benchmark | tee "$scratch/$i-$which-benchmark.txt"
  done
done
python3 - "$scratch" <<'PY'
import re
import statistics
import sys
from pathlib import Path
root = Path(sys.argv[1])
rows = {}
for which in ("old", "new"):
    rows[which] = []
    for i in (1, 2, 3):
        log = (root/f"{i}-{which}-benchmark.txt").read_text()
        p = re.search(r"p50 ([0-9.]+) \| p95 ([0-9.]+)", log)
        late = re.search(r"Above 16.7ms: (\d+)/(\d+) \(([0-9.]+)%\)", log)
        assert p and late and int(late[2]) == 240, log
        assert "GL completion fence: true" in log, log
        rows[which].append((*map(float,p.groups()), float(late[3])))
summary = {k: tuple(statistics.median(r[j] for r in data) for j in range(3)) for k, data in rows.items()}
for k, (p50, p95, late) in summary.items():
    print(f"MATCHED {k}: median p50 {p50:.3f} ms / p95 {p95:.3f} ms / >16.7ms {late:.2f}%")
PY
(
  cd "$scratch/lan4-frames"
  "$scratch/lan4-benchmark" --snap >/dev/null
)
(
  cd "$scratch/lan5-frames"
  "$candidate" --snap >/dev/null
)
python3 - "$scratch" <<'PY'
import sys
from pathlib import Path
from PIL import Image, ImageChops
p = Path(sys.argv[1])
for name in ("rewind-menu.png", "rewind-game.png", "rewind-last.png"):
    with Image.open(p/"lan4-frames"/name) as prev, Image.open(p/"lan5-frames"/name) as new:
        assert prev.size == new.size and prev.mode == new.mode
        # RGBA Image.getbbox can ignore RGB, so compare raw channel bytes.
        assert prev.tobytes() == new.tobytes(), (name, ImageChops.difference(prev.convert("RGB"),new.convert("RGB")).getbbox())
        print(f"PASS L5 old/new exact pixels {name} ({prev.width}x{prev.height})")
PY
