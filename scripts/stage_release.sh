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
odin check . -vet -warnings-as-errors
odin build . -o:none -thread-count:1 -out:ghost_ledger
# Packaged managed launch rejects binaries writable by other users.
chmod 0755 ghost_ledger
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
  mkdir "$scratch/editor-qa"
  REWIND_EDITOR_VERIFY_DIR="$scratch/editor-qa" "./$version" --verify
  "./$version" --smoke
  "./$version" --benchmark
)
if [[ $version == rewind-lan-2 ]]; then
  bash "$scratch/extracted/scripts/verify_release_round_two.sh" "$root" "$tree" "$scratch/standalone/$version" "$scratch"
fi
if (( round >= 3 )); then
  bash "$scratch/extracted/scripts/verify_release_round_three.sh" "$root" "$scratch/standalone/$version" "$scratch"
fi
if (( round >= 4 )); then
  bash "$scratch/extracted/scripts/verify_release_round_four.sh" "$root" "$scratch/standalone/$version" "$scratch"
fi
if (( round >= 5 )); then
  bash "$scratch/extracted/scripts/verify_release_round_five.sh" "$root" "$scratch/standalone/$version" "$scratch"
  if [[ $version == rewind-lan-5 && ${REWIND_QA_COMPARE:-0} == 1 ]]; then
    bash "$scratch/extracted/scripts/compare_perf_round_five.sh" "$root" "$scratch/standalone/$version" "$scratch"
  fi
fi
if (( round >= 6 )); then
  PYTHONDONTWRITEBYTECODE=1 python3 "$scratch/extracted/scripts/test_rewind_profiles.py"
  python3 "$scratch/extracted/scripts/rewind_profiles.py" --vault "$scratch/profile-vault" create standalone
  python3 "$scratch/extracted/scripts/rewind_profiles.py" --vault "$scratch/profile-vault" snapshot standalone clean
  python3 "$scratch/extracted/scripts/rewind_profiles.py" --vault "$scratch/profile-vault" verify clean
  python3 "$scratch/extracted/scripts/rewind_profiles.py" --vault "$scratch/profile-vault" restore clean new-copy
fi
if (( round >= 7 )); then
  bash "$scratch/extracted/scripts/verify_release_round_seven.sh" "$root" "$scratch/standalone/$version" "$scratch"
fi
if (( round >= 8 )); then
  bash "$scratch/extracted/scripts/verify_release_round_eight.sh" "$root" "$scratch/standalone/$version" "$scratch"
fi
if (( round >= 9 )); then
  bash "$scratch/extracted/scripts/verify_release_round_nine.sh" "$root" "$scratch/standalone/$version" "$scratch"
fi
if (( round >= 10 )); then
  bash "$scratch/extracted/scripts/verify_release_round_ten.sh" "$root" "$scratch/standalone/$version" "$scratch"
fi
if (( round >= 11 )); then
  bash "$scratch/extracted/scripts/verify_release_round_eleven.sh" "$root" "$scratch/standalone/$version" "$scratch"
fi
if (( round >= 12 )); then
  bash "$scratch/extracted/scripts/verify_release_round_twelve.sh" "$root" "$scratch/standalone/$version" "$scratch"
fi
if [[ -n ${REWIND_QA_XVFB:-} ]]; then
  flags=(--check-drill)
  if (( round >= 2 )); then flags+=(--check-training); fi
  if (( round >= 3 )); then flags+=(--check-station); fi
  if (( round >= 4 )); then flags+=(--check-challenge --check-journey); fi
  python3 "$scratch/extracted/scripts/verify_frontend.py" --game "$scratch/standalone/$version" --xvfb "$REWIND_QA_XVFB" "${flags[@]}"
  if [[ $version == rewind-lan-6 ]]; then
    PYTHONDONTWRITEBYTECODE=1 python3 "$scratch/extracted/scripts/verify_profile_help_frontend.py" --game "$scratch/standalone/$version" --xvfb "$REWIND_QA_XVFB"
  fi
  if [[ $version == rewind-lan-7 ]]; then
    PYTHONDONTWRITEBYTECODE=1 python3 "$scratch/extracted/scripts/verify_water_frontend.py" --game "$scratch/standalone/$version" --xvfb "$REWIND_QA_XVFB"
  fi
  if [[ $version == rewind-lan-8 ]]; then
    PYTHONDONTWRITEBYTECODE=1 python3 "$scratch/extracted/scripts/verify_pack_frontend.py" --game "$scratch/standalone/$version" --xvfb "$REWIND_QA_XVFB"
  fi
  if [[ $version == rewind-lan-9 ]]; then
    PYTHONDONTWRITEBYTECODE=1 python3 "$scratch/extracted/scripts/verify_rhythm_frontend.py" --game "$scratch/standalone/$version" --xvfb "$REWIND_QA_XVFB"
  fi
  if [[ $version == rewind-lan-10 ]]; then
    PYTHONDONTWRITEBYTECODE=1 python3 "$scratch/extracted/scripts/verify_resume_round_ten.py" --game "$scratch/standalone/$version" --xvfb "$REWIND_QA_XVFB"
    PYTHONDONTWRITEBYTECODE=1 python3 "$scratch/extracted/scripts/verify_suspend_mismatch_frontend.py" --game "$scratch/standalone/$version" --xvfb "$REWIND_QA_XVFB"
  fi
  if [[ $version == rewind-lan-11 ]]; then
    PYTHONDONTWRITEBYTECODE=1 python3 "$scratch/extracted/scripts/verify_cable_frontend.py" --game "$scratch/standalone/$version" --xvfb "$REWIND_QA_XVFB"
  fi
  if [[ $version == rewind-lan-12 ]]; then
    PYTHONDONTWRITEBYTECODE=1 python3 "$scratch/extracted/scripts/verify_migration_round_twelve.py" --manager "$scratch/extracted/scripts/rewind_profiles.py" --old10 "$scratch/migration-old-10" --old11 "$scratch/migration-old-11" --game "$scratch/standalone/$version" --xvfb "$REWIND_QA_XVFB"
    PYTHONDONTWRITEBYTECODE=1 python3 "$scratch/extracted/scripts/verify_localization_round_twelve.py" --game "$scratch/standalone/$version" --legacy "$scratch/migration-old-10" --xvfb "$REWIND_QA_XVFB"
  fi
  if [[ $version == rewind-lan-5 && ${REWIND_QA_STRESS:-0} == 1 ]]; then
    python3 "$scratch/extracted/scripts/verify_perf_round_five.py" --game "$scratch/standalone/$version" --xvfb "$REWIND_QA_XVFB" --expect-cooperative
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
