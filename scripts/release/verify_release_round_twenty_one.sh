#!/usr/bin/env bash
# Ga Đổi Bến: run actual source acceptance and preserve the previous codec.
set -euo pipefail
ulimit -c 0
root=$1 package=$2 game=$3 scratch=$4
old="$root/dist/rewind-lan-20"
sha=20831cb1db777ad2c89dc48f1559a995ca84ec5f6c6ba7d8099d80cbd96800f5
if [[ -f "$old" ]]; then
  printf '%s  %s\n' "$sha" "$old" | sha256sum -c -
else
  old="$scratch/lan20-ferry-compat"
  from="$scratch/lan20-ferry-source"
  mkdir "$from"
  git -C "$root" archive 2acb2d9d526a7c15f8c9478591f910e6b7343933 | tar -x -C "$from"
  (cd "$from"; test "$(cat VERSION)" = rewind-lan-20; odin check . -vet -warnings-as-errors; odin build . -o:none -thread-count:1 -out:"$old")
fi
export REWIND_SAVE_DIR='' XDG_CONFIG_HOME="$scratch/lan21-no-profile" PYTHONDONTWRITEBYTECODE=1
"$game" --verify-source-fingerprints
"$game" --verify-ferry
bash "$package/scripts/qa/verify_ferry_coop_controls.sh" "$package"
python3 -B "$package/scripts/qa/test_ferry_replay_scope.py"
python3 -B "$package/scripts/qa/verify_ferry_replay_cli.py" --package "$package" --game "$game"
tmp="$scratch/r21-ferry"
mkdir -p "$tmp"/{old,recreated}
cd "$tmp"
for i in {1..5}; do
  f="old/momentum-$i.rewind"
  before=$("$old" --fixture-momentum "$f" "$i" | awk '$1=="REPLAY_DIGEST"{print $2}')
  after=$("$game" --verify-replay "$f" | awk '$1=="REPLAY_DIGEST"{print $2}')
  [[ $before =~ ^[0-9a-f]{16}$ ]] && test "$before" = "$after"
  "$game" --fixture-momentum "recreated/momentum-$i.rewind" "$i" >/dev/null
  cmp "$f" "recreated/momentum-$i.rewind"
done
"$game" --fixture-ferry "$tmp/ferry-new.rewind" 1 --duo >/dev/null
if "$old" --verify-replay "$tmp/ferry-new.rewind"; then
  echo 'Older executable unexpectedly accepted new two-role controls' >&2
  exit 1
fi
test ! -e "$XDG_CONFIG_HOME"
printf 'PASS LAN21: each Solo/Duo room has native proof; all five LAN20 RWM1 tapes verified and recreated byte for byte\n'
