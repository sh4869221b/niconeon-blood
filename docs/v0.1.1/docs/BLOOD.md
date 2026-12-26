> Niconeon Blood v0.1.1 の履歴資料です。BloodCue の手順はリポジトリ直下の README を参照してください。

# Blood 0.0.23 での設計とソース一覧

[操作ガイド](../README.md) ・ [参照版との機能対応](PARITY.md) ・ [ビルドと検査](BUILD.md) ・ [検証記録](VERIFICATION.md)

基準は [1009d48](https://github.com/sh4869221b/niconeon-blood/tree/1009d48b346d33239bb5b6a6a8d62b95ffc8bb66)。この版で操作できた機能、画面上の配置、保存形式を維持しながら、どの値が有効か、誰が資源を解放するか、どこで外部にアクセスできるかをコードから読み取れるようにした。

## 変更例

| 1009d48 の表現 | 現在の表現 | 判断の理由 |
| --- | --- | --- |
| `rate_percent(text) -> u64`。失敗も数値の 0 | `Option<SpeedPercent>`。`priv type SpeedPercent = u64 where self >= 50 && self <= 200` | 入力と設定から取り込む時に `SpeedPercent.check` で検査する。時計と音声の処理は有効な倍率を受け取る。保存単位は引き続き 1/100 倍 |
| `split_video(name) -> Vec<str>`。空配列と列番号で判定 | `Option<VideoFields>` と `RowTitle.Unread / Plain / Columns` | 未調査の行、原名表示、5 項目が揃った行を区別。表示は `column_text` で行の文字列を借りる。原名とパスには書き込まない |
| `ordered = 99` と `sort_code(key, descending)` | `Option<SortedRows>` と `SortOrder` | 読み込み中に設定が変わっても、実際に整列済みの列・方向・件数と現在の指定を比べられる |
| `paused`、`ended`、時計用の `by_audio` の 3 フラグ | `PlayState` と `ClockSource` | 一時停止と終端を区別。音声の終端から動画が続く場合やシーク後の時計の引き継ぎを表せる |
| `read_sample` が `ptr = 0`、`error`、`end`、`changed` を一括で返す | `priv linear struct Sample` に `Option<SamplePointer>` と `SampleInfo`。失敗は `fails { SampleFailure }` | データのない正常な通知と失敗を分ける。最終サンプルの形式変更は同時に成立するので、独立した情報として残す |
| `stage_session(..., q: OpenPacket, gpu: bool) -> bool` | `move candidate: OpenCandidate`、`method: DecodePath`、`fails { StageFailure }` | 新しいフレームを準備して最新の要求と確認するまで、以前の映像、音声、ファイルを維持。中断では候補だけを破棄 |
| `request_bytes` の引数列と失敗時の `[]` | `HttpSession`、`HttpsRequest`、`fails { HttpFailure }` | 取り消し、期限、WinHTTP の処理段階とエラー番号、HTTP 状態、部分応答、サイズ、長さ不一致、空、UTF-8 不正を分ける。画面の短い案内と診断は別に決める |
| `CommentQuery.op: u64` | `CommentTask.Load(Lookup)` または `.Store`。表示元は別の `CommentSource` | 保存を読み込みとして表示できない。ネット接続の要否を `Lookup` から判断できる |
| ダイアログの種類と `tab: u64` | `DialogSection.Settings(SettingsTab)` と `.Comments(ReadingTab)` など | 同じ番号 1 でも速度編集と NG 解除は別の操作。ウィンドウの種類ごとに有効なタブだけを受け取る |
| `read_bytes(..., private_file: bool) -> ReadResult` | `FileScope` と `fails { ReadFailure }` | 明示したファイルの欠落、権限、上限、途中までの読み出し、危険なパスを区別。壊れた同名コメントや設定を「存在しない」と扱わない |

### 所有権と副作用を確認する箇所

- `playback/media.blood` では `ReadSample` の直後に `errdefer { release(p[0]) }` を置く。成功時は `take_buffer(move sample)` で保留先に移すか、`release_sample(move sample)` で消費する。ネイティブの保留先は引き続き COM 参照を解放する責任がある。
- `playback/switch.blood` では `errdefer { release_session(mut next) }` が候補の後始末を担当する。成功時は `std.mem.swap(mut app.g.surface, mut temporary.surface)`。通常の `defer` は交換後に残った以前の面、または失敗時の仮の面だけを片付ける。共用デバイスは借用のまま。
- `worker.blood` では作成途中の `WorkBlock` を線形型にした。開始後は `Job` を複製せず、退避時に `std.mem.replace` で空のスロットと交換する。終了待ちに失敗しても実行中かもしれないスレッドのメモリーは解放しない。
- `comments/http.blood` の `fetch_guest` は `needs { GuestApi }` だけを要求する。`provide { GuestApi.Windows(session) } { try fetch_guest(id) }` の値は `Result<Batch, GuestFailure>`。検査時は `GuestApi.Fixture` を供給し、公式ページの情報からスレッドを絞る処理と応答の解析を同じ関数で通す。
- `library/thumbnail.blood` の `field_text(xml: str, tag: str) -> Option<view str> from { xml }` は元の XML が生きている間だけ読める。リクエストに持たせる検証済みパスは所有する。`library/catalog.blood` の `trim_field` では `char_indices` と `is_whitespace` で全角空白も扱う。

### 互換性と境界

`settings.json`、`file-panel.json`、NG、キャッシュ、履歴は既存の形式を読む。設定の速度・外観・並び順やコメント位置の数値は保存境界に残した。プロセス内の一時的なワーカー要求には `@derive(std.Json)` の列挙型を使える。ユーザーの JSON に列挙型の表現を移植する必要はない。

入力の扱いを明確にした例として、`1.+1` のように小数部に符号が付く速度は受け付けない。HTTP の長さが未指定なら実測バイト数に上限を設け、明示された長さと本体が違う場合は 0 指定も含めて失敗とする。任意ヘッダーを取得できなかった場合に「なし」と扱うのは `ERROR_WINHTTP_HEADER_NOT_FOUND` だけ。通信に失敗しても既存キャッシュをその応答で置き換えない。

公開コメントと画像は従来どおり WinHTTP、本人が操作する公式ログインと過去分は専用の WebView2。HTTPS の証明書検証、転送先の制限、許可ホスト、取り消し、保存時の照合を維持した。`pkg/ui`、独自の C・C++・Go ヘルパーや独立した再生プロセスは使わない。

## 公式版を調べて決めたこと

参照元は [Blood v0.0.23 のタグ](https://github.com/anomalyco/blood/tree/f3fc22cb0beab5bef698feaf274a7d472deb61af) が指す `f3fc22cb0beab5bef698feaf274a7d472deb61af`。利用可否は配布コンパイラ `blood 0.0.23` の検査、VM、Windows 向けビルドで確かめる。

[0.0.22 からの API 差分](https://github.com/anomalyco/blood/releases/download/v0.0.23/api-diff.txt) では `regex.AhoCorasick` の内部構造が変わった。NG 判定は `regex.Matcher` と `regex.is_match` を使い、内部フィールドには触れない。プレイヤーの記録には変更された `std.log` のトレース ID 型を使っていない。ビルド環境の移行は [ビルド手順](BUILD.md) を参照。

| 公式の根拠 | 本体への適用と見送った案 |
| --- | --- |
| [スタイルとパッケージ構成](https://github.com/anomalyco/blood/blob/f3fc22cb0beab5bef698feaf274a7d472deb61af/docs/guide/style.md#L49-L64) ・ [言語仕様の手引き](https://github.com/anomalyco/blood/blob/f3fc22cb0beab5bef698feaf274a7d472deb61af/docs/guide/language.md) | 1 パッケージに通常のサブディレクトリを設け、全ファイルで `namespace player` を共有。`package.blood` はルートだけに置く。本体の公開関数は `main` と 13 本の `@c_fn`。ビット読み出しの `ColorBits.read`、範囲付きの `MovieScan.find` は同じファイル内の非公開メソッド。別ファイルから必要な操作は、外部公開せずパッケージ内の関数にした |
| [型と所有権](https://github.com/anomalyco/blood/blob/f3fc22cb0beab5bef698feaf274a7d472deb61af/docs/guide/language.md#L15-L23) ・ [エフェクト](https://github.com/anomalyco/blood/blob/f3fc22cb0beab5bef698feaf274a7d472deb61af/docs/guide/effects.md) ・ [公式ゲートウェイ](https://github.com/anomalyco/blood/blob/f3fc22cb0beab5bef698feaf274a7d472deb61af/examples/llm-gateway/src/main.blood#L114-L142) ・ [MemFs の例](https://github.com/anomalyco/blood/blob/f3fc22cb0beab5bef698feaf274a7d472deb61af/skills/blood/examples/memfs.blood) | 取得の手順は `GuestApi`、配線は `provide`、失敗を値で調べる境界は `try` と `Result`。ホストを要求する検査を VM だけで完了できないことを小さな例で確認。フィクスチャは Windows ネイティブ検査で動かし、構文・境界条件は VM でも試す |
| [所有権](https://github.com/anomalyco/blood/blob/f3fc22cb0beab5bef698feaf274a7d472deb61af/docs/guide/ownership.md) ・ [線形型 Spool](https://github.com/anomalyco/blood/blob/f3fc22cb0beab5bef698feaf274a7d472deb61af/apps/bmd/main.blood#L148) ・ [後始末の例](https://github.com/anomalyco/blood/blob/f3fc22cb0beab5bef698feaf274a7d472deb61af/skills/blood/examples/defer.blood) ・ [標準の移動と交換](https://github.com/anomalyco/blood/blob/f3fc22cb0beab5bef698feaf274a7d472deb61af/std/mem.blood) | 取得から引き渡しまでが明確な `Sample`、`OpenCandidate`、`HttpSession`、`WorkBlock` に線形型を使用。待機やキャンセルで何度も借りる `Job`、購読解除用の `Watch`、走査状態の `MovieScan`、画像を持つ `VideoBitmap` は暗黙に複製しない。所有範囲の異なる全ハンドルに同じ自動解放を当てはめると、借用中のデバイスまで解放するおそれがある |
| [FFI](https://github.com/anomalyco/blood/blob/f3fc22cb0beab5bef698feaf274a7d472deb61af/docs/guide/ffi.md) ・ [Ptr と MutPtr](https://github.com/anomalyco/blood/blob/f3fc22cb0beab5bef698feaf274a7d472deb61af/std/ffi/ptr.blood#L55-L66) | `std.ffi.Ptr.read` と `MutPtr.write` は `T: std.Copy` を要求する。スレッド間で共有する固定の `OpenPacket` は `Copy` のまま。所有権を表す `OpenCandidate` は複製させない。WindowProc、COM のスロット、GUID、入力イベント番号は OS が定める ABI に合わせる |
| [標準の用例](https://github.com/anomalyco/blood/blob/f3fc22cb0beab5bef698feaf274a7d472deb61af/skills/blood/examples/idioms.blood) ・ [slice](https://github.com/anomalyco/blood/blob/f3fc22cb0beab5bef698feaf274a7d472deb61af/std/slice.blood) ・ [Option](https://github.com/anomalyco/blood/blob/f3fc22cb0beab5bef698feaf274a7d472deb61af/std/option.blood) ・ [Result](https://github.com/anomalyco/blood/blob/f3fc22cb0beab5bef698feaf274a7d472deb61af/std/result.blood) | 重複の判定は `Set`、選択や探索は `any`、`all`、`find_index`、整列は `rows.sort_by { a, b => compare_entry(a, b, order) }`。単に値がない場合と、理由によって復旧方法が違う場合を区別。画面に出す文言は処理の外側で選ぶ |
| [文字列の空白処理](https://github.com/anomalyco/blood/blob/f3fc22cb0beab5bef698feaf274a7d472deb61af/std/text.blood#L565-L600) ・ [借用した分割結果](https://github.com/anomalyco/blood/blob/f3fc22cb0beab5bef698feaf274a7d472deb61af/std/text/split.blood#L143) ・ [UTF-8 処理](https://github.com/anomalyco/blood/blob/f3fc22cb0beab5bef698feaf274a7d472deb61af/std/text/utf8.blood) | XML の ASCII 空白には `std.text.trim_view`。日本語の列では全角空白も扱うため、同じ関数で一括置換しなかった。グラフェム分割と DirectWrite の実測を残し、結合文字・絵文字と話数を保護 |
| [バイト処理例](https://github.com/anomalyco/blood/blob/f3fc22cb0beab5bef698feaf274a7d472deb61af/skills/blood/examples/bytes.blood) ・ [標準バイト操作](https://github.com/anomalyco/blood/blob/f3fc22cb0beab5bef698feaf274a7d472deb61af/std/bytes.blood#L2283-L2295) | 音声の符号付き 16 / 24 / 32 bit 読み出し、MP4 のビッグエンディアン、画像サイズのリトルエンディアンには標準関数を使用。`store_u16_le` は `mut buf<u8>` を要求し、既存の出力先 `mut [u8]` では型検査を通らない。PCM への書き込みは隣のチャンネルを変更しない実装を維持 |
| [テストの手引き](https://github.com/anomalyco/blood/blob/f3fc22cb0beab5bef698feaf274a7d472deb61af/docs/guide/testing.md) ・ [std.Tape](https://github.com/anomalyco/blood/blob/f3fc22cb0beab5bef698feaf274a7d472deb61af/std/tape.blood) | 例示テストとシード付きテストを併用。`--seeds 32` の単独実行では通常テストが除外されるため、[ビルド手順](BUILD.md) に両方を組み込んだ |

`blood lint` の助言は一律に抑制していない。上記の所有者 4 種の `unmarked_copy`、`OpenPacket` の `large_copy_struct`、既存の音声キューの `eager_front_compact` は残す。今回は音声処理の方式変更や負荷の比較を行わない。`pkg/regex` はコンパイラと同じタグのものを使用し、独自の修正は加えていない。

## 全ファイルの確認表

`1009d48` の `source` にある Blood ファイル 70 本と `tests/native` の 25 本を起点とした。以下は整理後の `source` 82 本、`package.lock` と `tests/native` 26 本。旧ファイルは原則として同じ末尾名をたどれる。`lanes.blood` は `overlay/lanes_tests.blood` に変更した。`main.blood`、`jobs.blood`、`dialogs.blood`、入力処理などから分けた処理と検査も含めている。

### source の直下

| ファイル | 確認・変更した責務 |
| --- | --- |
| `account.blood` | 保存するセッションの希望と今回のログイン確認結果を別の列挙型で扱う。オフライン・削除待ちの再開を抑止 |
| `comments.blood` | 動画 ID の欠落と競合を区別。ゲスト取得先は許可済みの `ThreadHost` に変換 |
| `dialogs.blood` | ウィンドウが現在のセクションを所有。編集中の文字、表示、閉じた後のフォーカスを維持 |
| `launch.blood` | 引数とプロファイルの検証を起動処理から分離。拒否理由は `LaunchFailure` |
| `library.blood` | 名前の解析状態、選択、整列済みの条件を型で表す。再読み込み後は名前とファイル ID を照合 |
| `main.blood` | Win32 の入口とメッセージ処理。部分初期化の失敗では新規設定を書かず、取得済みの資源を解放 |
| `overlay.blood` | 配置待ち、省略、位置確定の 3 状態を区別。描画周期とヒットテストの条件を維持 |
| `package.blood` | エントリー、許可された FFI、`regex` 依存を確認。権限の追加なし |
| `package.lock` | 既存の依存固定を維持 |
| `playback.blood` | 音声の有無、時計、再生状態を分離。既存の診断形式を維持 |
| `settings.blood` | v1 の数値と矛盾した組み合わせを検査。倍率の追加・削除後も保存可能であることを確認 |
| `storage.blood` | 所有するパスと借用した名前を区別。読み出し失敗、作成と置換、条件付き書き込みの後始末を分離 |
| `ui.blood` | ドロップ内容を所有してからハンドルを返す。最小寸法と文字拡大の上限を `WindowLimits` に集約 |
| `version.blood` | 表示用の版番号、アーキテクチャとビルド時の SHA 注入を維持 |
| `win.blood` | `Win`、`Com`、`Callbacks`、ポインター操作の境界。ABI と GUID の表現は維持 |
| `worker.blood` | スレッド用メモリー、終了待ち、結果の受領・破棄を共通化。古い処理と新しい処理を同じ所有者にしない |

### source/account と source/comments

| ファイル | 確認・変更した責務 |
| --- | --- |
| `account/official_page.blood` | WebView2 上のページ内コードと出典を維持。保存された模擬応答を Node.js で検査 |
| `account/web_callbacks.blood` | ネイティブの識別番号を `WebCallback` に変換してから分岐。QueryInterface、参照数とコールバックの引数を維持 |
| `account/web_host.blood` | 許可した公式ホストとランタイムの検証。任意の DLL や URL を設定から受け付けない |
| `account/web_script.blood` | ページ要求と応答の対応を確認し、取得失敗を画面用の理由へ変換 |
| `account/web_session.blood` | 開始目的、準備状態、ページ遷移を区別。イベント購読をトークンと一緒に保持して解除 |
| `comments/cache.blood` | 取得と履歴の領域、版、上限、並びと識別子を確認。履歴の重複検査に `Set` を使用 |
| `comments/comment_flow.blood` | 手動・自動と表示元を区別。無効な同名ファイルのエラーを保持。反映時は行とヒートマップの世代を一致させる |
| `comments/decode.blood` | 読み込み元と行の問題を区別。壊れた JSON と読み飛ばせる不正な行を分け、同名キーも検査 |
| `comments/demo.blood` | 合成 12 件のデモを専用の表示元として識別し、オンライン要求から分離 |
| `comments/filter_syntax.blood` | Go の文字クラスや反復の意味を維持。拒否理由を `FilterIssue` にまとめる |
| `comments/filter_tests.blood` | テスト専用の照合と、ASCII・日本語・エスケープ・反復の実例を分離 |
| `comments/guest_tests.blood` | ゲスト応答の ID、接続先、重複、言語、期限、ヘッダー、長さ、UTF-8 をネット接続なしで検査 |
| `comments/http.blood` | `GuestApi` と WinHTTP の層を分ける。ハンドルは `defer`、中断理由は `HttpFailure` で扱う |
| `comments/identity.blood` | 既存の投稿者識別、プロファイル固有の鍵、履歴の整合性と重複排除を維持。鍵や投稿者の原情報を出力しない |
| `comments/jobs.blood` | 読み込みと保存を区別。ローカルの欠落と読み出し失敗に別の経路を使う |
| `comments/moderation.blood` | 除外理由、NG 投稿者の集合、本文ルールの編集を区別。保存成功後にだけ照合状態を更新 |
| `comments/past_flow.blood` | 待ち時間、取得中、受領済み、保存中を区別。終了した要求の応答を再利用しない |
| `comments/past_history.blood` | 取得単位と処理段階を型で分離。元の履歴、動画 ID、ページ境界、件数制限を検査 |
| `comments/snapshot_writes.blood` | 保存待ちの行と実行中のジョブを所有。完了、取り消し、終了時の回収を確認 |
| `comments/style.blood` | 一覧と弾幕、スクロールと上下固定を区別。色 0 と色指定なしを区別し、既存の優先順を維持 |

### source/dialogs と source/library

| ファイル | 確認・変更した責務 |
| --- | --- |
| `dialogs/dialog_events.blood` | キーとクリックを共通のタブ順に変換。選択中の行から実行可能な操作を決定 |
| `dialogs/info.blood` | 開いた経路、段階、失敗理由と表示用の文を分離。診断のコピー範囲を維持 |
| `dialogs/license_view.blood` | 配布時の通知文と参照先を確認。本文のスクロールとライセンス表示を保持 |
| `dialogs/lists.blood` | コメント行と NG 登録済みの行に異なる操作を割り当てる。選択・再生時刻の同期を維持 |
| `dialogs/navigation.blood` | ウィンドウ要求、アカウント要求、セクションを区別。開き直し時は同じ編集欄の文字を維持 |
| `dialogs/options.blood` | 設定タブごとの入力と既定値を検査。数値の 0 と失敗を区別 |
| `library/catalog.blood` | 先頭 3 区切りと最後の区切りで列を判定。従来の区切り、中央省略、結合文字、列幅を保持 |
| `library/catalog_tests.blood` | 動画名に含む全角縦線、曖昧な ID、話数、絵文字と列復元を検査。生成例を追加 |
| `library/directory.blood` | ワーカーの要求には `SortOrder`。UTF-16 とファイル識別情報を境界で検査し、揃った結果だけを公開 |
| `library/file_actions.blood` | 実行直前に対象を照合。ごみ箱から完全削除への切り替え禁止。完全削除対象はファイルだけ |
| `library/image_queue.blood` | 表示中 ID と処理中の取得を突き合わせ、表示対象が替わったら所有するジョブを回収 |
| `library/picker.blood` | 選択・取消・失敗の結果と、どの動画に対して開いたかを型で区別 |
| `library/recycle_guard.blood` | ローカルの固定ドライブ、ごみ箱、親と配下の安全性を確認。シェルの拒否理由を保持 |
| `library/recycle_release.blood` | 対象は再生中のファイルまたは実際の祖先だけ。照合、解放の依頼・応答、中止を確認 |
| `library/removals.blood` | 右クリックの #42 とキーの #91 で許可する対象を分ける。フォルダーの完全削除を表す操作は定義しない |
| `library/selection_tests.blood` | 隠れた行の除外、選択の移動・復元、削除後の隣接行、遅れて届く一覧、v1 並び順を検査 |
| `library/thumbnail.blood` | XML のフィールドを借用。検証された URL だけを使用。WIC をワーカー内で破棄し、出力寸法と長さを再確認 |

### source/overlay と source/playback

| ファイル | 確認・変更した責務 |
| --- | --- |
| `overlay/caption_image.blood` | 文字の領域、描画面、ページの所有と解放順を確認。DirectWrite の計測と表示位置を維持 |
| `overlay/lanes_tests.blood` | rc2 の参照計算を検査側に保持。元の時刻単位と比較ケースを維持 |
| `overlay/placement.blood` | 配置範囲と被覆の作業領域を区別。シーク時に有効な行を落とさないことを前後の移動で検査 |
| `playback/aperture.blood` | 表示領域と確保した画像の寸法を区別。縦長・余白・非正方画素の判断を保持 |
| `playback/audio.blood` | WAVE のレート・チャンネル・幅・ストライドを検証。速度変更とシークで未再生の音声を扱い分ける |
| `playback/avc_color.blood` | `ColorBits` から範囲内でビットを読む。短い入力や不正な形式を `SpsIssue` で扱う |
| `playback/clock.blood` | `PlayState`、`ClockSource`、`SeekPlan`。終端の要求と最後に読み取れる位置を区別 |
| `playback/color.blood` | 入力の色情報を `SdrConversion` に解決。CPU と D3D が対応する変換を選ぶ |
| `playback/fallback.blood` | NV12 のロックと解除の寿命をそろえる。切り出し、行間隔、変換後の画像を確認 |
| `playback/graphics.blood` | 画像に属する D3D 資源を `VideoSurface` に集約。Direct2D バインドの種類と交換時の解放を明示 |
| `playback/media.blood` | 動画・音声のストリーム、読み込み失敗、所有するサンプルを型で分離。保留か解放を選ぶ |
| `playback/mp4_color.blood` | `MovieScan` がファイル参照と残りの探索範囲を保持。ファイル境界と中断を検査 |
| `playback/rates.blood` | 百分率の範囲を制約。表示文字列との往復と、等速に近い候補が並んだときの選択を検査 |
| `playback/session.blood` | 再開、設定保存、終了時のパネル復帰をメッセージ処理から分離 |
| `playback/stretch.blood` | `PcmBytes` と標準関数によるサンプルの読み出し。純 Blood の WSOLA の接続位置決定とクロスフェードは維持 |
| `playback/stretch_tests.blood` | 元の音程・サンプル検査に加えて、全幅での読み書きと隣接チャンネルを生成例で検査 |
| `playback/switch.blood` | 最新世代、最初のフレーム、音声、退避先を管理。失敗や後着時は以前のセッションを保持 |
| `playback/transport.blood` | 操作を `PlaybackCommand` へ変換。項目 ID、倍率の範囲、シーク、音量を処理する層を分離 |

### source/ui

| ファイル | 確認・変更した責務 |
| --- | --- |
| `ui/commands.blood` | プレーヤー、ファイル、設定への操作を振り分ける。対応する型へ変換してから実行 |
| `ui/controls.blood` | ヘッダー、取得状態、時刻、シーク、音量の配置とヒントを保持。状態は共通のモデルから読む |
| `ui/events.blood` | キー修飾とリピートを入口で読み、IME・編集欄・一覧・プレーヤーの優先順位を維持 |
| `ui/icons.blood` | 独自アイコンの描画と当たり判定を確認。座標と既存の形状を維持 |
| `ui/keyboard.blood` | `KeyStroke` から `KeyAction` を決定。行移動と選択、音量とシークを区別 |
| `ui/layout.blood` | 配置、ヒートマップ、メニューの状態を保持。ファイルメニューだけが対象行・選択数・一覧の版を持つ |
| `ui/library_view.blood` | 列・省略・サムネイル・ホバーと選択色を確認。列の表示には借りたテキストを使う |
| `ui/menus.blood` | 項目の種類と状態からメニューを構成。確認画面の対象一覧と結果を最後まで移動可能にする |
| `ui/paint.blood` | 描画対象、文字レイアウト、フォーカス、ヒントとヒット領域を確認。COM の解放順を維持 |
| `ui/player_view.blood` | 画面の描画を起動処理から分離。映像、弾幕、操作部、重ねる画面の順序を維持 |
| `ui/pointer.blood` | ドラッグ中だけ有効なシーク位置、列の境界、登録対象を `Drag` に格納。取り消しで破棄 |
| `ui/theme.blood` | `ThemeMode` と Windows の設定・ハイコントラストを分ける。選択色、動き軽減、タイトルバーと別ウィンドウに反映 |

### tests/native

`./build.sh --probe` では検査用の入口を使う。本体と同じパッケージで実ファイル、ウィンドウ、描画、オーディオ処理を試せる。検査用 EXE は配布候補の ZIP に含めない。

| ファイル | 何を確認するか |
| --- | --- |
| `caption_probe.blood` | 同一時刻の弾幕、再描画、シークと画像の寿命 |
| `checkpoint_probe.blood` | 時刻を進めた時と直接移動した時の位置、将来の固定行の予約 |
| `color_probe.blood` | 同梱の合成色票をデコードした結果。縦長、SD / HD とレンジの違い |
| `desktop_probe.blood` | 本物のウィンドウとメッセージ処理。ドロップ、入力、シーク拒否、縮小、アイコン、文字倍率 |
| `dialog_probe.blood` | 設定と一覧の別ウィンドウ、編集、閉じる操作、診断、メニュー、フォーカスの復帰 |
| `directory_probe.blood` | 既存の仮想一覧で末尾への移動、選択、切り替えた並び順、部分一致を検査 |
| `entry.blood` | 検査用の起動・終了と各検査の成否を取りまとめる。任意の実サービス確認とは分離 |
| `folder_removal_probe.blood` | 使い捨てのファイルとフォルダーで取消、再生対象、差し替え、混在と一部失敗を確認 |
| `frame_probe.blood` | 合成動画を固定時刻で読み戻し、画素、ヒートマップ、コメント件数、100%・150% を確認 |
| `guest_probe.blood` | 外部送信のない `GuestApi.Fixture` と、接続前に取り消した本物の WinHTTP セッション |
| `history_probe.blood` | 合成履歴、壊れたページ、中止、古い書き込みと原本の維持 |
| `library_probe.blood` | 行、列、キャッシュ画像、右クリック、検索、ダブルクリック、再起動後の復元とテーマ通知 |
| `open_probe.blood` | 先行フレームの遅い到着と、新しいフレーム準備後の中断で再生中の動画が残ること |
| `past_probe.blood` | 合成の過去ページを実際のワーカーと UI に渡し、取消・更新・件数制限を確認 |
| `pcm_probe.blood` | 任意の許可済み PCM 素材を使う入出力経路。通常の CI とは別 |
| `picker_probe.blood` | シェルの選択画面、取り消し、再生維持、開いている間の終了 |
| `presentation_probe.blood` | 一覧の表示元変更、行の押下中の更新、ドラッグによる NG 登録時の対象 |
| `profile_probe.blood` | 合成の WebView2 保存領域を別プロセスで再読込。分離、ログアウト、消去を確認 |
| `readable_probe.blood` | 重なり回避の切り替え、シーク、一覧とヒートマップの整合 |
| `removal_probe.blood` | 使い捨ての対象、選択の維持、ファイルの削除確認と失敗時の保護 |
| `snapshot_probe.blood` | 読み書きの順序、動画変更、終了、オフライン切り替え時の保存 |
| `storage_probe.blood` | 欠落、上限、破損、ハードリンク、排他置換、未対応版の起動拒否 |
| `sync_probe.blood` | 合成動画の同期音を 7 速度で 16 か所ずつ確認。出力デバイスの有無に依存しない |
| `visibility_probe.blood` | 終端、停止、再再生、自動全画面と手動全画面の違い、パネルの復帰 |
| `voice_probe.blood` | XAudio2 が使える環境での再生、切り替えと失敗からの復帰。出力先のない環境では別に記録 |
| `web_probe.blood` | COM コールバック、模擬ページ、許可しない遷移と専用保存領域。本人ログインの証明は含まない |

### 周辺ファイル

- `build.sh` は通常のサブディレクトリから Blood ソースとロックファイルを作業用の場所へコピーする。隠しキャッシュを取り込まない。`tools/ci-toolchain.sh`、`tools/win-resources.sh`、`resources` は公式ツールと既存のアイコン、版情報の経路を維持。`tools/package.py` は同梱対象とハッシュ、相対リンク、画像を検査する。
- `.github/workflows/windows.yml` は Linux で作成した候補を Windows へ渡す。`tests/windows-smoke.ps1` は ZIP を展開して製品の入口を実行する。`tests/native-probe.ps1` は別の検査バイナリでゲスト層、候補破棄、保存保護、設定版拒否を含む成功記録を要求する。`tests/official-page.test.mjs` は移動先のページ内スクリプトを読み込む。
- `testdata` は既存の合成映像・同期音を使う。`Measure.ps1`、`tests/check_trace.py`、`tests/density_fixture.py`、`tests/measure_pitch.py` は以前からある手動検査用の資材。今回は新たな負荷比較を実施しない。ライセンスと出典は [NOTICES.md](../NOTICES.md) にまとめている。

## 回帰の見方

生成する入力は 7 系統。ファイル名に含む全角縦線、一覧の範囲選択、フォルダーを含む削除の可否、倍率設定の保存と再読込、再生時計の引き継ぎ、各 PCM 幅の読み書き、シーク先での可視時間を検査する。ごみ箱のテストは新規の試験領域に限定し、通常のユーザーファイルは対象にしない。

この表はソースと検査の範囲を示す。実行済みのコミット、OS、実機の結果は [検証記録](VERIFICATION.md) と候補ごとの確認記録で区別する。Windows CI の合成ページは本物のアカウントの認証、音声デバイスのない環境での PCM 検査は実際のスピーカーの聴取、クロスリンクは ARM64 実行をそれぞれ保証しない。
