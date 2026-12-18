#!/usr/bin/env bash
# No source/asset directory is available to this extracted executable.
set -euo pipefail
ulimit -c 0
export REWIND_SAVE_DIR='' XDG_CONFIG_HOME="$2/r14-no-profile"
game=$1
tmp="$2/r14-extracted-proof"
mkdir "$tmp"
cd "$tmp"
"$game" --verify-lien-khu
"$game" --fixture-lien-khu linked.rpk
"$game" --verify-pack linked.rpk
"$game" --fixture-pack benches.rpk
! cmp -s linked.rpk benches.rpk
sha256sum linked.rpk benches.rpk > seal
for id in 1 4 7; do
  expected=$("$game" --fixture-lien-khu-replay "room-$id.rewind" "$id" | awk '$1=="REPLAY_DIGEST"{print $2}')
  [[ $expected =~ ^[[:xdigit:]]{16}$ ]]
  sha256sum "room-$id.rewind" >> seal
  observed=$("$game" --verify-pack-replay "room-$id.rewind" linked.rpk | awk '$1=="REPLAY_DIGEST"{print $2}')
  test "$expected" = "$observed"
  if "$game" --verify-pack-replay "room-$id.rewind" benches.rpk > wrong 2>&1; then echo "Wrong sample accepted"; exit 1; fi
  printf 'PASS R14 standalone native room %d: ordered mix proof %s\n' "$id" "$expected"
done
sha256sum --quiet -c seal
test ! -e "$XDG_CONFIG_HOME"
printf 'PASS R14 extracted only: distinct pack, three exact proof runs, scope rejection, no profile write\n'
