#!/usr/bin/env bash
# Generate actual RWP1/RWS1/RWC1 inputs with both predecessor engines.
# Inspect old source by tree: reauthoring commit metadata cannot change it.
set -euo pipefail
ulimit -c 0
root=$1 newer=$2 scratch=$3
here=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
trees=(cdb59cb2f4e08bc8eb61bb7c0d0f03e1fcc48a6d 6ed5a643d6b9006f9305473f53b9a5519f273e1e)
for i in 0 1; do
  legacy="rewind-lan-$((5+i))"
  source="$scratch/r7-$legacy-src"
  profile="$scratch/r7-$legacy-profile"
  mkdir "$source" "$profile"
  test "$(git -C "$root" cat-file -t "${trees[i]}")" = tree
  git -C "$root" archive "${trees[i]}" | tar -x -C "$source"
  test "$(cat "$source/VERSION")" = "$legacy"
  old="$scratch/r7-$legacy"
  (
    cd "$source"
    cp "$here/fixture_legacy_replays.odin" "$here/fixture_legacy_station.odin" .
    sed -i '/if arg=="--verify" { verify(); return }/a\	if arg=="--legacy-test-replays" { write_legacy_replays(); return }\n\tif arg=="--legacy-test-station" { write_legacy_station(); return }' main.odin
    odin check . -vet -warnings-as-errors
    odin build . -o:none -thread-count:1 -out:"$old"
  )
  (
    cd "$profile"
    export REWIND_SAVE_DIR="$profile"
    "$old" --legacy-test-replays
    "$old" --legacy-test-station
    for id in 201 202 203; do "$old" --fixture-challenge "$profile/challenge-$id.rewind" "$id"; done
    find . -type f -print0 | sort -z | xargs -0 sha256sum > "$scratch/$legacy.before"
    mapfile -d '' files < <(find . -type f -name '*.rewind' -print0 | sort -z)
    test "${#files[@]}" = 6
    for f in "${files[@]}"; do
      before=$("$old" --verify-replay "$f" | awk '$1=="REPLAY_DIGEST" {print $2}')
      after=$("$newer" --verify-replay "$f" | awk '$1=="REPLAY_DIGEST" {print $2}')
      [[ $before =~ ^[0-9a-f]{16}$ ]] && test "$before" = "$after"
      printf 'PASS L7 #30 exact %s %s %s\n' "$legacy" "${f##*/}" "$after"
    done
    sha256sum --quiet -c "$scratch/$legacy.before"
  )
done
(
  export REWIND_SAVE_DIR="$scratch/no-tide-save"
  tape="$scratch/tide307.rewind"
  before=$("$newer" --fixture-water "$tape" 7 | awk '$1=="REPLAY_DIGEST" {print $2}')
  hash_before=$(sha256sum "$tape")
  after=$("$newer" --verify-replay "$tape" | awk '$1=="REPLAY_DIGEST" {print $2}')
  [[ $before =~ ^[0-9a-f]{16}$ ]] && test "$before" = "$after"
  test "$(sha256sum "$tape")" = "$hash_before"
  test ! -e "$REWIND_SAVE_DIR"
  printf 'PASS L7 exact Tide 307 %s / no profile writes\n' "$after"
)
