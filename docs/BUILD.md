# BloodCue Local をビルドする

Windows x64 が対象です。Linux x86-64 から Blood 0.0.23 と Zig 0.14.1 でクロスビルドします。Docker や Go は不要です。必要なツールと照合値は [対応する Core のビルドガイド](https://github.com/sh4869221b/bloodcue-core/blob/344cef58bac0c82dd4eaae15f57783f8858b3c2d/docs/BUILD.md) にあります。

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

`dist/BloodCue-Local-win-x64.zip` が通常の入口を持つ未署名の配布用ファイルです。`dist/BloodCueLocalProbe.exe` は検査専用です。既存クローンでサブモジュールがない場合は `git submodule update --init` を実行します。Core の固定コミットは `344cef58bac0c82dd4eaae15f57783f8858b3c2d` です。`--remote` を使うと別のコミットになり、照合が失敗する場合があります。

## Windows 検査

同じコミットと Core を取得した専用の Windows x64 検証用ディレクトリに Linux で作った `dist` を移します。PowerShell 7 の `$zipHash` と `$probeHash` には Linux で確認した SHA-256 を小文字で渡します。

~~~powershell
$ErrorActionPreference = 'Stop'
./bloodcue-core/tests/windows-smoke.ps1 -Sha256 $zipHash
./bloodcue-core/tests/family-probe.ps1 -Product Local -Sha256 $probeHash
./tests/native-probe.ps1 -Sha256 $probeHash -ZipSha256 $zipHash -SaveFrames
~~~

Local のファイル操作はテストが生成した一時ディレクトリ内の使い捨てファイルだけで検査します。実アカウントを使う必要はありません。音声出力のある実機では 2 行目のプローブに `-RequireVoice` を指定できます。

Windows の目視確認には [確認票](https://github.com/sh4869221b/bloodcue-core/blob/344cef58bac0c82dd4eaae15f57783f8858b3c2d/docs/NUCBOX.md) を使います。main の Windows ジョブは通常版の検査成功後に `local-windows-<commit>` を 1 日間保存します。公開するときは対象の main と Core の CI 成功、レビュー、バージョンと既存タグを確認します。検査済みの ZIP と SHA256SUMS.txt のみを取り出し、アプリと Core のコミットおよび SHA-256 を再確認します。main と同一のコミットに新しいタグ `v0.2.0` を作成し、[リリースノート](releases/v0.2.0.md) とこの 2 ファイルを GitHub Release に使います。公開時に再ビルドしません。Scoop は公開後に別途更新します。
