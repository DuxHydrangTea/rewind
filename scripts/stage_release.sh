#!/usr/bin/env bash
# Stable public launcher; release internals and historical fixtures are separate.
set -euo pipefail
here=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
exec bash "$here/release/stage.sh" "$@"
