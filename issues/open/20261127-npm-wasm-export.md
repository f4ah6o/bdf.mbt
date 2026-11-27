# npm パッケージに wasm-gc と JavaScript の書き出しバンドルを同梱する

Status: open
Model: unknown
Created: 2026-11-27
Updated: 2026-11-27
Branch: codex/npm-wasm-export

## 概要

`bdf.mbt` の npm 配布物に、`bridge/wasm` の wasm-gc バイナリと JavaScript バンドルを追加する。
利用者が npm パッケージだけで、デモサイトと同じ書き出し機能を使えるようにする。

## 背景

`bdf.mbt@2026.11.17` にはブラウザ、変換・描画 Worker、フォーム、プラグイン、PDF 単体 API のビルド済みバンドルが含まれる。
サイトでは、それらに加えて `bridge/wasm` から生成した `wasm-gc.wasm` と `export.js` を使う。 [npm の配布版](https://www.npmjs.com/package/bdf.mbt/v/2026.11.17)

## 問題

この2ファイルは npm 配布物に含まれていない。
デモサイトの書き出しを配布済みリリースとそろえるには、その版のソースと MoonBit のビルド環境が別途必要になる。

## 目標

同一リリースに `dist/wasm-gc.wasm` と `dist/export.js` を収録し、`bdf.mbt/wasm-gc.wasm` と `bdf.mbt/export.js` から参照できるようにする。

## 対象外

- 書き出し API の動作や既存 npm エクスポートの変更
- 過去に公開した npm バージョンの差し替え
- このイシューの登録に伴う npm の公開やサイトの本番デプロイ

## 提案する方針

1. npm リリースのビルドに `moon build bridge/wasm --target js --release` と `moon build bridge/wasm --target wasm-gc --release` を追加する。両方を他の配布バンドルと同じソースコミットから作る。
2. `plugin/tools/library-pack.mjs` の収録許可リスト、公開サブパス、必要な型宣言とライセンス表示を更新する。
3. JavaScript の読み込み例と、Wasm バイナリを `application/wasm` で配信して読み込む例をパッケージの README に追加する。

## 受け入れ条件

- [ ] npm tarball に両ファイルが入り、インストールしたパッケージから公開サブパスで解決できる。
- [ ] Git チェックアウトや MoonBit がない利用側の環境で、JavaScript の書き出しとブラウザの wasm-gc 実行を確認できる。
- [ ] 既存エクスポートと許可リストの検証が通る。

## テスト計画

- リリース用 pack をローカルで実行し、tarball のファイル一覧と `package.json` の exports を検査する。
- tarball を一時ディレクトリへインストールし、JavaScript 側でサンプル BDF を書き出す。
- Chromium で同じ tarball の Wasm を読み込み、サンプル変換が完了することを確認する。

## リスク

- 大きなバンドルを2つ追加するため、tarball サイズと展開後のサイズを確認する。
- wasm-gc の動作はブラウザの WasmGC と JavaScript 文字列組み込みの対応に依存する。読み込み例に要件を明記する。

## 変更履歴

`CHANGES.md` impact: yes

- Include the WebAssembly GC and JavaScript export bundles in the npm package.

## 注記

サイトが npm 配布物だけで書き出し用ファイルをそろえられるようになった時点で、公開用ビルドの Git タグからの生成を置き換えられる。
