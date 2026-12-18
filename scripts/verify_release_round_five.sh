#!/usr/bin/env bash
set -euo pipefail
# Historical source tree IDs are independent of commit author and timestamps.
ulimit -c 0
root=$1 newer=$2 scratch=$3
here=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
old_source="$scratch/lan4-compat-source"
profile="$scratch/lan4-compat-profile"
mkdir "$old_source" "$profile"
git -C "$root" archive d2322701ada162f5c2bbc41d821485d8e87c2076 | tar -x -C "$old_source"
(
  cd "$old_source"
  cp "$here/fixture_legacy_replays.odin" "$here/fixture_legacy_station.odin" .
  sed -i '/if arg=="--verify" { verify(); return }/a\	if arg=="--legacy-test-replays" { write_legacy_replays(); return }\n\tif arg=="--legacy-test-station" { write_legacy_station(); return }' main.odin
  odin check . -vet -warnings-as-errors
  odin build . -o:none -thread-count:1 -out:"$scratch/lan4-compat"
)
(
  cd "$profile"
  export REWIND_SAVE_DIR="$profile"
  "$scratch/lan4-compat" --legacy-test-replays
  "$scratch/lan4-compat" --legacy-test-station
  for id in 201 202 203; do "$scratch/lan4-compat" --fixture-challenge "$profile/challenge-$id.rewind" "$id"; done
  find . -type f -print0 | sort -z | xargs -0 sha256sum > "$scratch/lan4-before.sha"
  mapfile -d '' files < <(find . -type f -name '*.rewind' -print0 | sort -z)
  test "${#files[@]}" = 6
  for f in "${files[@]}"; do
    before=$("$scratch/lan4-compat" --verify-replay "$f" | awk '$1=="REPLAY_DIGEST" {print $2}')
    after=$("$newer" --verify-replay "$f" | awk '$1=="REPLAY_DIGEST" {print $2}')
    [[ $before =~ ^[0-9a-f]{16}$ ]] && test "$before" = "$after"
    printf 'PASS L5 #30 legacy lan-4 proof %s exact %s\n' "${f##*/}" "$after"
  done
  sha256sum --quiet -c "$scratch/lan4-before.sha"
)
