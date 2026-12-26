#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
pin="$(git ls-tree HEAD -- bloodcue-core | awk '$1 == "160000" && $2 == "commit" {print $3}')"
if [[ -z "$pin" || ! -d bloodcue-core || ! -e bloodcue-core/.git || "$pin" != "$(git -C bloodcue-core rev-parse HEAD)" ]]; then
  echo 'Run git submodule update --init before building the pinned Core.' >&2
  exit 1
fi
exec ./bloodcue-core/tools/build-player.sh local "$@"
