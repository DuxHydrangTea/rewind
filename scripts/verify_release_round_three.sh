#!/usr/bin/env bash
# Compare full native simulation outcomes, not only header or file checksums.
set -euo pipefail
# Historical source tree IDs are independent of commit author and timestamps.
ulimit -c 0
root=$1 new=$2 scratch=$3
here=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
revisions=(95596ea5d3f92722b969ff47293ecfbba7412d6c ae97bdb948e1d41fc85195b3c47b29f9ede8f079)
for suffix in 1 2; do
  src="$scratch/lan$suffix-src"
  profile="$scratch/lan$suffix-profile"
  old="$scratch/lan$suffix-legacy"
  mkdir "$src" "$profile"
  git -C "$root" archive "${revisions[suffix-1]}" | tar -x -C "$src"
  (
    cd "$src"
    cp "$here/fixture_legacy_replays.odin" .
    sed -i '/if arg=="--verify" { verify(); return }/a\	if arg=="--legacy-test-replays" { write_legacy_replays(); return }' main.odin
    odin check . -vet -warnings-as-errors
    odin build . -o:none -thread-count:1 -out:"$old"
  )
  REWIND_SAVE_DIR="$profile" "$old" --legacy-test-replays | tee "$scratch/lan$suffix-digests"
  (
    cd "$profile"
    find . -type f -print0 | sort -z | xargs -0 sha256sum > "$scratch/lan$suffix-before.sha"
  )
  for room in 1 4; do
    tapes=("$profile"/replays/room-"$room"-*.rewind)
    test "${#tapes[@]}" = 1 && test -f "${tapes[0]}"
    expected=$(awk -v r="$room" '$1=="OLD_DIGEST" && $2==r { print $3 }' "$scratch/lan$suffix-digests")
    [[ $expected =~ ^[0-9a-f]{16}$ ]]
    REWIND_SAVE_DIR='' "$old" --verify-replay "${tapes[0]}"
    REWIND_SAVE_DIR='' "$new" --verify-replay "${tapes[0]}" | tee "$scratch/new-$suffix-$room"
    test "$(awk '$1=="REPLAY_DIGEST" { print $2 }' "$scratch/new-$suffix-$room")" = "$expected"
    printf 'PASS L3 #30: exact lan-%d room-%d terminal digest %s\n' "$suffix" "$room" "$expected"
  done
  (
    cd "$profile"
    sha256sum --quiet -c "$scratch/lan$suffix-before.sha"
    test "$(find . -type f | wc -l)" = 2
  )
done
