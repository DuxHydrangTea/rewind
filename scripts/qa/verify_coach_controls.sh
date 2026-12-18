#!/usr/bin/env bash
# Independent native LAN22 tests with the exact production package in a private copy.
set -euo pipefail
umask 077
ulimit -c 0
test "$#" -le 1
here=$(cd -- "$(dirname -- "$0")" && pwd -P)
source_root=$(cd -- "${1:-"$here/../.."}" && pwd -P)
test -f "$source_root/VERSION" && test ! -L "$source_root/VERSION"
test -d "$source_root/src" && test ! -L "$source_root/src"
scratch=$(mktemp -d /tmp/rewind-coach-controls.XXXXXXXX)
trap 'rm -rf -- "$scratch"' EXIT
cp -- "$source_root/VERSION" "$scratch/VERSION"
mkdir -- "$scratch/src"
for pkg in chapters game geometry profile replay story timing ui workshop; do
    source="$source_root/src/$pkg"
    test -d "$source" && test ! -L "$source"
    mkdir -- "$scratch/src/$pkg"
    find "$source" -maxdepth 1 -type f -name '*.odin' -exec cp --no-dereference -- {} "$scratch/src/$pkg" \;
done
fixture="$scratch/src/game/coach_acceptance.odin"
test ! -e "$fixture"
cp -- "$here/coach_controls/coach_acceptance.odin" "$fixture"
cd "$scratch"
export REWIND_SAVE_DIR='' XDG_CONFIG_HOME="$scratch/no-user-config" XDG_DATA_HOME="$scratch/no-user-data"
ODIN_TEST_THREADS=1 odin test src/game -out:"$scratch/coach-acceptance" -thread-count:1 \
    -vet -warnings-as-errors -define:ODIN_TEST_THREADS=1
test ! -e "$XDG_CONFIG_HOME" && test ! -e "$XDG_DATA_HOME"
