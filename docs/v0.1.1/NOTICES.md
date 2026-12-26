> Niconeon Blood v0.1.1 の履歴資料です。BloodCue の手順はリポジトリ直下の README を参照してください。

# 出典とライセンス

Niconeon Blood は sh4869221b の依頼に基づく Windows 用移植です。

このリポジトリには、アプリケーション全体に適用するライセンスを設定していません。各ライセンスの適用範囲は、以下に示すそれぞれの著作物です。ソースの公開によってアプリケーション全体の再配布や改変を一律に許諾するものではありません。

- [Niconeon v0.1.25](https://github.com/sh4869221b/niconeon/tree/9b3723deb8d24b27a42277713578a2205491f18f) の操作仕様、動作テスト、コメントの取得手順、保存時の検証方法を参照しました。公式ページ内で実行する `source/account/official_page.blood` は同版の [past_page.js](https://github.com/sh4869221b/niconeon/blob/9b3723deb8d24b27a42277713578a2205491f18f/past_page.js) を組み込んでいます。同期デモの sync.mp4 と試験用の silent.mp4 は同版の testdata にある作者の合成素材です。silent.mp4 は開発用です。
- `testdata/bars-*.mp4` は検査専用です。FFmpeg 7.1.5 の `smptebars` フィルター出力を libx264 で符号化した 3 秒の無音映像です。ダウンロードした映像や音楽、外部の DLL、FFmpeg 自体は含みません。検査用の 4 ファイルはアプリの ZIP にも含みません。
- [Niconeon v0.1.25 のアイコン](https://github.com/sh4869221b/niconeon/blob/9b3723deb8d24b27a42277713578a2205491f18f/tools/generate-app-icon.py) は同版の Windows リソースから 7 サイズの画像データを変更せず取り出し、ICO に収録しました。Go オブジェクトファイルは組み込んでいません。
- [niconico-mygo-shared v0.3.4](https://github.com/sh4869221b/niconico-mygo-shared/tree/f65ac295d2f79bfcbcd0cda8c0ffdfa9a0cb33a5) の comment、commenttext、danmaku、テーマ処理と WebView2 の設計を参照しました。[元の出典](https://github.com/sh4869221b/niconico-mygo-shared/blob/f65ac295d2f79bfcbcd0cda8c0ffdfa9a0cb33a5/NOTICES.md) には Desktop MyGo、MyGo、その他の原著作物の情報があります。MyGo の表記は [MyGo-LICENSE](../../notices/MyGo-LICENSE) に収録しました。
- 起点となった BloodNiconeon-PureBlood-pitch-x64-rc2.zip の SHA-256 は `8e530aeffd3e51d142f39b09056d67ce65d6ce710f41b5b4683c2ae446fa0692` です。Blood の WSOLA と Windows ネイティブ再生経路を引き継ぎました。
- [Blood 0.0.23](https://github.com/anomalyco/blood/tree/f3fc22cb0beab5bef698feaf274a7d472deb61af) の標準ライブラリと pkg/regex を使用します。[MITライセンス](../../notices/LICENSE)、[Unicodeライセンス](../../notices/UNICODE-LICENSE.txt)、[Blood配布物の第三者表記](../../notices/THIRD-PARTY-NOTICES.md) を収録しています。これらの表記はアプリケーション全体への再配布許諾を意味しません。
- Microsoft Windows、Media Foundation、Direct3D、Direct2D、DirectWrite、XAudio2、WebView2 は各権利者の製品です。インストール済みのシステム機能を利用します。コンパイラー、SDK、WebView2 Runtime、Go のランタイム、外部の実行補助プログラムは同梱していません。
