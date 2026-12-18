#!/usr/bin/env bash
# Compile exact production calls plus isolated LAN20 acceptance fixtures.
# No graphical session, player profile, or checkpoint archive is consulted.
set -euo pipefail
umask 077
ulimit -c 0
test "$#" -le 1
here=$(cd -- "$(dirname -- "$0")" && pwd -P)
source_root=$(cd -- "${1:-"$here/../.."}" && pwd -P)
test -f "$source_root/VERSION" && test ! -L "$source_root/VERSION"
test -d "$source_root/src" && test ! -L "$source_root/src"

scratch=$(mktemp -d /tmp/rewind-momentum-acceptance.XXXXXXXX)
trap 'rm -rf -- "$scratch"' EXIT
cp -- "$source_root/VERSION" "$scratch/VERSION"
mkdir "$scratch/src"
for pkg in chapters game geometry profile replay story timing ui workshop; do
    dir="$source_root/src/$pkg"
    test -d "$dir" && test ! -L "$dir"
    target="$scratch/src/$pkg"
    mkdir -- "$target"
    find "$dir" -maxdepth 1 -type f -name '*.odin' -exec cp --no-dereference -- {} "$target" \;
done
fixture="$scratch/src/game/momentum_mechanics_acceptance.odin"
test ! -e "$fixture"
cp -- "$here/momentum_mechanics/momentum_mechanics_acceptance.odin" "$fixture"
cd "$scratch"
export REWIND_SAVE_DIR='' XDG_CONFIG_HOME="$scratch/no-user-config" XDG_DATA_HOME="$scratch/no-user-data"
ODIN_TEST_THREADS=1 odin test src/game -out:"$scratch/momentum-test" -thread-count:1 \
    -vet -warnings-as-errors -define:ODIN_TEST_THREADS=1
test ! -e "$XDG_CONFIG_HOME" && test ! -e "$XDG_DATA_HOME"
