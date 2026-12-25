#!/usr/bin/env bash
# Linux x64 host, Windows x64 target. No C/C++ or Go application sources.
set -euo pipefail
root="$(cd "$(dirname "$0")" && pwd)"
: "${BLOOD:?Absolute path to official blood 0.0.22}"
: "${ZIG:?Absolute path to zig 0.14.1}"
export ZIG
kind="${1:-app}"
if [[ "$#" -gt 1 || ( "$kind" != app && "$kind" != --probe ) ]]; then
  printf 'Usage: %s [--probe]\n' "$0" >&2
  exit 64
fi
artifact=BloodNiconeon.exe
[[ "$BLOOD" == /* && "$ZIG" == /* ]]
[[ "$("$BLOOD" --version)" == "blood 0.0.22 "* ]]
[[ "$("$ZIG" version)" == "0.14.1" ]]
work="$(mktemp -d "$root/rebuild-XXXXXX")"
mkdir -p "$work/app" "$work/obj"
cp "$root"/source/*.blood "$work/app/"
cp "$root/source/package.lock" "$work/app/"
if [[ "$kind" == --probe ]]; then
  artifact=NiconeonProbe.exe
  sed -i '/^pub fn main()/,$d' "$work/app/main.blood"
  cp "$root"/tests/native/*.blood "$work/app/"
fi
commit="$(git -C "$root" rev-parse HEAD 2>/dev/null || printf development)"
if [[ "$commit" =~ ^[[:xdigit:]]{40}$ ]]; then sed -i "s/\"development\"/\"$commit\"/" "$work/app/version.blood"; fi
export ZIG_GLOBAL_CACHE_DIR="${ZIG_GLOBAL_CACHE_DIR:-$work/zig-cache}"
export ZIG_LOCAL_CACHE_DIR="${ZIG_LOCAL_CACHE_DIR:-$work/zig-local}"
export BLOOD_CC="$work/blood-cc"
cat >"$BLOOD_CC" <<'WRAPPER'
#!/usr/bin/env bash
exec "$ZIG" cc "$@"
WRAPPER
chmod +x "$BLOOD_CC"
cd "$work/app"
"$BLOOD" pkg fetch
"$BLOOD" check
if [[ "$kind" == app ]]; then "$BLOOD" test --engine vm; fi
"$BLOOD" build --release --emit ir --target x86_64-pc-windows-msvc -o "$work/ir"
cd "$work"
printf '%s\n' ir/*.ll | xargs -P 4 -n 1 bash -c '
  "$ZIG" cc -target x86_64-windows-gnu -march=haswell -O2 -Wno-override-module -c "$0" -o "obj/${0##*/}.o"
'
"$ZIG" cc -target x86_64-windows-gnu -O2 obj/*.o -Wl,--subsystem,windows -o "$artifact" \
  -ld3d11 -ldxgi -ld2d1 -ldwrite -lmfplat -lmf -lmfreadwrite -lole32 -luser32 -lkernel32 \
  -lws2_32 -lbcrypt -ladvapi32 -lshell32 -luserenv -lpsapi -lcomdlg32 -lgdi32 -lwinhttp \
  -ldwmapi -luxtheme -lshlwapi -lcrypt32 -loleaut32 -lntdll -lwintrust -lwindowscodecs -limm32 -lcomctl32 \
  -lxaudio2_9 -lapi-ms-win-core-synch-l1-2-0
cp "$root/testdata/sync.mp4" "$root/NOTICES.md" "$work/"
cp -R "$root/notices" "$work/"
sha256sum "$work/$artifact"
