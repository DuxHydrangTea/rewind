#!/usr/bin/env bash
# Build and verify a packaged Linux executable without the working tree.
set -euo pipefail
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
  "./$version" --verify
  "./$version" --smoke
  "./$version" --benchmark
)
if [[ -n ${REWIND_QA_XVFB:-} ]]; then
  python3 "$scratch/extracted/scripts/verify_frontend.py" --game "$scratch/standalone/$version" --xvfb "$REWIND_QA_XVFB" --check-drill
fi
out="$root/dist"
mkdir -p "$out"
install -m 0755 "$scratch/standalone/$version" "$out/$version.next"
install -m 0644 "$archive" "$out/$version-linux-x86_64.tar.gz.next"
mv -f "$out/$version.next" "$out/$version"
mv -f "$out/$version-linux-x86_64.tar.gz.next" "$out/$version-linux-x86_64.tar.gz"
sha256sum "$out/$version" "$out/$version-linux-x86_64.tar.gz"
printf 'PASS release: verified archive; standalone binary launched with no source or assets; source tree %s\n' "$tree"
