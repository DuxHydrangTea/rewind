#!/usr/bin/env bash
# Build and verify a packaged Linux executable without the working tree.
set -euo pipefail
ulimit -c 0
root=$(git rev-parse --show-toplevel)
tree=$(git rev-parse --verify "${1:-HEAD}^{tree}")
test "$(uname -m)" = x86_64
scratch=$(mktemp -d "${TMPDIR:-/tmp}/rewind-release.XXXXXX")
trap 'rm -rf -- "$scratch"' EXIT
mkdir "$scratch/source" "$scratch/extracted" "$scratch/standalone"
git -C "$root" archive --format=tar "$tree" | tar -x -C "$scratch/source"
cd "$scratch/source"
version=$(tr -d '\n' < VERSION)
[[ $version =~ ^rewind-lan-[0-9]+$ ]]
odin check . -vet -warnings-as-errors
odin build . -o:none -thread-count:1 -out:ghost_ledger
printf '%s\n' "$tree" > BUILD_SOURCE_TREE
find . -type f -print0 | sort -z | xargs -0 sha256sum > "$scratch/SHA256SUMS"
mv "$scratch/SHA256SUMS" SHA256SUMS
archive="$scratch/$version-linux-x86_64.tar.gz"
tar --sort=name --owner=0 --group=0 --numeric-owner --mtime="@${SOURCE_DATE_EPOCH:-0}" -czf "$archive" .
tar -xzf "$archive" -C "$scratch/extracted"
(
  cd "$scratch/extracted"
  sha256sum -c SHA256SUMS
  cp ghost_ledger "$scratch/standalone/$version"
)
(
  cd "$scratch/standalone"
  unset REWIND_EDITOR_VERIFY_DIR
  export REWIND_SAVE_DIR='' XDG_CONFIG_HOME="$scratch/empty-profile"
  "./$version" --version
  mkdir "$scratch/editor-qa"
  REWIND_EDITOR_VERIFY_DIR="$scratch/editor-qa" "./$version" --verify
  "./$version" --smoke
  "./$version" --benchmark
)
if [[ $version == rewind-lan-2 ]]; then
  bash "$scratch/extracted/scripts/verify_release_round_two.sh" "$root" "$tree" "$scratch/standalone/$version" "$scratch"
fi
if [[ $version == rewind-lan-[345] ]]; then
  bash "$scratch/extracted/scripts/verify_release_round_three.sh" "$root" "$scratch/standalone/$version" "$scratch"
fi
if [[ $version == rewind-lan-[45] ]]; then
  bash "$scratch/extracted/scripts/verify_release_round_four.sh" "$root" "$scratch/standalone/$version" "$scratch"
fi
if [[ $version == rewind-lan-5 ]]; then
  bash "$scratch/extracted/scripts/verify_release_round_five.sh" "$root" "$scratch/standalone/$version" "$scratch"
  if [[ ${REWIND_QA_COMPARE:-0} == 1 ]]; then
    bash "$scratch/extracted/scripts/compare_perf_round_five.sh" "$root" "$scratch/standalone/$version" "$scratch"
  fi
fi
if [[ -n ${REWIND_QA_XVFB:-} ]]; then
  flags=(--check-drill)
  if [[ $version == rewind-lan-[2345] ]]; then flags+=(--check-training); fi
  if [[ $version == rewind-lan-[345] ]]; then flags+=(--check-station); fi
  if [[ $version == rewind-lan-[45] ]]; then flags+=(--check-challenge --check-journey); fi
  python3 "$scratch/extracted/scripts/verify_frontend.py" --game "$scratch/standalone/$version" --xvfb "$REWIND_QA_XVFB" "${flags[@]}"
  if [[ $version == rewind-lan-5 && ${REWIND_QA_STRESS:-0} == 1 ]]; then
    python3 "$scratch/extracted/scripts/verify_perf_round_five.py" --game "$scratch/standalone/$version" --xvfb "$REWIND_QA_XVFB" --expect-cooperative
  fi
fi
out="$root/dist"
mkdir -p "$out"
# Keep already shipped versions intact; different bytes need a new version.
if [[ -e "$out/$version" ]] || [[ -e "$out/$version-linux-x86_64.tar.gz" ]]; then
  cmp "$scratch/standalone/$version" "$out/$version"
  cmp "$archive" "$out/$version-linux-x86_64.tar.gz"
  printf 'Verified artifacts already exist for %s.\n' "$version"
  exit 0
fi
install -m 0755 "$scratch/standalone/$version" "$out/$version.next"
install -m 0644 "$archive" "$out/$version-linux-x86_64.tar.gz.next"
mv -f "$out/$version.next" "$out/$version"
mv -f "$out/$version-linux-x86_64.tar.gz.next" "$out/$version-linux-x86_64.tar.gz"
sha256sum "$out/$version" "$out/$version-linux-x86_64.tar.gz"
printf 'PASS release: verified archive; standalone binary launched with no source or assets; source tree %s\n' "$tree"
