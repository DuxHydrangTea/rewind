#!/usr/bin/env bash
set -euo pipefail
# Historical source tree IDs are independent of commit author and timestamps.
ulimit -c 0
root=$1 new=$2 scratch=$3
here=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
old=ca446affa0fc5fbf87d084d2032ed8f2aa4aa1a9
src="$scratch/lan3-source"
profile="$scratch/lan3-profile"
mkdir "$src" "$profile"
git -C "$root" archive "$old" | tar -x -C "$src"
(
  cd "$src"
  cp "$here/fixture_legacy_replays.odin" "$here/fixture_legacy_station.odin" .
  sed -i '/if arg=="--verify" { verify(); return }/a\	if arg=="--legacy-test-replays" { write_legacy_replays(); return }\n\tif arg=="--legacy-test-station" { write_legacy_station(); return }' main.odin
  odin check . -vet -warnings-as-errors
  odin build . -o:none -thread-count:1 -out:"$scratch/lan3-legacy"
)
(
  cd "$profile"
  export REWIND_SAVE_DIR="$profile"
  "$scratch/lan3-legacy" --legacy-test-replays | tee "$scratch/lan3-old-digests"
  "$scratch/lan3-legacy" --legacy-test-station | tee "$scratch/lan3-old-station"
  find . -type f -print0 | sort -z | xargs -0 sha256sum > "$scratch/lan3-before.sha"
  for room in 1 4; do
    tapes=(./replays/room-"$room"-*.rewind)
    test "${#tapes[@]}" = 1 && test -f "${tapes[0]}"
    expected=$(awk -v r="$room" '$1=="OLD_DIGEST" && $2==r { print $3 }' "$scratch/lan3-old-digests")
    [[ $expected =~ ^[0-9a-f]{16}$ ]]
    "$scratch/lan3-legacy" --verify-replay "${tapes[0]}"
    "$new" --verify-replay "${tapes[0]}" | tee "$scratch/lan3-current-$room"
    test "$(awk '$1=="REPLAY_DIGEST" { print $2 }' "$scratch/lan3-current-$room")" = "$expected"
    printf 'PASS L4: lan-3 campaign room-%d digest %s\n' "$room" "$expected"
  done
  tapes=(./ga-gio/room-107/replays/*.rewind)
  test "${#tapes[@]}" = 1 && test -f "${tapes[0]}"
  expected=$(awk '$1=="OLD_STATION_DIGEST" { print $2 }' "$scratch/lan3-old-station")
  [[ $expected =~ ^[0-9a-f]{16}$ ]]
  "$scratch/lan3-legacy" --verify-replay "${tapes[0]}"
  "$new" --verify-replay "${tapes[0]}" | tee "$scratch/lan4-current-station"
  test "$(awk '$1=="REPLAY_DIGEST" { print $2 }' "$scratch/lan4-current-station")" = "$expected"
  sha256sum --quiet -c "$scratch/lan3-before.sha"
  test "$(find . -type f | wc -l)" = 3
  printf 'PASS L4: lan-3 Station 107 digest %s; old replay bytes unchanged\n' "$expected"
)

# Export nothing user-owned; these authentic RWC1 tapes are fixed input fixtures.
for id in 201 202 203; do
  tape="$scratch/challenge-$id.rewind"
  REWIND_SAVE_DIR='' "$new" --fixture-challenge "$tape" "$id" | tee "$scratch/rwc-$id-expected"
  REWIND_SAVE_DIR='' "$new" --verify-replay "$tape" | tee "$scratch/rwc-$id-actual"
  expected=$(awk '$1=="REPLAY_DIGEST" { print $2 }' "$scratch/rwc-$id-expected")
  [[ $expected =~ ^[0-9a-f]{16}$ ]]
  test "$(awk '$1=="REPLAY_DIGEST" { print $2 }' "$scratch/rwc-$id-actual")" = "$expected"
  printf 'PASS L4: exported challenge %d independently re-simulates to %s\n' "$id" "$expected"
done
