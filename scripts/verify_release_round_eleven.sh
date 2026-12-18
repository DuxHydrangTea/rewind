#!/usr/bin/env bash
# Genuine LAN10 proof and save, using exact history and disposable files.
set -euo pipefail
ulimit -c 0
root=$1 newer=$2 scratch=$3
tree=2f467250826c25ce249d6e73677ee900084befe8
src="$scratch/lan10-proof-source"
case_dir="$scratch/lan11-only"
old="$scratch/lan10-proof-bin"
mkdir "$src" "$case_dir"
git -C "$root" archive "$tree" | tar -x -C "$src"
(
  cd "$src"
  test "$(cat VERSION)" = rewind-lan-10
  odin check . -vet -warnings-as-errors
  odin build . -o:none -thread-count:1 -out:"$old"
)
(
  cd "$case_dir"
  export REWIND_SAVE_DIR="$case_dir/never-written" XDG_CONFIG_HOME="$case_dir/no-config"
  old_before=$("$old" --fixture-suspend "$PWD/lan10.suspend" | awk '$1=="SUSPEND_DIGEST" {print $2}')
  old_bytes=$(sha256sum "$PWD/lan10.suspend")
  old_after=$("$old" --verify-suspend "$PWD/lan10.suspend" standard | awk '$1=="SUSPEND_DIGEST" {print $2}')
  [[ $old_before =~ ^[0-9a-f]{16}$ ]] && test "$old_after" = "$old_before"
  if refused=$("$newer" --verify-suspend "$PWD/lan10.suspend" standard 2>&1); then exit 2; fi
  [[ $refused == *Mismatch* ]] && test "$(sha256sum "$PWD/lan10.suspend")" = "$old_bytes"
  printf 'PASS L11 #29 preserved exact LAN10 suspend %s; incompatible version refused without touching bytes\n' "$old_after"
  "$old" --fixture-replay "$PWD/lan10-campaign.rewind"
  "$old" --fixture-water "$PWD/lan10-tide.rewind" 7
  "$old" --fixture-rhythm "$PWD/lan10-rhythm.rewind" 3
  "$old" --fixture-challenge "$PWD/lan10-challenge.rewind" 201
  for scope in campaign tide rhythm challenge; do
    path="$PWD/lan10-$scope.rewind"
    before=$("$old" --verify-replay "$path" | awk '$1=="REPLAY_DIGEST" {print $2}')
    bytes=$(sha256sum "$path")
    after=$("$newer" --verify-replay "$path" | awk '$1=="REPLAY_DIGEST" {print $2}')
    [[ $before =~ ^[0-9a-f]{16}$ ]] && test "$before" = "$after"
    test "$(sha256sum "$path")" = "$bytes"
    printf 'PASS L11 #29 exact LAN10 %s replay %s\n' "$scope" "$after"
  done
  for id in {1..7}; do
    path="$PWD/cable-$id.rewind"
    before=$("$newer" --fixture-cable "$path" "$id" | awk '$1=="REPLAY_DIGEST" {print $2}')
    bytes=$(sha256sum "$path")
    after=$("$newer" --verify-replay "$path" | awk '$1=="REPLAY_DIGEST" {print $2}')
    [[ $before =~ ^[0-9a-f]{16}$ ]] && test "$before" = "$after"
    test "$(sha256sum "$path")" = "$bytes"
    printf 'PASS L11 native RWL1 room %s immutable %s\n' "$((500+id))" "$after"
  done
  test ! -e "$REWIND_SAVE_DIR" && test ! -e "$XDG_CONFIG_HOME"
)
