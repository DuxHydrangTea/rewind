#!/usr/bin/env bash
# Native material proofs, separate chapter results, and archived replay parity.
set -euo pipefail
ulimit -c 0
root=$1 package=$2 game=$3 scratch=$4
old="$root/dist/rewind-lan-19"
old_sha=a362d188d747e477f9da914ec29dd3d5c5ea10ffebf69ef4ff0519444116707a
if [[ -f "$old" ]]; then
  printf '%s  %s\n' "$old_sha" "$old" | sha256sum -c -
else
  # An exact source rebuild produces old native inputs; its ELF may differ
  # because it was built with another compiler or source path.
  old="$scratch/lan19-momentum-compat"
  from="$scratch/lan19-momentum-source"
  mkdir "$from"
  git -C "$root" archive 04203c6ec9066ad5aabe2bb2fc29ce6445661012 | tar -x -C "$from"
  (cd "$from"; test "$(cat VERSION)" = rewind-lan-19; odin check . -vet -warnings-as-errors; odin build . -o:none -thread-count:1 -out:"$old")
fi
export REWIND_SAVE_DIR='' XDG_CONFIG_HOME="$scratch/lan20-no-profile" PYTHONDONTWRITEBYTECODE=1
"$game" --verify-source-fingerprints
"$game" --verify-momentum
bash "$package/scripts/qa/verify_momentum_mechanics.sh" "$package"
python3 -B "$package/scripts/qa/test_momentum_replay_scope.py"
tmp="$scratch/r20-momentum"
mkdir -p "$tmp"/{old,recreated,new}
cd "$tmp"
for i in {1..5}; do
  f="new/room-$i.rewind"
  first=$("$game" --fixture-momentum "$f" "$i" | awk '$1=="REPLAY_DIGEST"{print $2}')
  second=$("$game" --verify-replay "$f" | awk '$1=="REPLAY_DIGEST"{print $2}')
  [[ $first =~ ^[0-9a-f]{16}$ ]] && test "$first" = "$second"
  test "$(head -c4 "$f")" = RWM1
  if "$old" --verify-replay "$f"; then
    echo 'Older executable unexpectedly accepts the new Momentum format' >&2
    exit 1
  fi
  printf 'PASS R20 room %s standalone material proof / %s\n' "$i" "$second"
done
for i in {1..7}; do
  f="old/trace-$i.rewind"
  before=$("$old" --fixture-trace "$f" "$i" | awk '$1=="REPLAY_DIGEST"{print $2}')
  after=$("$game" --verify-replay "$f" | awk '$1=="REPLAY_DIGEST"{print $2}')
  [[ $before =~ ^[0-9a-f]{16}$ ]] && test "$before" = "$after"
  "$game" --fixture-trace "recreated/trace-$i.rewind" "$i" >/dev/null
  cmp "$f" "recreated/trace-$i.rewind"
done
if "$game" --fixture-momentum new/room-1.rewind 2; then
  echo 'Fixture export unexpectedly overwrote an existing destination' >&2
  exit 1
fi
"$game" --verify-replay new/room-1.rewind
test ! -e "$XDG_CONFIG_HOME"
printf 'PASS LAN20: five exact RWM1 proofs; all seven authentic LAN19 RWD1 tapes unchanged and recreated byte for byte\n'
