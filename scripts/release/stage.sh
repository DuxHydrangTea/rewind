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
[[ $version =~ ^rewind-lan-[1-9][0-9]*$ ]]
round=${version#rewind-lan-}
if (( round >= 13 )); then
  python3 "$scratch/source/scripts/qa/check_layout.py" --source "$scratch/source" --repo "$root" --tree "$tree"
  # Cold clone of exactly the tested source tree; never add a ref to the
  # production checkout just to provision this disposable build.
  git init -q -b main "$scratch/source"
  git -c core.autocrlf=false -C "$scratch/source" add --all
  test "$(git -C "$scratch/source" write-tree)" = "$tree"
  git -C "$scratch/source" -c user.name='Rewind QA' -c user.email='qa@localhost' commit -qm 'Exact staged source for an isolated build'
  git clone -q --no-local --no-tags --single-branch --branch main "$scratch/source" "$scratch/clean-source"
  (
    cd "$scratch/clean-source"
    test "$(git rev-parse HEAD^{tree})" = "$tree"
    odin check . -vet -warnings-as-errors
    for package in geometry timing chapters workshop replay profile; do
      odin test "src/$package" -vet -warnings-as-errors
    done
    if (( round >= 19 )); then odin test src/story -vet -warnings-as-errors; fi
    odin check src/ui -no-entry-point -vet -warnings-as-errors
    odin build . -o:none -thread-count:1 -out:"$scratch/source/ghost_ledger"
    test -z "$(git status --porcelain)"
  )
  printf 'PASS clean clone: actual Odin packages compiled from exact source tree %s\n' "$tree"
else
  odin check . -vet -warnings-as-errors
  odin build . -o:none -thread-count:1 -out:ghost_ledger
fi
# Packaged managed launch rejects binaries writable by other users.
chmod 0755 ghost_ledger
printf '%s\n' "$tree" > BUILD_SOURCE_TREE
# Use recursive Git tree membership, plus only the two generated release
# entries. No cwd glob, private checkout .git, stale binaries or user data.
{
  git -C "$root" ls-tree -rz --name-only "$tree" | while IFS= read -r -d '' path; do printf './%s\0' "$path"; done
  printf './ghost_ledger\0./BUILD_SOURCE_TREE\0'
} | sort -z > "$scratch/package-members"
xargs -0 sha256sum < "$scratch/package-members" > SHA256SUMS
archive="$scratch/$version-linux-x86_64.tar.gz"
{ cat "$scratch/package-members"; printf './SHA256SUMS\0'; } | sort -z | \
  tar --null --no-recursion --owner=0 --group=0 --numeric-owner --mtime="@${SOURCE_DATE_EPOCH:-0}" -czf "$archive" -T -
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
  bash "$scratch/extracted/scripts/release/verify_release_round_two.sh" "$root" "$tree" "$scratch/standalone/$version" "$scratch"
fi
if (( round >= 3 )); then
  bash "$scratch/extracted/scripts/release/verify_release_round_three.sh" "$root" "$scratch/standalone/$version" "$scratch"
fi
if (( round >= 4 )); then
  bash "$scratch/extracted/scripts/release/verify_release_round_four.sh" "$root" "$scratch/standalone/$version" "$scratch"
fi
if (( round >= 5 )); then
  bash "$scratch/extracted/scripts/release/verify_release_round_five.sh" "$root" "$scratch/standalone/$version" "$scratch"
  if [[ $version == rewind-lan-5 && ${REWIND_QA_COMPARE:-0} == 1 ]]; then
    bash "$scratch/extracted/scripts/release/compare_perf_round_five.sh" "$root" "$scratch/standalone/$version" "$scratch"
  fi
fi
if (( round >= 6 )); then
  PYTHONDONTWRITEBYTECODE=1 python3 "$scratch/extracted/scripts/qa/test_rewind_profiles.py"
  python3 "$scratch/extracted/scripts/rewind_profiles.py" --vault "$scratch/profile-vault" create standalone
  python3 "$scratch/extracted/scripts/rewind_profiles.py" --vault "$scratch/profile-vault" snapshot standalone clean
  python3 "$scratch/extracted/scripts/rewind_profiles.py" --vault "$scratch/profile-vault" verify clean
  python3 "$scratch/extracted/scripts/rewind_profiles.py" --vault "$scratch/profile-vault" restore clean new-copy
fi
if (( round >= 7 )); then
  bash "$scratch/extracted/scripts/release/verify_release_round_seven.sh" "$root" "$scratch/standalone/$version" "$scratch"
fi
if (( round >= 8 )); then
  bash "$scratch/extracted/scripts/release/verify_release_round_eight.sh" "$root" "$scratch/standalone/$version" "$scratch"
fi
if (( round >= 9 )); then
  bash "$scratch/extracted/scripts/release/verify_release_round_nine.sh" "$root" "$scratch/standalone/$version" "$scratch"
fi
if (( round >= 10 )); then
  bash "$scratch/extracted/scripts/release/verify_release_round_ten.sh" "$root" "$scratch/standalone/$version" "$scratch"
fi
if (( round >= 11 )); then
  bash "$scratch/extracted/scripts/release/verify_release_round_eleven.sh" "$root" "$scratch/standalone/$version" "$scratch"
fi
if (( round >= 12 )); then
  bash "$scratch/extracted/scripts/release/verify_release_round_twelve.sh" "$root" "$scratch/standalone/$version" "$scratch"
fi
if (( round >= 13 )); then
  bash "$scratch/extracted/scripts/release/verify_release_round_thirteen.sh" "$root" "$tree" "$scratch/standalone/$version" "$scratch"
fi
if (( round >= 14 )); then
  bash "$scratch/extracted/scripts/release/verify_release_round_fourteen.sh" "$scratch/standalone/$version" "$scratch"
fi
if (( round >= 15 )); then
  bash "$scratch/extracted/scripts/release/verify_release_round_fifteen.sh" "$scratch/standalone/$version" "$scratch"
fi
if (( round >= 16 )); then
  bash "$scratch/extracted/scripts/release/verify_release_round_sixteen.sh" "$scratch/standalone/$version" "$scratch"
fi
if (( round >= 17 )); then
  bash "$scratch/extracted/scripts/release/verify_release_round_seventeen.sh" "$scratch/standalone/$version" "$scratch"
fi
if (( round >= 18 )); then
  bash "$scratch/extracted/scripts/release/verify_release_round_eighteen.sh" "$scratch/extracted" "$scratch/standalone/$version" "$scratch"
fi
if (( round >= 19 )); then
  bash "$scratch/extracted/scripts/release/verify_release_round_nineteen.sh" "$root" "$scratch/extracted" "$scratch/standalone/$version" "$scratch"
fi
if (( round >= 20 )); then
  bash "$scratch/extracted/scripts/release/verify_release_round_twenty.sh" "$root" "$scratch/extracted" "$scratch/standalone/$version" "$scratch"
fi
if (( round >= 21 )); then
  bash "$scratch/extracted/scripts/release/verify_release_round_twenty_one.sh" "$root" "$scratch/extracted" "$scratch/standalone/$version" "$scratch"
fi
if (( round >= 22 )); then
  bash "$scratch/extracted/scripts/release/verify_release_round_twenty_two.sh" "$root" "$scratch/extracted" "$scratch/standalone/$version" "$scratch"
fi
if (( round >= 23 )); then
  bash "$scratch/extracted/scripts/release/verify_release_round_twenty_three.sh" "$scratch/extracted" "$scratch/standalone/$version" "$scratch"
fi
if (( round >= 24 )); then
  (
    export REWIND_SAVE_DIR='' XDG_CONFIG_HOME="$scratch/lan24-no-profile"
    "$scratch/standalone/$version" --verify-ferry-desk
    cd "$scratch/extracted"
    odin test src/game -vet -warnings-as-errors -o:none -thread-count:1 -out:"$scratch/lan24-desk-unit"
    test ! -e "$XDG_CONFIG_HOME"
  )
fi
if [[ -n ${REWIND_QA_XVFB:-} ]]; then
  flags=(--check-drill)
  if (( round >= 2 )); then flags+=(--check-training); fi
  if (( round >= 3 )); then flags+=(--check-station); fi
  if (( round >= 4 )); then flags+=(--check-challenge --check-journey); fi
  python3 "$scratch/extracted/scripts/qa/verify_frontend.py" --game "$scratch/standalone/$version" --xvfb "$REWIND_QA_XVFB" "${flags[@]}"
  if [[ $version == rewind-lan-6 ]]; then
    PYTHONDONTWRITEBYTECODE=1 python3 "$scratch/extracted/scripts/qa/verify_profile_help_frontend.py" --game "$scratch/standalone/$version" --xvfb "$REWIND_QA_XVFB"
  fi
  if [[ $version == rewind-lan-7 ]]; then
    PYTHONDONTWRITEBYTECODE=1 python3 "$scratch/extracted/scripts/qa/verify_water_frontend.py" --game "$scratch/standalone/$version" --xvfb "$REWIND_QA_XVFB"
  fi
  if [[ $version == rewind-lan-8 ]]; then
    PYTHONDONTWRITEBYTECODE=1 python3 "$scratch/extracted/scripts/qa/verify_pack_frontend.py" --game "$scratch/standalone/$version" --xvfb "$REWIND_QA_XVFB"
  fi
  if [[ $version == rewind-lan-9 ]]; then
    PYTHONDONTWRITEBYTECODE=1 python3 "$scratch/extracted/scripts/qa/verify_rhythm_frontend.py" --game "$scratch/standalone/$version" --xvfb "$REWIND_QA_XVFB"
  fi
  if [[ $version == rewind-lan-10 ]]; then
    PYTHONDONTWRITEBYTECODE=1 python3 "$scratch/extracted/scripts/qa/verify_resume_round_ten.py" --game "$scratch/standalone/$version" --xvfb "$REWIND_QA_XVFB"
    PYTHONDONTWRITEBYTECODE=1 python3 "$scratch/extracted/scripts/qa/verify_suspend_mismatch_frontend.py" --game "$scratch/standalone/$version" --xvfb "$REWIND_QA_XVFB"
  fi
  if [[ $version == rewind-lan-11 ]]; then
    PYTHONDONTWRITEBYTECODE=1 python3 "$scratch/extracted/scripts/qa/verify_cable_frontend.py" --game "$scratch/standalone/$version" --xvfb "$REWIND_QA_XVFB"
  fi
  if [[ $version == rewind-lan-12 ]]; then
    PYTHONDONTWRITEBYTECODE=1 python3 "$scratch/extracted/scripts/qa/verify_migration_round_twelve.py" --manager "$scratch/extracted/scripts/rewind_profiles.py" --old10 "$scratch/migration-old-10" --old11 "$scratch/migration-old-11" --game "$scratch/standalone/$version" --xvfb "$REWIND_QA_XVFB"
    PYTHONDONTWRITEBYTECODE=1 python3 "$scratch/extracted/scripts/qa/verify_localization_round_twelve.py" --game "$scratch/standalone/$version" --legacy "$scratch/migration-old-10" --xvfb "$REWIND_QA_XVFB"
  fi
  if [[ $version == rewind-lan-13 ]]; then
    PYTHONDONTWRITEBYTECODE=1 python3 "$scratch/extracted/scripts/qa/verify_migration_round_twelve.py" --manager "$scratch/extracted/scripts/rewind_profiles.py" --old10 "$scratch/migration-old-10" --old11 "$scratch/migration-old-11" --game "$scratch/standalone/$version" --xvfb "$REWIND_QA_XVFB"
    PYTHONDONTWRITEBYTECODE=1 python3 "$scratch/extracted/scripts/qa/verify_readability_round_thirteen.py" --game "$scratch/standalone/$version" --before "$scratch/lan12-layout-old" --xvfb "$REWIND_QA_XVFB"
  fi
  if [[ $version == rewind-lan-14 ]]; then
    PYTHONDONTWRITEBYTECODE=1 python3 "$scratch/extracted/scripts/qa/verify_lien_khu_frontend.py" --game "$scratch/standalone/$version" --xvfb "$REWIND_QA_XVFB"
  fi
  if [[ $version == rewind-lan-15 ]]; then
    PYTHONDONTWRITEBYTECODE=1 python3 "$scratch/extracted/scripts/qa/verify_render_quality_frontend.py" --game "$scratch/standalone/$version" --xvfb "$REWIND_QA_XVFB"
  fi
  if [[ $version == rewind-lan-16 ]]; then
    PYTHONDONTWRITEBYTECODE=1 python3 "$scratch/extracted/scripts/qa/verify_trace_frontend.py" --game "$scratch/standalone/$version" --xvfb "$REWIND_QA_XVFB"
  fi
  if [[ $version == rewind-lan-17 ]]; then
    PYTHONDONTWRITEBYTECODE=1 python3 "$scratch/extracted/scripts/qa/verify_echo_links_frontend.py" --game "$scratch/standalone/$version" --xvfb "$REWIND_QA_XVFB"
  fi
  if [[ $version == rewind-lan-18 ]]; then
    PYTHONDONTWRITEBYTECODE=1 python3 "$scratch/extracted/scripts/qa/verify_version_catalogue_frontend.py" --game "$scratch/standalone/$version" --xvfb "$REWIND_QA_XVFB"
  fi
  if [[ $version == rewind-lan-19 ]]; then
    PYTHONDONTWRITEBYTECODE=1 python3 "$scratch/extracted/scripts/qa/verify_story_frontend.py" --game "$scratch/standalone/$version" --xvfb "$REWIND_QA_XVFB"
    PYTHONDONTWRITEBYTECODE=1 python3 "$scratch/extracted/scripts/qa/story_route/window.py" --game "$scratch/standalone/$version" --xvfb "$REWIND_QA_XVFB"
  fi
  if [[ $version == rewind-lan-20 ]]; then
    PYTHONDONTWRITEBYTECODE=1 python3 "$scratch/extracted/scripts/qa/verify_momentum_frontend.py" --game "$scratch/standalone/$version" --xvfb "$REWIND_QA_XVFB"
    PYTHONDONTWRITEBYTECODE=1 python3 "$scratch/extracted/scripts/qa/verify_momentum_rewind_frontend.py" --game "$scratch/standalone/$version" --xvfb "$REWIND_QA_XVFB"
  fi
  if [[ $version == rewind-lan-21 ]]; then
    PYTHONDONTWRITEBYTECODE=1 python3 "$scratch/extracted/scripts/qa/verify_dispatch_frontend.py" --game "$scratch/standalone/$version" --xvfb "$REWIND_QA_XVFB"
    PYTHONDONTWRITEBYTECODE=1 python3 "$scratch/extracted/scripts/qa/verify_ferry_coop_controls_frontend.py" --game "$scratch/standalone/$version" --xvfb "$REWIND_QA_XVFB"
  fi
  if [[ $version == rewind-lan-22 ]]; then
    PYTHONDONTWRITEBYTECODE=1 python3 "$scratch/extracted/scripts/qa/verify_trip_practice_frontend.py" --game "$scratch/standalone/$version" --xvfb "$REWIND_QA_XVFB"
    PYTHONDONTWRITEBYTECODE=1 python3 "$scratch/extracted/scripts/qa/verify_coach_controls_frontend.py" --game "$scratch/standalone/$version" --xvfb "$REWIND_QA_XVFB"
  fi
  if [[ $version == rewind-lan-23 ]]; then
    PYTHONDONTWRITEBYTECODE=1 python3 "$scratch/extracted/scripts/qa/verify_story_receipt_frontend.py" --game "$scratch/standalone/$version" --xvfb "$REWIND_QA_XVFB"
    PYTHONDONTWRITEBYTECODE=1 python3 "$scratch/extracted/scripts/qa/verify_story_journal_frontend.py" --game "$scratch/standalone/$version" --xvfb "$REWIND_QA_XVFB"
  fi
  if [[ $version == rewind-lan-24 ]]; then
    PYTHONDONTWRITEBYTECODE=1 python3 "$scratch/extracted/scripts/qa/verify_ferry_desk_frontend.py" --game "$scratch/standalone/$version" --xvfb "$REWIND_QA_XVFB"
    PYTHONDONTWRITEBYTECODE=1 python3 "$scratch/extracted/scripts/qa/verify_dispatch_desk_frontend.py" --game "$scratch/standalone/$version" --xvfb "$REWIND_QA_XVFB"
  fi
  if [[ $version == rewind-lan-5 && ${REWIND_QA_STRESS:-0} == 1 ]]; then
    python3 "$scratch/extracted/scripts/qa/verify_perf_round_five.py" --game "$scratch/standalone/$version" --xvfb "$REWIND_QA_XVFB" --expect-cooperative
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
