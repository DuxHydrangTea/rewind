#!/usr/bin/env bash
# Exact default pixels, isolated scale verification, and existing mixed input archives.
set -euo pipefail
ulimit -c 0
new=$1 scratch=$2
old="$scratch/lan14-layout-old"
v=$("$new" --version | awk '$1=="Rewind" {print $2}')
[[ $v =~ ^rewind-lan-[1-9][0-9]*$ ]]
round=${v#rewind-lan-}
if (( round >= 16 )); then old="$scratch/lan15-layout-old"; fi
if (( round >= 17 )); then old="$scratch/lan16-layout-old"; fi
test -x "$old"
tmp="$scratch/r15-render"
mkdir -p "$tmp/old" "$tmp/new"
export REWIND_SAVE_DIR='' XDG_CONFIG_HOME="$tmp/no-profile"
(
  cd "$tmp"
  "$new" --verify-render-scale
  "$new" --verify-workshop-render
  "$new" --verify-replay-render
)
build_pack() (
  cd "$2"
  "$1" --fixture-lien-khu lien-khu.rpk
  for n in {1..7}; do
    "$1" --fixture-lien-khu-replay "lien-khu-$n.rewind" "$n" >/dev/null
  done
)
build_pack "$old" "$tmp/old"
build_pack "$new" "$tmp/new"
(
  cd "$tmp/old"
  sha256sum ./*.rpk ./*.rewind > "$tmp/old.sha256"
  cmp lien-khu.rpk "$tmp/new/lien-khu.rpk"
  for tape in ./*.rewind; do
    cmp "$tape" "$tmp/new/$tape"
    before=$("$old" --verify-pack-replay "$tape" lien-khu.rpk | awk '$1=="REPLAY_DIGEST"{print $2}')
    after=$("$new" --verify-pack-replay "$tape" lien-khu.rpk | awk '$1=="REPLAY_DIGEST"{print $2}')
    [[ $before =~ ^[0-9a-f]{16}$ ]] && test "$before" = "$after"
    printf 'PASS R15 old mixed input bytes and terminal %s %s\n' "${tape##*/}" "$after"
  done
  sha256sum --quiet -c "$tmp/old.sha256"
  "$old" --snap
)
(cd "$tmp/new"; "$new" --snap)
PYTHONDONTWRITEBYTECODE=1 python3 -B - "$tmp" "$round" <<'PY'
import sys
from pathlib import Path
from PIL import Image,ImageChops
root=Path(sys.argv[1])
for name in ("rewind-menu.png","rewind-game.png","rewind-last.png"):
    a=Image.open(root/"old"/name).convert("RGB")
    b=Image.open(root/"new"/name).convert("RGB")
    assert a.size==b.size==(1280,720)
    diff=ImageChops.difference(a,b).getbbox()
    if name=="rewind-menu.png" and int(sys.argv[2])>=19:
        # Relative to LAN16 only the explicitly added optional Hub
        # cards can differ. Independently preserve all gameplay pixels.
        pixels=ImageChops.difference(a,b)
        regions=[(80,14,342,66),(370,15,558,86)]
        if int(sys.argv[2])>=20:
            regions.append((75,536,446,567))  # Xưởng Quán Tính
        if int(sys.argv[2])>=21:
            regions.append((453,536,843,567))  # Ga Đổi Bến
        if int(sys.argv[2])>=23:
            regions.append((374,83,552,109))  # Sổ Trạm, exactly the native chip
        for region in regions:
            assert pixels.crop(region).getbbox() is not None,region
            pixels.paste((0,0,0),region)
        assert pixels.getbbox() is None,(name,pixels.getbbox())
        print("PASS Hub changes only the expected optional chapter cards")
    elif name=="rewind-menu.png" and int(sys.argv[2])>=17:
        assert diff and 370<=diff[0]<diff[2]<=558 and 15<=diff[1]<diff[3]<=86,(name,diff)
        print("PASS R17 Hub pixels differ only in the Vệt & Máy card",diff)
    elif name=="rewind-menu.png" and int(sys.argv[2])>=16:
        assert diff and 566<=diff[0]<diff[2]<=735 and 15<=diff[1]<diff[3]<=86,(name,diff)
        print("PASS R16 Hub pixels differ only in the Dấu Vọng card",diff)
    else:
        assert diff is None,(name,diff)
        print("PASS R15+ exact 100% standalone framebuffer",name,a.size)
PY
test ! -e "$XDG_CONFIG_HOME"
