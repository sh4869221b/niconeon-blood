# BloodCue Local をビルドする

Windows x64 用の開発版です。Linux x86-64 から Blood 0.0.23 と Zig 0.14.1 でクロスビルドします。Docker や Go は不要です。必要なツールと照合値は [対応する Core のビルドガイド](https://github.com/sh4869221b/bloodcue-core/blob/d247fe69a5b8acda67758f35feed79e39eceaeb5/docs/BUILD.md) にあります。

~~~bash
set -euo pipefail
git clone --recurse-submodules https://github.com/sh4869221b/bloodcue-local.git
cd bloodcue-local
git rev-parse HEAD
git ls-tree HEAD bloodcue-core
python3 bloodcue-core/tools/pin.py
export RUNNER_TEMP="$(mktemp -d)"
export GITHUB_ENV="$RUNNER_TEMP/tool-paths"
bloodcue-core/tools/ci-toolchain.sh
while IFS= read -r entry; do export "$entry"; done < "$GITHUB_ENV"
bloodcue-core/tools/ci-player.sh
(cd dist && sha256sum --check SHA256SUMS.txt)
sha256sum dist/BloodCueLocalProbe.exe
~~~

`dist/BloodCue-Local-win-x64.zip` が通常の入口を持つ未署名の開発版です。`dist/BloodCueLocalProbe.exe` は検査専用です。既存クローンでサブモジュールがない場合は `git submodule update --init` を実行します。Core の固定コミットは `d247fe69a5b8acda67758f35feed79e39eceaeb5` です。`--remote` を使うと別のコミットになり、照合が失敗する場合があります。

## Windows 検査

同じコミットと Core を取得した専用の Windows x64 検証用ディレクトリに Linux で作った `dist` を移します。PowerShell 7 の `$zipHash` と `$probeHash` には Linux で確認した SHA-256 を小文字で渡します。

~~~powershell
$ErrorActionPreference = 'Stop'
./bloodcue-core/tests/windows-smoke.ps1 -Sha256 $zipHash
./bloodcue-core/tests/family-probe.ps1 -Product Local -Sha256 $probeHash
./tests/native-probe.ps1 -Sha256 $probeHash -ZipSha256 $zipHash -SaveFrames
~~~

Local のファイル操作はテストが生成した一時ディレクトリ内の使い捨てファイルだけで検査します。実アカウントを使う必要はありません。音声出力のある実機では 2 行目のプローブに `-RequireVoice` を指定できます。

Windows の目視確認には [確認票](https://github.com/sh4869221b/bloodcue-core/blob/d247fe69a5b8acda67758f35feed79e39eceaeb5/docs/NUCBOX.md) を使います。既存タグへの差し替え、GitHub Release や Scoop の更新は CI の処理に含めていません。
