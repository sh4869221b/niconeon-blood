# Local の機能と共通仕様

[機能対照表の全文](https://github.com/sh4869221b/bloodcue-core/blob/adcfdd8dd59f01724d838504df9053956da53457/docs/PARITY.md) は実際に固定した Core と同じコミットです。Niconeon と Desktop MyGo の各挙動、採用した契約と異なる理由をまとめています。[実装の担当範囲](https://github.com/sh4869221b/bloodcue-core/blob/adcfdd8dd59f01724d838504df9053956da53457/docs/BLOOD.md) と [関連 Issue](https://github.com/sh4869221b/bloodcue-core/blob/adcfdd8dd59f01724d838504df9053956da53457/docs/ISSUES.md) も参照してください。

| 操作 | 両アプリの動作 |
| --- | --- |
| Space、Home、← / →、Ctrl+↑ / ↓ | 再生・停止、先頭、5 秒戻す・進める、映像にフォーカスがあるときの 2 倍・等速。入力欄や一覧は独自のキーを優先 |
| 音声・速度 | WSOLA で音程を維持。音声初期化や速度変更が失敗しても直前の適用値と保存値を保つ |
| C、Ctrl+L、Ctrl+I | 弾幕の表示、コメント一覧、概要。手動で一覧を読むと追従停止。現在位置に一度戻る操作と追従再開を区別。行からシーク可能 |
| NG とヒートマップ | 匿名 ID は動画単位で照合。一覧・弾幕・密度に同じ NG を適用。弾幕を隠しても一覧と密度は維持 |
| コメント取得 | 同名ファイル優先。動画 ID から取得。確認済みログインを優先し、未ログインと失効時は公開分。認証済みの現在コメントは表示専用。公開キャッシュ・通常履歴と保護した過去分を分離 |
| 設定と認証 | OS 追従、ライト、ダーク、ハイコントラスト、動き軽減。WebView2 は明示的なログイン時だけ。定期的な認証確認は行わない |
| 入力元の違い | Local はファイルとフォルダー、Stream は検索と正規の配信許可。ファイルの削除は Local に限る |

Local は同名コメントを優先し、破損を自動通信で隠しません。右クリックのごみ箱移動はフォルダーを含む複数選択も扱います。Delete と Shift+Delete はファイルだけを対象に別々に確認します。ごみ箱が利用できないときに完全削除に切り替えません。

両アプリとも [共通検査](https://github.com/sh4869221b/bloodcue-core/blob/adcfdd8dd59f01724d838504df9053956da53457/tests/shared/contract.blood) と [認証の境界検査](https://github.com/sh4869221b/bloodcue-core/blob/adcfdd8dd59f01724d838504df9053956da53457/tests/official-page.test.mjs) を実行します。
