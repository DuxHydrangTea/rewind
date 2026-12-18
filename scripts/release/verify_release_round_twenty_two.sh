#!/usr/bin/env bash
# Optional coaching must not change native simulation, releases, or receipts.
set -euo pipefail
ulimit -c 0
root=$1 package=$2 game=$3 scratch=$4
old="$root/dist/rewind-lan-21"
old_sha=1189c9f9824ead0bd12cae132e8f12c136e8e22ea7bb80ffa54290849029912b
if [[ ! -f "$old" ]]; then
  old_archive="$root/dist/rewind-lan-21-linux-x86_64.tar.gz"
  if [[ ! -f "$old_archive" ]]; then
    printf 'Need the verified historical LAN21 ELF or archive in dist/ for exact parity.
' >&2
    exit 1
  fi
  printf 'db8e2f0f6f45db30a91bef82ee31fb474239ee7c33554a2a2e28f53ec6f8d8a6  %s
' "$old_archive" | sha256sum -c -
  old="$scratch/lan21-coach-parity"
  tar -xOf "$old_archive" ./ghost_ledger >"$old"
  chmod 0755 "$old"
fi
printf '%s  %s
' "$old_sha" "$old" | sha256sum -c -
export REWIND_SAVE_DIR='' XDG_CONFIG_HOME="$scratch/lan22-profile-off" PYTHONDONTWRITEBYTECODE=1
"$game" --verify-trip
(cd "$package"; odin test src/game -vet -warnings-as-errors -o:none -thread-count:1 -out:"$scratch/lan22-unit")
bash "$package/scripts/qa/verify_coach_controls.sh" "$package"
python3 -B "$package/scripts/qa/coaching_return/check.py" --source "$package"
python3 -B "$package/scripts/qa/coaching_return/parity.py" --game "$game" --baseline "$old"
test ! -e "$XDG_CONFIG_HOME"
printf 'PASS LAN22: live evidence and optional isolated drills; legacy records untouched\n'
