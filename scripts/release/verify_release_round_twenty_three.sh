#!/usr/bin/env bash
# Story boundaries are distinct from suspends, campaign progress and replays.
set -euo pipefail
ulimit -c 0
package=$1 game=$2 scratch=$3
export REWIND_SAVE_DIR='' XDG_CONFIG_HOME="$scratch/lan23-no-profile" PYTHONDONTWRITEBYTECODE=1
"$game" --verify-story-receipts
"$game" --verify-story-journal
(cd "$package"; odin test src/game -vet -warnings-as-errors -o:none -thread-count:1 -out:"$scratch/lan23-journal-unit")
python3 -B "$package/scripts/qa/story_archive/check.py" --source "$package"
python3 -B "$package/scripts/qa/story_receipts/run.py" --source "$package"
test ! -e "$XDG_CONFIG_HOME"
printf 'PASS LAN23: actual Story boundaries persist; archive follows earned receipts and rehearsal is write-free\n'
