> Niconeon Blood v0.1.1 の履歴資料です。BloodCue の手順はリポジトリ直下の README を参照してください。

# ビルドと検証

対象は Windows x64 です。開発ホストは Linux x86-64 です。Docker は使いません。正規の入手先から次の版を取得します。

| 開発用ツール | 入手先・固定方法 |
| --- | --- |
| Blood 0.0.23 | [Linux x86-64 配布物](https://github.com/anomalyco/blood/releases/tag/v0.0.23) のアーカイブを SHA-256 で照合 |
| Zig 0.14.1 | [ziglang.org](https://ziglang.org/download/) の Linux x86-64 版を SHA-256 で照合 |
| pkg/regex | [Blood と同じタグの pkg/regex](https://github.com/anomalyco/blood/tree/f3fc22cb0beab5bef698feaf274a7d472deb61af/pkg/regex)。`source/package.lock` にコミットとハッシュを固定 |
| 検査用 | Bash、Git、GNU コマンド、Python 3、Node.js 22 以降、PowerShell 7.2 以降。録音済み WAV の比較のみ NumPy が必要 |

[Blood での設計判断と全ファイルの確認表](BLOOD.md) に、入力検査、所有権、サービスの境界、公式版の参照箇所をまとめました。

`source/package.blood` の `toolchain` と `source/package.lock` の `pkg/regex` は同じ Blood リリースに固定しています。`build.sh` は指定されたコンパイラの版を照合します。CI は [公式の SHA-256 一覧](https://github.com/anomalyco/blood/releases/download/v0.0.23/SHA256SUMS.txt) に基づく固定値でアーカイブを検査し、同梱する Blood のライセンスと第三者表記も配布物と照合します。

アプリ本体は Blood です。Windows API と COM は `source/win.blood`、`source/package.blood` を介して呼び出します。WebView2 上のページ内処理の出典は [NOTICES.md](../NOTICES.md) にあります。Zig は LLVM IR のコンパイル、Windows リソースの作成、同梱の Windows 向けインポートライブラリを使うリンク工程に使います。独自の C・C++・Go ヘルパー、pkg/ui、外部の再生プロセスは使いません。

`tools/win-resources.sh` は同じ版の Zig の `rc` で、元の 7 サイズのアプリアイコン、アプリの版番号、コミット、[アプリケーション マニフェスト](https://learn.microsoft.com/en-us/windows/win32/sbscs/application-manifests)をコンパイルします。DPI 変更時は [LoadImageW](https://learn.microsoft.com/en-us/windows/win32/api/winuser/nf-winuser-loadimagew) と [WM_SETICON](https://learn.microsoft.com/en-us/windows/win32/winmsg/wm-seticon) を使い、ウィンドウごとに大小を更新します。OS が長いパスを許可している場合の宣言も含みます。外部コーデックやシェルを含む全経路での長いパスの扱いは未確認です。

## Linux で同じコミットから作る

このリポジトリのクリーンなチェックアウトで実行します。公式ツールを既に持っている場合は `BLOOD` と `ZIG` にそれぞれ実行ファイルの絶対パスを設定し、最初のブロックを省略します。ダウンロードやコミットハッシュの照合ができない場合は中断します。

```bash
export RUNNER_TEMP="$(mktemp -d)"
export GITHUB_ENV="$RUNNER_TEMP/tool-paths"
tools/ci-toolchain.sh
while IFS= read -r entry; do export "$entry"; done < "$GITHUB_ENV"
```

```bash
set -euo pipefail
git rev-parse HEAD
git diff --exit-code HEAD
python3 tools/package.py --check-docs
node --test tests/official-page.test.mjs
./build.sh
python3 tools/package.py rebuild-*/BloodNiconeon.exe
./build.sh --probe
cp rebuild-*/NiconeonProbe.exe dist/
sha256sum dist/NiconeonProbe.exe
(cd dist && sha256sum -c SHA256SUMS.txt)
```

ビルドごとに `rebuild-XXXXXX` が作られます。以前の成果物が残っている場合は `*` の代わりに今回出力されたディレクトリを指定します。`./build.sh` はソースを作業ディレクトリにコピーし、`blood pkg fetch`、`blood check`、`blood lint`、VM 全件、7 系統のプロパティテストを各 32 シード、リリース用 IR の生成、x64 向けリンクを順に実行します。x64 は rc2 と同じ Haswell 向け命令を使用します。リンクを行わず型検査と VM テストを実行する手順は次のとおりです。

```bash
(
  set -eu
  cd source
  "$BLOOD" pkg fetch
  "$BLOOD" check
  "$BLOOD" lint
  "$BLOOD" test --engine vm
  "$BLOOD" test --engine vm --seeds 32
)
```

`--seeds 32` はシードを受け取るテストだけが対象です。通常テストを含む直前のコマンドも実行します。ホストを使う `GuestApi` の模擬応答は `--probe` でビルドして Windows 上で確認します。

`dist/Niconeon-Blood-win-x64.zip` には PE32+ GUI の x64 実行ファイル、合成の同期デモ、測定スクリプト、文書、出典と照合用ファイルを収録します。`tools/package.py` は対象を明示して列挙し、実行ファイルのアーキテクチャ・必要な DLL 名・埋め込まれた Git SHA と同期デモのハッシュを検査します。ZIP 内 `COMMIT.txt` の値と `git rev-parse HEAD` を比較してください。ハッシュの一致は署名の代わりにはなりません。

### Blood 0.0.22 から開発環境を更新するとき

[0.0.23 の変更点](https://github.com/anomalyco/blood/releases/download/v0.0.23/UPGRADE.md) に従い、初回はネットワークに接続して上記の `pkg fetch` を実行します。`build.sh` でも実行されます。依存の更新時に `blood pkg update regex` で生成したロックを使うので、通常のビルドでは更新コマンドは不要です。

旧 `.blood/` の内容は移さず、[新しいキャッシュ](https://github.com/anomalyco/blood/blob/f3fc22cb0beab5bef698feaf274a7d472deb61af/docs/compiler-workflow.md#the-cache) を使います。Linux の既定は `$XDG_CACHE_HOME/blood`（未指定なら `~/.cache/blood`）です。検査結果などは `v1/ws/<key>/f36/`、依存は `v1/pkgs/` に置かれます。ビルドディレクトリを削除しても外部のストアは残ります。必要に応じてチェックアウト外の絶対パスを `BLOOD_CACHE_DIR` に設定してください。`tools/ci-toolchain.sh` はジョブ専用の一時領域を指定し、本体と検査用ビルドで共有します。プレイヤーの設定やコメント保存先には影響しません。

## Windows で展開と操作を検査する

Windows 側にも同じコミットをチェックアウトします。Linux で作成した ZIP と **検査専用** の `NiconeonProbe.exe` を `dist` に置き、Linux 側で控えたそれぞれの SHA-256 を使用します。

```powershell
$zipSha = 'ZIP の64桁のSHA-256'
$probeSha = '検査専用EXEの64桁のSHA-256'
./tests/windows-smoke.ps1 -Sha256 $zipSha
./tests/native-probe.ps1 -Sha256 $probeSha -ZipSha256 $zipSha
```

- `windows-smoke.ps1` は ZIP を検証して展開し、製品のエントリーポイントを毎回新しいプロファイルで起動します。日本語パス・BOM 付き同名コメント・破損ファイル・音声付き・同期デモ・`Measure.ps1` を通します。
- `native-probe.ps1` はテスト用のエントリーポイントに切り替えた別ビルドを実行します。本体と同じウィンドウ、描画、メッセージ処理を使います。`WM_DROPFILES`、キー、クリック、ダブルクリック、最小化、全画面、履歴、ファイルの保護を確認します。ZIP 内の本体も別プロセスとして起動し、保存状態を再検証します。
- `tests/native/removal_probe.blood` と `tests/native/folder_removal_probe.blood` は試験用の新規ディレクトリに限定して実際のごみ箱操作を試します。固定 NTFS と利用可能なごみ箱が必要です。素材は新たに作る短いテキストと同梱の無音映像のコピーです。フォルダーを含む右クリック操作と、ファイルに限った Delete・Shift+Delete を別に確認します。システムのごみ箱は空にしません。
- `tests/native/open_probe.blood` はデコード済みの古い候補を一時的に保留し、最新のドロップが再生を始めてから古い候補を返します。表示が戻らないことを確かめます。シーク拒否時の映像と音声キューの維持も別の試験で確認します。
- `tests/native/frame_probe.blood` はプレーヤーを 5 秒で一時停止し、Direct2D の `EndDraw` 後、画面への転送前に試験用の D3D11 テクスチャへ読み戻します。ダークの 100% とライトの 150% を同じクライアント領域で描きます。弾幕を隠した差分、密度 16 区間のうち 4 秒台・5 秒台だけの差分、背景色を検査します。倍率は描画時の値で、Windows 自体の DPI 設定は変えません。
- SDR 映像の [YUV 行列](https://learn.microsoft.com/en-us/windows/win32/medfound/mf-mt-yuv-matrix-attribute) と [信号範囲](https://learn.microsoft.com/en-us/windows/win32/medfound/mf-mt-video-nominal-range-attribute) はデコーダー出力から取得し、不明な項目を元のメディア型で補います。[BT.601 と BT.709](https://learn.microsoft.com/en-us/windows/win32/medfound/recommended-8-bit-yuv-formats-for-video-rendering) の両方で 16～235 と 0～255 を扱います。[Media Foundation の値](https://learn.microsoft.com/en-us/windows/win32/api/mfobjects/ne-mfobjects-mfnominalrange) と [D3D11 の値](https://learn.microsoft.com/en-us/windows/win32/api/d3d11/ne-d3d11-d3d11_video_processor_nominal_range) は順序が異なるため、[ビデオプロセッサーの指定](https://learn.microsoft.com/en-us/windows/win32/api/d3d11/ns-d3d11-d3d11_video_processor_color_space) に変換します。未指定の場合は BT.709、16～235 として扱います。HDR のトーンマッピングや広色域への対応は含みません。
- メディア型の値が欠けている場合、ローカルの MP4・M4V・MOV では最初の動画トラックの [映像サンプル記述](https://developer.apple.com/documentation/quicktime-file-format/video_sample_description) を参照します。[colr](https://developer.apple.com/documentation/quicktime-file-format/color_parameter_atom) を優先し、H.264 では [avcC](https://developer.apple.com/documentation/quicktime-file-format/avc_decoder_configuration_atom) の単一 SPS にある [VUI](https://www.itu.int/rec/T-REC-H.264-202408-I/en) も照合します。読み取りはオープン処理中の同じハンドルで最大 192 回、可変長の設定は 8 KiB までとし、ヘッダーが不明なら補完を行いません。動的な色変更や複数サンプル記述への追従を保証する機能ではありません。
- 有効領域に合わせて表示用テクスチャを確保します。CPU 変換時には長辺 1,920、短辺 1,080、GPU 変換では長辺 4,096、短辺 2,160 まで元の解像度を保ちます。上限を超える場合も縦横比は維持します。試験では縦 1,088 行のうち 1,080 行を使い、1,920 ピクセルの白黒の縞を上端・中央・下端で D3D11 から読み戻します。縦長の別のテクスチャに切り替えた後、元の大きさのデータは受け付けません。
- 480 × 270 の試験映像では下端の余白が緑にならないことも検査します。Media Foundation の [表示範囲の選び方](https://learn.microsoft.com/en-us/windows/win32/medfound/picture-aspect-ratio) に従い、パン・スキャン指定時の範囲、[有効範囲](https://learn.microsoft.com/en-us/windows/win32/medfound/mf-mt-minimum-display-aperture-attribute)、[幾何学的な範囲](https://learn.microsoft.com/en-us/windows/win32/medfound/mf-mt-geometric-aperture-attribute) を確認します。未指定時には元の寸法と 16 画素境界への丸めも照合します。出力時には[画素の縦横比](https://learn.microsoft.com/en-us/windows/win32/medfound/mf-mt-pixel-aspect-ratio-attribute)を反映します。
- `native-probe.ps1` の任意引数 `-SaveFrames` で静止画を `dist/frames` に保存できます。CI は合成素材の 2 ファイルだけを `windows-frames-…` として 3 日間保持します。デスクトップ、認証ウィンドウ、個人のプロファイルは収録しません。配布版にはこの読み戻し経路を含めません。
- Windows の [IFileDialog](https://learn.microsoft.com/en-us/windows/win32/api/shobjidl_core/nn-shobjidl_core-ifiledialog) を専用の STA スレッドで開きます。動画・コメント・フォルダーで同時に 2 つ開かないこと、選択中の再生と一時停止、キャンセル後の復帰、表示中にアプリを終了できることを自動で検査します。
- 音声デバイスの有無にかかわらず、`tests/native/sync_probe.blood` で同梱の同期映像を 1 回デコードします。等速・0.5・0.75・1.15・1.25・1.75・2 倍で本体と同じ WSOLA を通し、各 16 個の同期音を検査します。20 ms の自己相関で得た周波数と既知の同期音との差は ±3% 以内、最初と最後の時間差は指定速度の理論値の ±1% 以内、各音の開始のずれは 100 ms 以内を要求します。出力前の検査なのでスピーカーや実時間での再生の成否は別途確認します。
- 音声出力が利用できれば、同梱の同期映像をミュートして XAudio2 の速度切り替えを検査します。古い音声キューを維持しながら新しいキューが作れない状況を模擬し、元の再生が続くことを確認します。出力が使えないホストではこの部分は警告付きでスキップし、設定画面の変更拒否を別途検査します。環境変数 `NICONEON_REQUIRE_VOICE=1` の指定時は利用不可でも失敗とします。
- 移動前に [ごみ箱の利用可否](https://learn.microsoft.com/en-us/windows/win32/api/shellapi/nf-shellapi-shqueryrecyclebinw)を照会し、移動は [ITransferSource::RecycleItem](https://learn.microsoft.com/en-us/windows/win32/api/shobjidl_core/nf-shobjidl_core-itransfersource-recycleitem) だけを使います。Windows の CI は成功経路と、合成素材を保持して失敗させるケースの両方を検査します。ごみ箱が使えない Wine では元の項目が残ることを検査します。
- 過去コメントは、実際の通信やブラウザーを使わず、検査用の架空の応答をページごとの受け取り口に渡します。検査用の時計で1 分未満の要求を拒否することを確認し、中止、複数ページの保存、次回の読み戻し、取得制限を検査します。
- WebView2 は登録されたランタイムがある場合に `about:blank` で環境・イベント・配色・サイトデータ消去を検査します。公式サイト以外でログイン確認・取得・応答読み出しを拒否すること、架空の日本語と絵文字の応答が WebView2 から Blood まで正しく渡ることも確認します。続いて、専用の空フォルダーに置いた静的ページをテスト版専用のローカル仮想ホストで開きます。5 回の別プロセスで架空の値を保存し、再起動後の保持、別プロファイルでの分離、設定画面でのログアウト確定に続く即時終了、次回起動後の値の消去を確認します。[WebView2 が使用する保存先](https://learn.microsoft.com/en-us/microsoft-edge/webview2/reference/win32/icorewebview2environment7)を環境作成後に照合し、プロファイルが専用フォルダーの下にあることも確認します。Cookie の読み出しや認証情報の受け渡しはありません。公式ページの応答は別途 Node で模擬します。

## GitHub Actions からのリリース

[ワークフロー](https://github.com/sh4869221b/niconeon-blood/blob/main/.github/workflows/windows.yml) は PR の head、main、バージョンタグで同じコミットを Linux でビルドし、Windows で ZIP を展開して検証します。ビルドと検証の権限は読み取り専用です。中間のテスト用アーカイブは 1 日間保持します。

1. `source/version.blood` の `PROJECT_VERSION` を `X.Y.Z` にし、`docs/releases/vX.Y.Z.md` に配布要件・変更点・未確認事項を書きます。PR をレビューし、マージ後に main の `build` と `native` が成功した SHA を控えます。
2. 検証した SHA から作る**軽量タグの push が公開操作**です。以下の変数には対象のタグと実際の 40 桁の SHA を指定します。既存タグは移動しません。

```bash
set -euo pipefail
: "${tag:?vX.Y.Z}" "${sha:?verified main commit}"
git fetch origin main --tags
test "$(git rev-parse origin/main)" = "$sha"
test "v$(git show "$sha:source/version.blood" | sed -n 's/^priv const PROJECT_VERSION:str="\([^"]*\)"$/\1/p')" = "$tag"
git tag "$tag" "$sha"
git push origin "refs/tags/$tag"
```

3. タグでもビルドと Windows 試験を実行します。公開ジョブだけが書き込み権限を持ちます。新規タグ、版番号、main、ZIP 内のコミット、ZIP の SHA-256 を照合し、Windows が検証した `Niconeon-Blood-win-x64.zip` と外部の `SHA256SUMS.txt` を GitHub Releases に掲載します。検査用 EXE、コンパイラー、SDK、WebView2 ランタイム、ARM64 バイナリは配布しません。
4. 公開ページからこの 2 ファイルを新しいディレクトリに取得して `sha256sum -c SHA256SUMS.txt` を実行します。同じ SHA から再ビルドした ZIP と比較し、展開した `COMMIT.txt` と各ファイルのハッシュも照合します。ZIP 内の `SHA256SUMS.txt` は展開後のファイルを検証する別の一覧です。

## 公開コメントを 1 回だけ試す場合

CI はオフラインのままです。端末から公開コメントへの通信を希望する場合だけ、Windows で検査専用の EXE を以下のように起動できます。Go 版の `live_test.go` と同じ公開テスト ID を使用します。動画や音声の取得、ログイン、本文の出力、コメントの保存はありません。専用フォルダーには一時プロファイルの検査用データが残ります。

```powershell
$trial = Join-Path $env:LOCALAPPDATA ('NiconeonProbe-' + [guid]::NewGuid().ToString('N'))
$oldCheck = $env:NICONEON_CHECK_PUBLIC
try {
    $env:NICONEON_CHECK_PUBLIC = '1'
    & .\dist\NiconeonProbe.exe --profile-dir "$trial" | Out-Host
    if ($LASTEXITCODE -ne 0) { throw "公開コメントを確認できませんでした" }
} finally {
    $env:NICONEON_CHECK_PUBLIC = $oldCheck
}
```

## 音声と同期

実際に出力できる端末で [NUCBOX の手順](NUCBOX.md) を使います。実時間検査には 30 fps で音声と映像の長さが揃った、利用可能な素材を使用します。ログは 1 動画ずつ分けます。

```bash
python3 tests/check_trace.py --end normal.log fast.log
python3 tests/check_trace.py --switch keys.log
python3 tests/measure_pitch.py normal.wav fast.wav --speed 2
```

`--end` は終端、`--switch` は速度切り替えを要求します。音声再生フレーム数とメディア時刻、切り替え時のキュー、音切れ、弾幕の基準時刻と描画の間隔を比較します。30 fps の回帰用素材では全描画の映像の遅れと tick 時点の映像差に 250 ms の上限を置いて、大きなずれを失敗扱いにします。合格しても滑らかさと聴感は実機で確認します。`measure_pitch.py` は同じ話し声の繰り返しを出力端で録音した 48 kHz、モノラル、16 bit PCM WAV 専用です。発声区間の基本周波数の中央値、スペクトルピーク、繰り返し周期を比較します。許容差は順に 3%、5%、指定倍率の 3% で、自己相関 0.5 超も要求します。同期デモの短い音はこの解析に使えません。録音や非同梱の素材はコミットしません。

### 弾幕の負荷試験

新しい試験用フォルダーに視聴が許可された 30 fps の同期素材のコピーを用意します。オフラインの試験プロファイルで、手元の動画だけを使います。次のコマンドが生成するのは架空のコメントです。同名の JSON があれば書き込みを中止します。

```bash
python3 tests/density_fixture.py long long.comments.json
python3 tests/density_fixture.py max max.comments.json
python3 tests/density_fixture.py dense dense.comments.json
```

- `long.mp4` は 125 秒程度を想定し、100 ms 間隔で 1,250 件を表示します。
- `max.mp4` は 20 ms 間隔、全 15,000 件です。18 秒程度の素材でも一覧と密度の読み込み上限を検査できます。
- `dense.mp4` は 18 秒程度を想定し、6 ms 間隔で 2,700 件を集中させます。画面に収まらない条件で、音声と映像が次第に離れないかを確認します。

各素材で `Measure.ps1` に `-Speed 2 -CommentFPS 60 -Seconds 70`（18 秒の動画は `-Seconds 14`）を指定し、ログを `check_trace.py --end` に渡します。倍率と音声の枯渇だけでなく、表示間隔の分布と最終フレームも比較します。

`-AvoidOverlap` を追加すると、画面上で衝突するコメントを省く条件でも比較できます。出力の末尾に `-readable` が付きます。`cues` は NG などを反映した総数、`visible` は表示数、`overlaps_skipped` は現在の弾幕のうち重なり軽減で省いた数です。実際に省いた弾幕もコメント一覧と密度には含めます。

## ARM64 の確認範囲

`./build.sh --check-arm64` は ARM64 の IR、リンク、PE ヘッダーまでを確認します。Direct2D の点と WebView2 の矩形の引き渡しを分けています。[Microsoft の ARM64 ABI](https://learn.microsoft.com/en-us/cpp/build/arm64-windows-abi-conventions?view=msvc-170) と [x64 の呼び出し規約](https://learn.microsoft.com/en-us/cpp/build/x64-calling-convention?view=msvc-170) を参照してください。Windows on ARM の実機で COM、音声、GPU、WebView2 を試すまでは配布対象外です。

## 音声デバイス直前の切り分け

配布版と別の `NiconeonProbe.exe` にだけ、手元の話し声の試験ファイルを 1 回デコードし、本体の `next_take` と `render_pcm` を通して PCM を比較するモードがあります。入力は使用許可のあるローカルの `front-left.mp4` に限ります。48 kHz・2 チャンネル・16 bit で取得できる 10～24 秒の素材を用意してください。音程解析には本稿の繰り返し発声の条件も必要です。マイクや端末出力を録音する機能はありません。

```powershell
$probe = Join-Path $env:TEMP ('NiconeonProbe-' + [guid]::NewGuid().ToString('N'))
$oldSpeech = $env:NICONEON_CHECK_SPEECH
$env:NICONEON_CHECK_SPEECH = '1'
try {
    & .\dist\NiconeonProbe.exe --profile-dir "$probe" .\front-left.mp4 | Out-Host
    if ($LASTEXITCODE -ne 0) { throw 'Speech fixture failed' }
} finally {
    $env:NICONEON_CHECK_SPEECH = $oldSpeech
}
Get-ChildItem -LiteralPath "$probe\NiconeonBlood" -Filter 'speech-*.wav'
```

新規フォルダーに出力される `speech-100.wav` を基準として、`speech-50.wav` から `speech-200.wav` を `tests/measure_pitch.py` で比較します。素材と生成された WAV はリポジトリに含めません。実出力を検査する場合は別途ループバックの結果を使用します。
