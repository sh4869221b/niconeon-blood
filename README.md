# BloodCue Local

**開発版 0.2.0-dev** ・ [Windows CI](https://github.com/sh4869221b/bloodcue-local/actions/workflows/windows.yml) ・ [機能対照表](docs/PARITY.md) ・ [ビルド](docs/BUILD.md)

手元の動画とニコニコのコメントを一緒に再生する Windows x64 プレイヤーです。以前の **Niconeon Blood** の履歴とタグをこのリポジトリで引き継ぎます。

![Local で合成動画と弾幕を再生する画面](https://raw.githubusercontent.com/sh4869221b/bloodcue-core/083fa510211e4a11a58bb8d6ce61c7103bbcbcf9/docs/screenshots/local-library.png)

`Ctrl+O` で動画を選ぶか、ファイルやフォルダーをドロップします。左の一覧は検索、並び替え、列幅、サムネイル表示を変更できます。動画の隣の `本編.comments.json` を優先します。`Ctrl+L` で一覧、`C` で弾幕表示を切り替えます。

従来の保存先 `%LOCALAPPDATA%\NiconeonBlood` を維持します。旧ログインの引き継ぎは明示操作が必要です。既存のタグと Scoop の `niconeon-blood` は旧版を指します。旧バージョンの手順は [v0.1.1 の文書](docs/v0.1.1/README.md) にあります。

## 試用

未署名の開発版です。Windows 10 / 11 x64、AVX2、Media Foundation、Direct3D 11 と音声出力を使います。WebView2 は利用者が明示的に公式ログインを開いたときだけ必要です。認証済みセッションの再利用には Windows のユーザー保護を使用します。

[検証範囲](https://github.com/sh4869221b/bloodcue-core/blob/083fa510211e4a11a58bb8d6ce61c7103bbcbcf9/docs/VERIFICATION.md) を確認し、別の検証用フォルダーへ展開します。PowerShell で次を実行すると、既存の保存先を使わずに 16 秒の合成デモを試せます。あらかじめ音量を下げてください。

~~~powershell
$trial = Join-Path $env:LOCALAPPDATA ('BloodCue-Trial-Local-' + [guid]::NewGuid().ToString('N'))
.\BloodCueLocal.exe --profile-dir $trial --demo
~~~

## 開発

[BloodCue Core](https://github.com/sh4869221b/bloodcue-core/blob/083fa510211e4a11a58bb8d6ce61c7103bbcbcf9/README.md) の `083fa510211e4a11a58bb8d6ce61c7103bbcbcf9` をサブモジュールとして固定しています。両製品が共通の再生経路、音程保持、UI、テーマ、コメント管理と認証処理を使います。Blood 0.0.23 と Zig 0.14.1 でビルドします。実環境でのログイン、実配信・過去コメント、聴感、IME、実際のごみ箱の動作は自動検査の保証外です。

[操作ガイド](https://github.com/sh4869221b/bloodcue-core/blob/083fa510211e4a11a58bb8d6ce61c7103bbcbcf9/GUIDE.md) · [設計](https://github.com/sh4869221b/bloodcue-core/blob/083fa510211e4a11a58bb8d6ce61c7103bbcbcf9/docs/BLOOD.md) · [実機確認票](https://github.com/sh4869221b/bloodcue-core/blob/083fa510211e4a11a58bb8d6ce61c7103bbcbcf9/docs/NUCBOX.md) · [利用条件](LICENSE.md) · [第三者表記](NOTICES.md) · [BloodCue Stream](https://github.com/sh4869221b/bloodcue-stream)
