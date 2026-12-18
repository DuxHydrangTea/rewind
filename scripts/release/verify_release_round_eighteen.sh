#!/usr/bin/env bash
set -euo pipefail
ulimit -c 0
pkg=$1
game=$2
scratch=$3
case_dir="$scratch/r18-catalogue"
mkdir "$case_dir"
export REWIND_SAVE_DIR='' XDG_CONFIG_HOME="$case_dir/no-config" PYTHONDONTWRITEBYTECODE=1
cli="$pkg/scripts/rewind_versions.py"
python3 -B "$pkg/scripts/qa/test_rewind_versions.py"
python3 -B "$pkg/scripts/version_notes_test.py"
python3 -B "$pkg/scripts/workshop_versions_test.py"
build=$("$game" --version | awk '$1=="Rewind"{print $2}')
[[ $build =~ ^rewind-lan-[0-9]+$ ]]
sha=$(sha256sum "$game" | cut -d' ' -f1)
tree=$(cat "$pkg/BUILD_SOURCE_TREE")
(
  cd "$case_dir"
  python3 -B "$cli" list --json > catalogue.json
  python3 -B "$cli" list --ui > catalogue.tsv
  python3 -B - "$build" "$sha" "$tree" <<'PY'
import json,sys
from pathlib import Path
b,s,t=sys.argv[1:]
p=json.loads(Path('catalogue.json').read_bytes())
assert p["schema"]==1 and len(p["rows"])==1
r=p["rows"][0]
assert (r["build"],r["binary_sha256"],r["source_tree"])==(b,s,t)
assert r["mode"]=="package" and r["status"]=="consistent" and r["evidence"]=="manifest-only"
assert r["archive_sha256"] is None
assert Path('catalogue.tsv').read_text()==f"REWIND_VERSIONS\t1\n{r['round']}\tconsistent\tpackage\n"
PY
  if python3 -B "$cli" --vault "$case_dir/never-vault" preview "$build" --profile archive-trial --new; then
    printf 'Outer trust unexpectedly inferred from an internal manifest.\n' >&2; exit 1
  fi
  python3 -B "$cli" --vault "$case_dir/never-vault" preview "$build" --profile archive-trial --new --expect-binary "$sha" > preview.json
  python3 -B - "$build" <<'PY'
import json,re,sys
from pathlib import Path
p=json.loads(Path("preview.json").read_bytes())
assert p["action"]=="preview_no_writes" and p["build"]==sys.argv[1] and p["evidence"]=="supplied-binary"
assert p["profile_intent"]=="new" and re.fullmatch(r"[0-9a-f]{64}",p["plan_token"])
PY
  test ! -e "$case_dir/never-vault"
  "$game" --fixture-suspend checkpoint.suspend 1
  "$game" --verify-suspend checkpoint.suspend standard
  "$game" --fixture-replay celebration.rewind
  "$game" --verify-replay celebration.rewind
  test ! -e "$XDG_CONFIG_HOME"
)
printf 'PASS R18 detached package list/version/tree/ELF tuple, explicit trust and no-write preview, native checkpoint + replay\n'
