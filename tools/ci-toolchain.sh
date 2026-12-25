#!/usr/bin/env bash
# Supply verified, isolated tools to this job. Never stage them in the ZIP.
set -euo pipefail
: "${RUNNER_TEMP:?expected isolated CI scratch directory}"
: "${GITHUB_ENV:?expected GitHub Actions environment file}"
toolroot="$(mktemp -d "$RUNNER_TEMP/blood-ci.XXXXXXXX")"
mkdir -p "$toolroot"/{blood,zig}
cd "$toolroot"
fetch() {
    curl --proto '=https' --proto-redir '=https' --fail --location --silent --show-error \
        --retry 3 --max-time 240 --output "$1" "$2"
    printf '%s  %s\n' "$3" "$1" | sha256sum --check -
}
fetch blood.tar.gz \
    https://github.com/anomalyco/blood/releases/download/v0.0.22/blood-0.0.22-linux-x86_64.tar.gz \
    f2189452575967f00d754e8a9c67dc6a915f9d8e8110b65514dcf52547e20b7b
fetch zig.tar.xz \
    https://ziglang.org/download/0.14.1/zig-x86_64-linux-0.14.1.tar.xz \
    24aeeec8af16c381934a6cd7d95c807a8cb2cf7df9fa40d359aa884195c4716c
tar --extract --gzip --file=blood.tar.gz --directory=blood
tar --extract --xz --file=zig.tar.xz --directory=zig --strip-components=1
"$toolroot/blood/blood" --version
"$toolroot/zig/zig" version
printf 'BLOOD=%s\nZIG=%s\n' "$toolroot/blood/blood" "$toolroot/zig/zig" >>"$GITHUB_ENV"
# Reuse this job's compiled resource compiler for the separate probe.
printf 'ZIG_GLOBAL_CACHE_DIR=%s\n' "$toolroot/zig-global" >>"$GITHUB_ENV"
