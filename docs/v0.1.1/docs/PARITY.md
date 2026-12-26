> Niconeon Blood v0.1.1 の履歴資料です。BloodCue の手順はリポジトリ直下の README を参照してください。

# 機能と検証の対応表

[操作説明](../README.md) ・ [Blood の設計と全ソース](BLOOD.md) ・ [UI 設計と画面](UI.md) ・ [検証記録](VERIFICATION.md) ・ [NUCBOX 実機確認票](NUCBOX.md)

## 比較した版

| 参照 | 調査範囲 |
| --- | --- |
| [Niconeon v0.1.25 の main](https://github.com/sh4869221b/niconeon/tree/9b3723deb8d24b27a42277713578a2205491f18f) | README、実装、Go の Test 関数 281 件、設定、go.mod / go.sum、Windows 用のワークフローと梱包、[Issue 67 件](ISSUES.md) |
| [niconico-mygo-shared v0.3.4 の main](https://github.com/sh4869221b/niconico-mygo-shared/tree/f65ac295d2f79bfcbcd0cda8c0ffdfa9a0cb33a5) | README、bounded / comment / commenttext / danmaku / density / playback / thumbnail、MyGo の Windows 実装・UI 設定、Go の Test 関数 166 件、更新・検証設定、[Issue 19 件](ISSUES.md) |
| BloodNiconeon rc2 | Blood 0.0.22 の起点をコミット `42f3bda` に保存。音声処理・時刻と元のテストを継承。元 ZIP の識別は [出典](../NOTICES.md) を参照 |

参照版のテストは動作の読み取りに使用しました。以下の結果は Blood 版に対するものです。`VM` は計算・状態・変換のテスト、`Windows` は CI の x64 版実行、`Wine` は Linux 上での x64 実行、`模擬` は合成入力による検査です。各行の右端には未確認部分も記載しています。NUCBOX で確認した範囲は [版ごとの検証記録](VERIFICATION.md) にまとめています。新しいビルドでの再確認には [確認票](NUCBOX.md) を使います。

## 視聴と操作

Blood 列には `source/` 内のファイル名を拡張子なしで記載しています。検証の入口は [ビルド手順](BUILD.md) にあります。

| 操作・参照元 | Blood の対応 | 検証・残る確認 |
| --- | --- | --- |
| 引数、Ctrl+O、単独ドロップ、空状態。`input.go`、`app_player_window.go` | `launch`、`ui`、`events`、`storage`、`picker`。Unicode のパス、ファイル選択、ドロップ、起動時の明示指定を優先 | Windows と Wine で引数・HDROP、3 種の選択画面を開いたままの再生・取消・終了。Wine で Ctrl+O にパスを入力して別の動画に切り替え。Windows の IME は実機待ち |
| 高速切替、失敗した候補の破棄。`switch*_windows_test.go` | `switch`、`worker`、`session`。準備中は元の再生を保持し、選択世代と初画面を検査。中止した 1 件の完了前でも次の 1 件を開始。待機・変換の再試行を合わせて 30 秒を限度に受付。Esc で中止 | Windows と Wine で連続・複数・破損・成功と失敗の交互指定。ドライバー固有のタイムアウトは実機待ち |
| 映像と音声。`playback.go`、共有 playback | `media`、`aperture`、`graphics`、`color`、`mp4_color`、`avc_color`、`fallback`、`audio`、`stretch`。MF SourceReader、D3D11、CPU 変換、有効範囲と画素比、SDR の BT.601 / BT.709 と範囲、XAudio2、Blood の WSOLA | VM、Windows の 28 色と音声出力前の同期音 112 回、Wine の 28 色と音声出力。NUCBOX では前の候補で GPU と音声キューを確認。今回の版の実出力・聴感は実機待ち |
| 先頭、±5 秒、再生・一時停止、シーク、終了、再再生、ミュート、音量。`app_player_icons.go` | `controls`、`icons`、`pointer`、`commands`、`transport`。通常画面と全画面で同じ配置。シークのプレビューと確定を分離 | VM、Windows、Wine。先頭・戻る・進む・再生終了・途中変更・終端を検査 |
| 速度変更と再開。`app_rates.go`、`rates.go`、`playback_clock_test.go` | `rates`、`clock`、`options`。0.50～2.00 倍を 0.01 単位で登録。切り替え時に速度を維持。前回位置からの再開は任意 | VM、Windows の設定・プロセス再起動、Wine の速度と音程・シーク。各素材での遅延は実機待ち |
| 自動開閉、全画面、日付。`app_playback_lifecycle.go`、`app_playback_visibility.go`、`app_clock.go` | `session`、`player_view`、`commands`、`controls`。手動と自動の全画面を区別。一時停止では維持し、再生終了と自然終了、終端への移動を区別 | Windows と Wine。パネルとフォーカス復帰、自動の再突入防止、日付更新 |
| キーと右クリック。`app_menu.go`、`app_shortcut_window.go` | `menus`、`events`、`keyboard`、`dialog_events`、`navigation`、`info`。入力欄・一覧・音量・シーク・映像の対象を分け、F1 で一覧。Ctrl+Space の選択切替、メニューを開いたまま別窓へ移ったときの解除と復帰 | VM、Windows、Wine。日本語 IME の確定キーと実キーボードは実機待ち |

## 一覧・ファイル保護

| 操作・参照元 | Blood の対応 | 検証・残る確認 |
| --- | --- | --- |
| フォルダー、親子移動、更新、選択、並べ替え。`folder*.go`、`app_file_panel.go` | `catalog`、`directory`、`library`、`library_view`。ワーカーによる読み込みと整列、名前検索と動画のみの絞り込み、単独・範囲・追加選択、未選択フォルダーの矢印、名前・日時・サイズと詳細ヒント、開閉と可変幅 | VM、Windows と Wine で検索、絞り込みと選択の復元、ドラッグ、ダブルクリック、狭幅を検査。Wine で 5 万件の実ファイルと仮想表示を検査。転送データ 64 MiB、100 万項目の上限あり |
| 選択・先頭行・列の復元。`app_panel_state.go`、`panel_store_windows.go` | `settings`、`storage`、`library`。単独選択と先頭行の名前・識別情報、ソート、比率と表示設定を保存 | Windows で独立プロセスから復元。VM と Wine で差し替えと再読み込みを検査 |
| 5 列と中央省略。`panel_columns.go`、`panel_display.go` | `catalog`、`paint`。先頭 3 区切りと最後の区切りを使い、タイトル内の全角縦線を保持。7 種の区切り、全角空白、末尾の話数を考慮。名前は変更しない | VM と Wine の実画面。全列非表示や形式不一致は元の名前で表示 |
| 画像サイズ、拡大。`thumbnail.go`、共有 thumbnail | `image_queue`、`thumbnail`、`library_view`。表示範囲の画像を取得、保存、WIC でデコード。行・文字も 3 段階。非表示やオフラインでは新規取得を抑制 | VM と Windows で合成画像、Wine で拡大と列操作。Wine の展開版で公開 JPEG 取得・保存を確認 |
| [#42](https://github.com/sh4869221b/niconeon/issues/42) 右クリックでごみ箱へ。`app_recycle.go`、`recycle*_windows.go` | `menus`、`removals`、`recycle_guard`、`recycle_release`、`file_actions`。ファイル、フォルダー、混在選択。行の対象と数、確認、祖先とツリーの検査、対象動画の停止と解放確認、取消、項目別の結果、残った選択と近い行への復帰。完全削除への切替なし | VM と [Windows CI](https://github.com/sh4869221b/niconeon-blood/actions/runs/51732468884) の `folder_removal_probe` でフォルダー単独・複数、混在時の一部成功、再生中の親、同名の別物、使用中、隠しジャンクションを検査。固定 NTFS とごみ箱が必要 |
| [#91](https://github.com/sh4869221b/niconeon/issues/91) Delete と Shift+Delete。`app_file_delete_test.go` | `events`、`removals`、`file_actions`。**ファイルのみ**。別々の確認と既定のキャンセル。永久削除は照合した同一ファイルのハンドルに限定 | Windows で専用の NTFS ファイル、Wine でごみ箱が使えない場合の保持。両キーがフォルダーと混在選択を拒否することを検査 |

## コメント・過去分・弾幕

| 操作・参照元 | Blood の対応 | 検証・残る確認 |
| --- | --- | --- |
| 同名・手動の yt-dlp JSON。`app_local_comments.go`、`local_comments*.go`、共有 bounded | `decode`、`style`、`jobs`、`comment_flow`。UTF-8/BOM、配列、ID 矛盾、破損、サイズと件数。自動でのオンライン代替を抑止 | VM と Windows。破損・空・ID・形式・表示状態を検査 |
| 公開取得、キャッシュ、オフライン。`comments.go`、`comment_cache.go`、`app_offline_test.go`、共有 comment | `http`、`comments`、`cache`、`snapshot_writes`、`identity`、`comment_flow`。WinHTTP で応答の対象・範囲を検査。先に有効な保存分を表示し、失敗時も維持 | VM、Windows の合成コメント、キャッシュ破損・古い更新・競合。Wine で公開 API の取得・解析を 1 回確認 |
| 追加・履歴表示・差分更新。`app_comment_history.go`、`comment_history.go` | `cache`、`identity`、`lists`、`comment_flow`。動画・スレッドと投稿の識別情報で重複を防ぎ、成功時に一覧と密度を更新 | VM、Windows の保存・読み戻し・取り消し。模擬応答で ID 入力、履歴追加・再表示・NG 後の密度、表示中の投稿者変更を検査。サービスとの一連の操作は未確認 |
| 公式ログイン、再確認、ログアウト。`past_login*.go`、MyGo の WebView2 | `web_host`、`web_callbacks`、`web_session`、`account`。プレーヤーの動画 ID・状態から設定に移動。公式ページに限定した専用プロファイル。前回の結果と目標に従って再確認。消去未完了時は再開を抑止 | Windows で初期化・配色、ローカルページによる別プロセス間の保持・分離、設定からのログアウト確定直後の終了と消去を検査。実アカウントの認証・再起動後の再確認・ログアウトは未確認 |
| 目標件数、取得停止と再開制限。`past_comments.go`、`past_page.js`、`past_pages_test.go` | `official_page`、`web_script`、`past_history`、`past_flow`。目標 0～1,200。1 分以上、最大 3 ページ、各 500 件まで。拒否・集中・重複・不正な範囲・取消で停止 | Node と VM の模擬応答、Windows の保存検査。ページごとの要求と応答の一致、未保存と保存済みの別表示、中止、模擬の取得制限を検査。本人のアカウントでの取得は未確認 |
| 一覧と NG。`app_comment_window.go`、`poster*.go`、`text_filters.go` | `moderation`、`lists`、`dialog_events`、`pointer`。独立一覧、記録位置へ移動、ドラッグ登録、登録の取消、解除、本文正規表現の編集 | VM と Windows の一覧、NG、式、シーク。`filter_syntax` で [Go の式](https://pkg.go.dev/regexp/syntax) に合わせて `\w`、`\d`、`\s`、単語境界、引用と繰り返し上限を処理。保存時は原文を維持。Blood pkg/regex で未検査の構文と Unicode 版の差までは保証しない |
| 位置・色・サイズ・衝突。`native_danmaku*.go`、共有 commenttext / danmaku | `style`、`placement`、`overlay`、`caption_image`。DirectWrite の実測、上・下固定、移動と追い越し、余白を詰める順、混雑時の重なり量と負荷の制限、映像だけで空きがない分を省く任意設定 | VM と Wine の合成弾幕、Windows の同期デモ。空間が足りない場合は重なりが発生する |
| 表示周期とシーク。`danmaku_clock_test.go`、`danmaku_frames_windows_test.go` | `clock`、`overlay`、`playback`、`player_view`。音声またはメディア時計で位置を決め、画面同期か 30 / 60 / 120 fps の周期で更新。後方移動やフィルター変更で再構築 | VM、Windows、Wine。2 倍速を含めて基準時刻とサンプル間隔を比較。高リフレッシュレートでの滑らかさは実機待ち |
| ヒートマップ。`comment_density.go`、共有 density | `comment_flow`、`controls`、`layout`。記録時刻を幅と動画長から集計。NG 後に再集計し、読み込み中・未取得・0 件・保存履歴を区別 | VM、Windows の同名コメント、Wine で区間表示とクリック。実サービスの差分更新は実機待ち |

## MyGo と運用上の違い

| 項目 | 対応・制約 |
| --- | --- |
| テーマ・拡大表示 | `mygo/internal/windows/system.go` と `mygo/ui/preferences.go` の設定項目を調査。`theme`、`paint`、`ui`、`dialogs`、`web_session` でシステム・ライト・ダーク、選択と非アクティブ、ヒント、スクロールバー、フォーカス、入力、DWM、アクセント色、文字サイズ、コントラスト、動き・透明効果を扱う。[画面](UI.md) は Wine の 96 / 144 DPI と Windows CI の 100% / 150% 描画。Windows 実機での配色変更と DPI 移動は未確認 |
| 読み上げ・操作支援 | 8f4487d の実機確認では Windows UI Automation でウィンドウ名を取得できましたが、独自描画の各操作部を個別に取得できませんでした。画面読み上げなどの支援機能には制約があります。 |
| アプリアイコンと版 | `app_icon.go` の 7 サイズの画像を保持。EXE のアイコン・製品バージョン、各ウィンドウの大小アイコンを検査 |
| 設定・診断とライセンス | `settings*.go`、`profile_windows.go`、`diagnostics.go`、`app_about_window.go` を参照。`storage`、`settings`、`info`、`license_view`。試用先の分離、破損時の保護、診断表示とコピー、ライセンス閲覧。Go 版のプロファイル、NG やログインを自動移行しない |
| 描画に関する既存の実装 | 共有版の先読みや配置再利用を調査。Blood 版では可視範囲のレイアウト保持、固定コメントの先読み、再構築開始点と混雑時の計算を制限。共有版のバックグラウンド区間計算や全ベンチマークの同等性は未検証 |
| 移植先の範囲 | 日時指定・全期間取得・代替ゲスト経路は参照版でも見送り。既存アプリ、Scoop、Renovate、共有リポジトリの設定に変更なし |
| ビルドと配布 | Linux x64 でビルドし、Windows x64 で PR、main、リリースタグの動作を検証。配布は未署名の Windows x64 版と SHA-256。Windows ARM64 は [リンク検査](BUILD.md) までで配布対象外 |
