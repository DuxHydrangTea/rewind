#!/usr/bin/env bash
# Play all five original room geometries through actual Story controls.
set -euo pipefail
ulimit -c 0
root=$1 package=$2 game=$3 scratch=$4
baseline="$root/dist/rewind-lan-18"
pinned=55758ae93072ba7191e84faaafacd1ec60b32e6e7bf1a934ada06fea5319953f
if [[ -f $baseline ]]; then
  printf '%s  %s\n' "$pinned" "$baseline" | sha256sum -c -
else
  # New checkout: reconstruct from the exact existing source tree. This
  # reproduces native inputs, not a claim about compiler/debug-path bytes.
  baseline="$scratch/lan18-story-compat"
  from="$scratch/lan18-story-source"
  mkdir "$from"
  git -C "$root" archive 587ee6f3487b71f4d8ecda0cd25b568a3643bc1f | tar -x -C "$from"
  (cd "$from"; test "$(cat VERSION)" = rewind-lan-18; odin check . -vet -warnings-as-errors; odin build . -o:none -thread-count:1 -out:"$baseline")
fi
export REWIND_SAVE_DIR='' XDG_CONFIG_HOME="$scratch/lan19-no-profile" PYTHONDONTWRITEBYTECODE=1
"$game" --verify-story-boundary
python3 -B "$package/scripts/qa/story_route/check.py" --game "$game" --baseline "$baseline" --source "$package"
test ! -e "$XDG_CONFIG_HOME"
printf 'PASS LAN19: five-room true story from exact detached source and legacy proof parity\n'
