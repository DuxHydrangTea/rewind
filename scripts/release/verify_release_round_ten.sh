#!/usr/bin/env bash
# Verify genuine LAN9 files and all new save mechanics from extracted binary.
set -euo pipefail
ulimit -c 0
root=$1 newer=$2 scratch=$3
here=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
tree=9debc511d41b74505c11f4620c8cdbb30546a273
src="$scratch/lan9-proof-source"
case_dir="$scratch/lan10-only"
old="$scratch/lan9-proof-bin"
mkdir "$src" "$case_dir"
git -C "$root" archive "$tree" | tar -x -C "$src"
(
  cd "$src"
  test "$(cat VERSION)" = rewind-lan-9
  odin check . -vet -warnings-as-errors
  odin build . -o:none -thread-count:1 -out:"$old"
)
(
  cd "$case_dir"
  export REWIND_SAVE_DIR="$case_dir/never-written" XDG_CONFIG_HOME="$case_dir/no-config"
  for id in {1..7}; do
    path="$PWD/rhythm-$id.rewind"
    before=$("$old" --fixture-rhythm "$path" "$id" | awk '$1=="REPLAY_DIGEST" {print $2}')
    bytes=$(sha256sum "$path")
    after=$("$newer" --verify-replay "$path" | awk '$1=="REPLAY_DIGEST" {print $2}')
    [[ $before =~ ^[0-9a-f]{16}$ ]] && test "$before" = "$after"
    test "$(sha256sum "$path")" = "$bytes"
    printf 'PASS L10 #29 genuine LAN9 RWR1 room %s immutable %s\n' "$((400+id))" "$after"
  done
  "$newer" --fixture-suspend "$PWD/room3.suspend"
  check=$(sha256sum "$PWD/room3.suspend")
  "$newer" --verify-suspend "$PWD/room3.suspend" standard
  if "$newer" --verify-suspend "$PWD/room3.suspend" assist; then exit 2; fi
  test "$(sha256sum "$PWD/room3.suspend")" = "$check"
  "$newer" --verify-suspend-auto "$scratch"
  PYTHONDONTWRITEBYTECODE=1 python3 "$here/../qa/verify_suspend_interruption.py" --game "$newer"
  test ! -e "$REWIND_SAVE_DIR" && test ! -e "$XDG_CONFIG_HOME"
)
