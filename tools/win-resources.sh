#!/usr/bin/env bash
# Run only in a new build directory. No SDK headers or external resources.
set -euo pipefail
: "${ZIG:?}" "${WIN_ABI:?}" "${1:?path to the staged version file}" "${2:?name of executable}"
assets="$(cd "$(dirname "$0")"/../resources && pwd)"
artifact="$2"
[[ "$artifact" =~ ^[a-zA-Z0-9]+\.exe$ ]]
version=$(sed -n 's/^priv const PROJECT_VERSION:str="\([^"]*\)"$/\1/p' "$1")
commit=$(sed -n 's/^priv const COMMIT_ID:str="\([^"]*\)"$/\1/p' "$1")
arch=$(sed -n 's/^priv const ARCH_LABEL:str="\([^"]*\)"$/\1/p' "$1")
[[ "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+(-[a-zA-Z0-9.-]+)?$ ]]
[[ "$commit" =~ ^([[:xdigit:]]{40}|development)$ ]]
[[ "$arch" == x64 || "$arch" == ARM64 ]]
numeric="${version%%-*}.0"
flags=0
if [[ "$version" == *-* ]]; then flags=2; fi
cp "$assets/niconeon.ico" .
sed "s/@NUMERIC@/$numeric/g" "$assets/player.manifest" >player.manifest
sed -e "s/@NUMERIC@/${numeric//./,}/g" -e "s/@FLAGS@/$flags/g" -e "s/@COMMIT@/$commit/g" \
    -e "s/@VERSION@/$version/g" -e "s/@ARTIFACT@/$artifact/g" -e "s/@ARCH@/$arch/g" \
    "$assets/player.rc" >player.rc
"$ZIG" rc /:no-preprocess /:target "$WIN_ABI" /:output-format coff player.rc player-resources.o
