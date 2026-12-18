#!/usr/bin/env bash
# Both actual predecessor builds, a standalone destination, and no user data.
set -euo pipefail
ulimit -c 0
root=$1 newer=$2 scratch=$3
here=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
old10="$scratch/migration-old-10" old11="$scratch/migration-old-11"
for id in 10 11; do
  if (( id == 10 )); then tree=2f467250826c25ce249d6e73677ee900084befe8
  else tree=597c49a06e9e144851468cb61bd61787adb8c9a9; fi
  src="$scratch/migration-src-$id"
  mkdir "$src"
  git -C "$root" archive "$tree" | tar -x -C "$src"
  (
    cd "$src"
    test "$(cat VERSION)" = "rewind-lan-$id"
    cp "$here/fixture_legacy_replays.odin" "$here/fixture_migration_prefix.odin" .
    sed -i '/if arg=="--verify" { verify(); return }/a\	if arg=="--legacy-test-replays" { write_legacy_replays(); return }\n\tif arg=="--legacy-migration-prefix" { write_migration_prefix(); return }' main.odin
    odin check . -vet -warnings-as-errors
    odin build . -o:none -thread-count:1 -out:"$scratch/migration-old-$id"
  )
done
(
  export REWIND_SAVE_DIR='' XDG_CONFIG_HOME="$scratch/migration-empty-config"
  base="$scratch/lan12-native-checks"
  mkdir "$base" "$base/old10-pbs" "$base/old11-pbs" "$base/prefix"
  cd "$base"
  REWIND_SAVE_DIR="$base/old10-pbs" "$old10" --legacy-test-replays
  REWIND_SAVE_DIR="$base/old11-pbs" "$old11" --legacy-test-replays
  REWIND_SAVE_DIR="$base/prefix" "$old10" --legacy-migration-prefix
  PYTHONDONTWRITEBYTECODE=1 python3 "$here/../qa/test_rewind_migration_records.py" "$newer" "$base/old10-pbs/replays" "$base/old11-pbs/replays"
  PYTHONDONTWRITEBYTECODE=1 python3 "$here/../qa/verify_migration_atomic.py" --profiles "$here/../rewind_profiles.py" --lan10 "$old10" --lan11 "$old11" --game "$newer"
  PYTHONDONTWRITEBYTECODE=1 python3 "$here/../qa/verify_migration_prerequisites.py" --profiles "$here/../rewind_profiles.py" --legacy "$old10" --replays "$base/prefix/replays" --game "$newer"
  for id in {1..7}; do
    path="$PWD/lan11-cable-$id.rewind"
    before=$("$old11" --fixture-cable "$path" "$id" | awk '$1=="REPLAY_DIGEST" {print $2}')
    bytes=$(sha256sum "$path")
    after=$("$newer" --verify-replay "$path" | awk '$1=="REPLAY_DIGEST" {print $2}')
    [[ $before =~ ^[0-9a-f]{16}$ ]] && test "$before" = "$after"
    test "$(sha256sum "$path")" = "$bytes"
    printf 'PASS LAN12 prior RWL1 room %s %s\n' "$((500+id))" "$after"
  done
  test ! -e "$XDG_CONFIG_HOME"
)
