#!/usr/bin/env bash
set -euo pipefail
ulimit -c 0
new=$1
tmp="$2/r16-trace"
mkdir "$tmp"
cd "$tmp"
export REWIND_SAVE_DIR='' XDG_CONFIG_HOME="$tmp/no-profile"
"$new" --verify-trace
"$new" --verify-workshop-trace
for i in {1..7}; do
  f="trace-$i.rewind"
  expected=$("$new" --fixture-trace "$f" "$i" | awk '$1=="REPLAY_DIGEST"{print $2}')
  [[ $expected =~ ^[[:xdigit:]]{16}$ ]]
  sha256sum "$f" >> prior
  observed=$("$new" --verify-replay "$f" | awk '$1=="REPLAY_DIGEST"{print $2}')
  test "$expected" = "$observed"
  printf 'PASS R16 detached native RWD1 %d / %s\n' "$((600+i))" "$expected"
done
sha256sum --quiet -c prior
test ! -e "$XDG_CONFIG_HOME"
# Reject a truncated real packet without creating a profile.
head -c 70 trace-4.rewind > short.rewind
if "$new" --verify-replay short.rewind; then echo "Unexpected truncated replay accepted"; exit 1; fi
test ! -e "$XDG_CONFIG_HOME"
