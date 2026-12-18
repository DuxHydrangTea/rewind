#!/usr/bin/env bash
# Called by stage_release: clean second build, then synthetic backward compatibility.
set -euo pipefail
# Historical source tree IDs are independent of commit author and timestamps.
root=$1 tree=$2 first=$3 scratch=$4
here=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
mkdir "$scratch/rebuild" "$scratch/old-source" "$scratch/old-run" "$scratch/compat-run"
git -C "$root" archive "$tree" | tar -x -C "$scratch/rebuild"
(
  cd "$scratch/rebuild"
  odin check . -vet -warnings-as-errors
  odin build . -o:none -thread-count:1 -out:"$scratch/compat-run/new-build-2"
)
(
  cd "$scratch/compat-run"
  export REWIND_SAVE_DIR=''
  "$first" --fixture-replay "$scratch/current.rewind" | tee "$scratch/fixture.digest"
  "$first" --verify-replay "$scratch/current.rewind" | tee "$scratch/first.digest"
  ./new-build-2 --verify-replay "$scratch/current.rewind" | tee "$scratch/second.digest"
)
for f in fixture first second; do
  grep -E '^REPLAY_DIGEST [0-9a-f]{16}$' "$scratch/$f.digest" > "$scratch/$f.exact"
done
cmp "$scratch/fixture.exact" "$scratch/first.exact"
cmp "$scratch/first.exact" "$scratch/second.exact"
printf 'PASS L2 #29: fixture and two isolated clean builds agree: %s\n' "$(cat "$scratch/first.exact")"

old=95596ea5d3f92722b969ff47293ecfbba7412d6c
git -C "$root" archive "$old" | tar -x -C "$scratch/old-source"
(
  cd "$scratch/old-source"
  cp "$here/fixture_lan1.odin" .
  sed -i '/if arg=="--verify" { verify(); return }/a\	if arg=="--write-fixture-lan1" { write_round_one_fixture(); return }' main.odin
  odin check . -vet -warnings-as-errors
  odin build . -o:none -thread-count:1 -out:"$scratch/old-run/lan1"
)
(
  cd "$scratch/old-run"
  export REWIND_SAVE_DIR="$scratch/compat-profile"
  ./lan1 --write-fixture-lan1
  shopt -s nullglob
  old_tapes=("$REWIND_SAVE_DIR"/replays/*.rewind)
  test "${#old_tapes[@]}" = 1
  printf 'untouched unrelated fixture\n' > "$REWIND_SAVE_DIR/unrelated-settings"
  printf 'untouched unrelated room\n' > "$REWIND_SAVE_DIR/workshop-rooms/unrelated.txt"
  printf 'untouched unrelated practice file\n' > "$REWIND_SAVE_DIR/practice/unrelated.txt"
  ./lan1 --verify-replay "${old_tapes[0]}"
  (cd "$REWIND_SAVE_DIR"; find . -type f -print0 | sort -z | xargs -0 sha256sum) > "$scratch/old-profile.sha"
  "$first" --verify-legacy-profile
  "$first" --verify-replay "${old_tapes[0]}"
  (cd "$REWIND_SAVE_DIR"; find . -type f -print0 | sort -z | xargs -0 sha256sum) > "$scratch/new-profile.sha"
  cmp "$scratch/old-profile.sha" "$scratch/new-profile.sha"
)
printf 'PASS L2 #30: old replay and profile read on new binary, all %s file bytes unchanged\n' "$(wc -l < "$scratch/old-profile.sha")"
