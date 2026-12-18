#!/usr/bin/env bash
# Regenerate canonical native LAN8 tapes, including every bundled Pack
# room, from the exact historical tree. No current player files involved.
set -euo pipefail
ulimit -c 0
root=$1 newer=$2 scratch=$3
here=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
tree=34c4fd57c736a698aa3acc9d3c3b8c3c827f7c8c
src="$scratch/lan8-proof-source"
data="$scratch/lan8-proof-profile"
old="$scratch/lan8-proof-bin"
test "$(git -C "$root" cat-file -t "$tree")" = tree
mkdir "$src" "$data"
git -C "$root" archive "$tree" | tar -x -C "$src"
test "$(cat "$src/VERSION")" = rewind-lan-8
(
  cd "$src"
  cp "$here/fixture_legacy_replays.odin" "$here/fixture_legacy_station.odin" "$here/fixture_legacy_pack.odin" .
  sed -i '/if arg=="--verify" { verify(); return }/a\	if arg=="--legacy-test-replays" { write_legacy_replays(); return }\n\tif arg=="--legacy-test-station" { write_legacy_station(); return }\n\tif arg=="--legacy-test-pack" { write_legacy_pack(); return }' main.odin
  odin check . -vet -warnings-as-errors
  odin build . -o:none -thread-count:1 -out:"$old"
)
(
  cd "$data"
  export REWIND_SAVE_DIR="$data" XDG_CONFIG_HOME="$scratch/lan9-null-legacy"
  "$old" --legacy-test-replays
  "$old" --legacy-test-station
  "$old" --legacy-test-pack "$data"
  for id in 201 202 203; do "$old" --fixture-challenge "$data/challenge-$id.rewind" "$id"; done
  "$old" --fixture-water "$data/tide-307.rewind" 7
  find . -type f -print0 | sort -z | xargs -0 sha256sum > "$scratch/lan8-proof-bytes"
  "$newer" --verify-pack "$data/test-benches.rpk"
  mapfile -d '' tapes < <(find . -type f -name '*.rewind' -print0 | sort -z)
  test "${#tapes[@]}" = 12
  for tape in "${tapes[@]}"; do
    args=(--verify-replay "$tape")
    if [[ ${tape##*/} == pack-* ]]; then args=(--verify-pack-replay "$tape" "$data/test-benches.rpk"); fi
    before=$("$old" "${args[@]}" | awk '$1=="REPLAY_DIGEST" {print $2}')
    after=$("$newer" "${args[@]}" | awk '$1=="REPLAY_DIGEST" {print $2}')
    [[ $before =~ ^[0-9a-f]{16}$ ]] && test "$before" = "$after"
    printf 'PASS L9 #29 exact native lan-8 %s %s\n' "${tape##*/}" "$after"
  done
  sha256sum --quiet -c "$scratch/lan8-proof-bytes"
)
(
  mkdir "$scratch/rhythm-extracted-only"
  cd "$scratch/rhythm-extracted-only"
  export REWIND_SAVE_DIR="$scratch/rhythm-never-written" XDG_CONFIG_HOME="$scratch/rhythm-no-config"
  "$newer" --verify-rhythm
  for id in 1 2 3 4 5 6 7; do
    tape="$PWD/rhythm-$id.rewind"
    before=$("$newer" --fixture-rhythm "$tape" "$id" | awk '$1=="REPLAY_DIGEST" {print $2}')
    bytes=$(sha256sum "$tape")
    after=$("$newer" --verify-replay "$tape" | awk '$1=="REPLAY_DIGEST" {print $2}')
    [[ $before =~ ^[0-9a-f]{16}$ ]] && test "$before" = "$after"
    test "$(sha256sum "$tape")" = "$bytes"
    printf 'PASS L9 exact native Rhythm %s %s\n' "$((400+id))" "$after"
  done
  test ! -e "$REWIND_SAVE_DIR" && test ! -e "$XDG_CONFIG_HOME"
)
