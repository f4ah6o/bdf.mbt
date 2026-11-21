# thumbnail と segment の移植

Status: done
Model: deepseek-v4-1-flash-1017
Created: 2026-11-09
Updated: 2026-11-21
Branch: feat/20261121-thumbnail-segment

## 概要

上流 `thumbnail`（357 行）と `segment`（180 行）を移植する。

## 背景

サイトの `/thumbnail/` は既に bdf.mbt でサムネイルを描いているが、上流 `thumbnail` パッケージ相当の API は無い。`segment` は ECDH で封印したページセグメントを HTTP で配るハンドラで、`core` の ECDH と `core.select_pages` を使う。

## 問題

サムネイル生成とセグメント配信の API が無い。

## 目標

両パッケージ相当の API が存在する。

## 対象外

HTTP サーバ本体（`print/server` とは別）。

## 提案する方針

`thumbnail` は `render` のページ描画と `convert/raster` のスケーリングを使う。`segment` は `core` の ECDH と `select_pages` を使い、HTTP ハンドラはトランスポート抽象にする。

## 受け入れ条件

- [x] `thumbnail` が 4 サイズのサムネイルを返す
- [x] `segment` がリクエストの鍵で封印したセグメントを返す
- [x] `moon test --target js`、`--target wasm-gc`、`--target native` が green

## テスト計画

- `moon test --target js`
- `moon test --target wasm-gc`
- `moon test --target native`
- 上流 fixture でサムネイルとセグメントを生成する

## リスク

`segment` の HTTP 層は native でソケットが要る。トランスポート抽象で切り離す。

## 変更履歴

`CHANGES.md` impact: yes（公開の要求範囲計算 API）

## 注記

上流の行数は `thumbnail` 357 と `segment` 180 の合計 537。

## 2026-11-16 の進捗

- `segment.plan` は manifest 内のビュー、要求ページ、既取得 `have` 範囲を検証し、上流 `segment.Handler.segment` と同様に既定 10 ページの半開区間を返す。最後の区間はページ数で切り詰め、加算の整数オーバーフローも避ける。
- 25 ページ・別ビューを持つ合成 manifest、無効なページと範囲、サイズ 1〜30 の全ページを確認。`moon test segment` は js、wasm-gc、native でそれぞれ 3/3 成功し、上流 `go test ./segment` も成功した。
- この API は範囲の計画のみで、鍵の検証、権限確認、パーツの抽出、セグメントの書き出しと ECDH 封印、HTTP 応答は行わない。thumbnail API も未着手のため Issue は open のまま。上流の現行 thumbnail API は任意サイズ指定で、4 サイズ固定という上記受け入れ条件は要見直し。

## 2026-11-16 セグメントの組み立て

- `segment.write_unsealed` は選択されたページだけのレイヤーと依存するオブジェクト・画像・フォント・外部パスを保持し、`have` に含まれるページの共有依存を省いて、テキスト索引を外した BDF を作る。残りのページ・ビューの寸法は維持する。ソース全パーツを検証するため、未選択パーツが壊れている場合も拒否する。
- 上流 `a5e4d7a` が生成した 7 ページ文書を使い、`have` あり・なしのページ構造と保存パーツを上流出力と比較した。欠落依存・破損データ・範囲外やシートの拒否も確認。`core.prepare_sealing` で結果を封印準備できるが、鍵の生成・ECDH 封印と HTTP は未実装。
- `moon test segment` は js、wasm-gc、native で各 8/8 成功。thumbnail も残るため Issue は open のまま。

## 2026-11-16 Web Crypto でのセグメント封印

- JS の `encrypt_bdf_segment_ecdh` は要求ページと既取得範囲を検証し、Web Crypto の新しい P-256 一時鍵と AES-GCM コンテンツ鍵でセグメントを封印する。許可判定と HTTP 応答は呼び出し元の責任。native / wasm-gc 用の封印インターフェースは未実装。
- `npm run test:segment-sealed` で上流の BDF リーダーによる復号・2 セグメントの結合・共有パーツ省略、異なる鍵、破損、無効な要求と公開鍵、要求ごとに異なる一時鍵を検証した。テストを visual aggregate に追加した。
- thumbnail と JS 以外の封印経路が残るため Issue は open のまま。

## 2026-11-16 白紙サムネイルの修正

- サイトのサムネイルは従来、暗い画素が現れるまで待っていたため、白紙や疎な内容をタイムアウトしていた。ページとシートの描画完了状態を待つようにした。
- `BDF_ONLY="thumbnail page" node site/test.mjs` は、既存 DOCX、白紙 BDF、XLSX からの 4 サイズ生成を確認して成功。`moon test browser --target js` は 49/49、vlmkit のサンプル選択フローも成功。サーバー側 thumbnail パッケージは未実装なので受け入れ条件は未完了のまま。


## 2026-11-21 API 実装と検証

- `bdf_make_thumbnails` は固定ページの先頭、連続ビューの上部、またはシートの A1 から、既定で 96 / 160 / 256 / 480 px の PNG を返す。文書メタデータで自動モードを決める。プレビューも同じ API を使う。[ブラウザー API](../../docs/browser.md#png-thumbnails)
- `thumbnail.plan` と `thumbnail.make_png` は JS・Wasm GC・native で描画領域の計算と PNG エンコードを提供する。ブラウザーの描画には既存 Canvas Worker を使う。ブラウザー外で画素を生成する場合はホストのラスタライザーを渡す。
- `segment.seal_ecdh` は指定ページを含む範囲と依存パーツを取り出し、ホストの ECDH/AES-GCM で要求元の公開鍵向けに封印する。ブラウザー版は Web Crypto を使用する。HTTP 配信とアクセス許可の判定は呼び出し元が担う。[セグメント API](../../segment/README.md)
- **PASS** `node .github/local/moon-test.mjs <target>`。保守対象は JS 8,200/8,200、Wasm GC 8,111/8,111、native 8,109/8,109。固定上流の7ページ BDF から範囲を封印し、復号後のページと依存パーツを3ターゲットで照合した。
- **PASS** `BDF_ONLY="thumbnail page" node site/test.mjs` の Chromium 3件と、`node compat/thumbnail/verify.mjs <upstream-checkout>`。固定上流 `a5e4d7a6` の Word、PowerPoint、PDF 2件、Excel、Markdown から各4枚を出力し、寸法・crop/fit・PNG の画素を確認した。
- **PASS** `npm run test:segment-sealed`。上流のブラウザーリーダーでの復号、共有パーツの復元、リクエストごとの新規鍵、誤った鍵・破損・不正範囲の拒否を確認した。
- **PASS** `npm run build:site`、`node site/check-links.mjs`（40ページ）、`ROADMAP_BASE=HEAD node .github/local/validate-roadmap.mjs`（64課題）。
- **FAIL（基点でも再現）** `moon build cmd/bdf --target wasm` は使用した MoonBit で `cmd/bdf/input.mbt` の `File.read_at` を解決できない。今回の3ターゲットの試験とは別の線形 Wasm CLI。
