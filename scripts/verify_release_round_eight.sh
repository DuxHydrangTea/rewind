#!/usr/bin/env bash
# Exercise predecessor-native proofs from the immutable LAN7 tree, then
# produce/import the portable LAN8 pack without source or player files.
set -euo pipefail
ulimit -c 0
root=$1 newer=$2 scratch=$3
here=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
tree=66ebd14e00134c79d3dbae3d440f8d0e14e86e71
src="$scratch/lan7-proof-src"
profile="$scratch/lan7-proof-profile"
old="$scratch/lan7-proof-bin"
mkdir "$src" "$profile"
test "$(git -C "$root" cat-file -t "$tree")" = tree
git -C "$root" archive "$tree" | tar -x -C "$src"
test "$(cat "$src/VERSION")" = rewind-lan-7
(
  cd "$src"
  cp "$here/fixture_legacy_replays.odin" "$here/fixture_legacy_station.odin" .
  sed -i '/if arg=="--verify" { verify(); return }/a\	if arg=="--legacy-test-replays" { write_legacy_replays(); return }\n\tif arg=="--legacy-test-station" { write_legacy_station(); return }' main.odin
  odin check . -vet -warnings-as-errors
  odin build . -o:none -thread-count:1 -out:"$old"
)
(
  cd "$profile"
  export REWIND_SAVE_DIR="$profile" XDG_CONFIG_HOME="$scratch/no-pack-home"
  "$old" --legacy-test-replays
  "$old" --legacy-test-station
  for id in 201 202 203; do "$old" --fixture-challenge "$profile/challenge-$id.rewind" "$id"; done
  "$old" --fixture-water "$profile/tide-307.rewind" 7
  find . -type f -print0 | sort -z | xargs -0 sha256sum > "$scratch/lan7-proof-before"
  mapfile -d '' tapes < <(find . -type f -name '*.rewind' -print0 | sort -z)
  test "${#tapes[@]}" = 7
  for tape in "${tapes[@]}"; do
    before=$("$old" --verify-replay "$tape" | awk '$1=="REPLAY_DIGEST" {print $2}')
    after=$("$newer" --verify-replay "$tape" | awk '$1=="REPLAY_DIGEST" {print $2}')
    [[ $before =~ ^[0-9a-f]{16}$ ]] && test "$before" = "$after"
    printf 'PASS L8 #29 exact lan-7 %s %s\n' "${tape##*/}" "$after"
  done
  sha256sum --quiet -c "$scratch/lan7-proof-before"
)
(
  work="$scratch/pack-without-source"
  mkdir "$work"
  cd "$work"
  export REWIND_SAVE_DIR="" XDG_CONFIG_HOME="$scratch/no-pack-home"
  "$newer" --verify-packs
  "$newer" --fixture-pack "$work/test-benches.rpk"
  "$newer" --fixture-pack "$work/test-benches-again.rpk"
  cmp -- test-benches.rpk test-benches-again.rpk
  "$newer" --verify-pack "$work/test-benches.rpk"
  if "$newer" --fixture-pack "$work/test-benches.rpk"; then
    echo 'Pack unexpectedly overwrote a fixture.' >&2
    exit 1
  fi
  printf 'PASS L8 portable deterministic fixture import / no overwrite\n'
)
