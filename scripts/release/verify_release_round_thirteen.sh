#!/usr/bin/env bash
# Old and reorganized code emit complete native proof bytes independently.
set -euo pipefail
ulimit -c 0
root=$1 tree=$2 newer=$3 scratch=$4
here=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
legacy=1695a87ea004bfc21755667f5528d9e0751c9ba8
old="$scratch/lan12-layout-old"
writer="$scratch/lan13-layout-writer"
for pair in "12:$legacy" "13:$tree"; do
  n=${pair%%:*}; source_tree=${pair#*:}
  path="$scratch/r13-archive-$n"
  mkdir "$path"
  git -C "$root" archive "$source_tree" | tar -x -C "$path"
  (
    cd "$path"
    test "$(cat VERSION)" = "rewind-lan-$n"
    PYTHONDONTWRITEBYTECODE=1 python3 "$here/add_archive_fixtures.py" "$path" campaign station pack
    odin check . -vet -warnings-as-errors
    if (( n == 12 )); then out=$old; else out=$writer; fi
    odin build . -o:none -thread-count:1 -out:"$out"
    chmod 0755 "$out"
  )
done

build_tapes() (
  exe=$1 work=$2
  mkdir "$work"
  cd "$work"
  export REWIND_SAVE_DIR="$work" XDG_CONFIG_HOME="$work/no-config"
  "$exe" --legacy-test-replays
  "$exe" --legacy-test-station
  "$exe" --legacy-test-pack "$work"
  for id in 1 4 7; do
    "$exe" --fixture-water "tide-$id.rewind" "$id"
    "$exe" --fixture-rhythm "rhythm-$id.rewind" "$id"
  done
  for id in {1..7}; do "$exe" --fixture-cable "cable-$id.rewind" "$id"; done
  for id in 201 202 203; do "$exe" --fixture-challenge "challenge-$id.rewind" "$id"; done
  test ! -e "$XDG_CONFIG_HOME"
)
a="$scratch/exact12-proof-files" b="$scratch/exact13-proof-files"
build_tapes "$old" "$a"
build_tapes "$writer" "$b"
(
  cd "$a"
  export REWIND_SAVE_DIR='' XDG_CONFIG_HOME="$scratch/round13-no-profile"
  "$newer" --verify-source-fingerprints
  cmp test-benches.rpk "$b/test-benches.rpk"
  find . -type f \( -name '*.rewind' -o -name '*.rpk' \) -print0 | sort -z | xargs -0 sha256sum > "$scratch/exact12-proof-sums"
  mapfile -d '' files < <(find . -type f -name '*.rewind' -print0 | sort -z)
  test "${#files[@]}" = 24
  for f in "${files[@]}"; do
    cmp "$f" "$b/$f"
    args=(--verify-replay "$a/$f")
    if [[ ${f##*/} == pack-* ]]; then args=(--verify-pack-replay "$a/$f" "$a/test-benches.rpk"); fi
    before=$("$old" "${args[@]}" | awk '$1=="REPLAY_DIGEST"{print $2}')
    after=$("$newer" "${args[@]}" | awk '$1=="REPLAY_DIGEST"{print $2}')
    [[ $before =~ ^[0-9a-f]{16}$ ]] && test "$before" = "$after"
    printf 'PASS R13 native same proof bytes and terminal %s %s\n' "${f##*/}" "$after"
  done
  sha256sum --quiet -c "$scratch/exact12-proof-sums"
  test ! -e "$XDG_CONFIG_HOME"
)
