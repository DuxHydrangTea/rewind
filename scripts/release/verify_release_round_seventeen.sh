#!/usr/bin/env bash
# Detached current output, archived exact LAN16 inputs, no personal profile.
set -euo pipefail
ulimit -c 0
new=$1
scratch=$2
old="$scratch/lan16-layout-old"
tmp="$scratch/r17-optical-pack"
mkdir "$tmp"
cd "$tmp"
export REWIND_SAVE_DIR='' XDG_CONFIG_HOME="$tmp/no-profile"
"$new" --verify-echo-links
"$new" --verify-workshop-optical-pack
mkdir old new
for id in {1..7}; do
    f="trace-$id.rewind"
    "$old" --fixture-trace "old/$f" "$id" >/dev/null
    "$new" --fixture-trace "new/$f" "$id" >/dev/null
    cmp "old/$f" "new/$f"
    before=$("$old" --verify-replay "old/$f" | awk '$1=="REPLAY_DIGEST"{print $2}')
    after=$("$new" --verify-replay "old/$f" | awk '$1=="REPLAY_DIGEST"{print $2}')
    [[ $before =~ ^[0-9a-f]{16}$ ]] && test "$before" = "$after"
    printf 'PASS R17 archived LAN16 standalone RWD1 %s exact bytes and %s\n' "$id" "$after"
done
"$new" --fixture-echo-links trace-and-machinery.rpk
test "$(head -c4 trace-and-machinery.rpk)" = RPK2
"$new" --verify-pack trace-and-machinery.rpk
if "$old" --verify-pack trace-and-machinery.rpk; then
    echo 'Unexpected old engine accepted new Pack format' >&2; exit 1
fi
sha256sum trace-and-machinery.rpk old/*.rewind > evidence
if "$new" --fixture-echo-links trace-and-machinery.rpk; then
    echo 'Optical fixture overwrote an existing pack' >&2; exit 1
fi
for id in {1..7}; do
    f="pack-$id.rewind"
    first=$("$new" --fixture-echo-links-replay "$f" "$id" | awk '$1=="REPLAY_DIGEST"{print $2}')
    second=$("$new" --verify-pack-replay "$f" trace-and-machinery.rpk | awk '$1=="REPLAY_DIGEST"{print $2}')
    third=$("$new" --verify-pack-replay "$f" --echo-links | awk '$1=="REPLAY_DIGEST"{print $2}')
    [[ $first =~ ^[0-9a-f]{16}$ ]] && test "$first" = "$second" && test "$second" = "$third"
    sha256sum "$f" >> evidence
    printf 'PASS R17 detached optical Pack room %s / %s\n' "$id" "$third"
done
if "$new" --verify-pack-replay old/trace-4.rewind trace-and-machinery.rpk; then
    echo 'Standalone proof accepted as a Pack proof' >&2; exit 1
fi
if "$new" --verify-pack-replay pack-1.rewind "$scratch/exact12-proof-files/test-benches.rpk"; then
    echo 'Optical proof accepted under old ordered Pack identity' >&2; exit 1
fi
sha256sum --quiet -c evidence
test ! -e "$XDG_CONFIG_HOME"
