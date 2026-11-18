# テキスト baseline の描画・選択契約

対象は main `67ea8d38f76738778ae06aafe0641b269ead5159` の調査であり、
この調査による runtime の変更はない。
私有の利用側アダプターや報告された原文書を再現したという意味ではない。

## 情報の保持と補正箇所

`render/text.mbt` の `extract_text_with_baselines` は、通常の TextRun と並行する baseline 配列を返す。
明示フォントを持つ top 基準の単純な root object が対象になる。
Use、group、mask、figure、transform 等を含む object は従来の baseline=0 経路に戻る。
`browser/browser.mbt` は単一 layer の main-thread interactive viewer にこの配列を適用する。
Worker、sheet、複合 object、その他の baseline を同じ対応済み範囲とは扱わない。

`browser/find.mbt` は同じ font と文字列を Canvas で測り、alphabetic と指定 baseline の
`fontBoundingBoxAscent` の差で検索用 anchor を正規化する。
この値が使えない場合は `actualBoundingBoxAscent` を用いる。
`browser/textlayer.mbt` も同じ baseline shift を選択 span に適用する。
保存 BDF の座標や Worker TextRun を書き換える処理ではない。

選択領域の高さには既存の font size × 0.8 / 0.2 の近似が残る。
字面の ink bounds と font の行領域は別であり、矩形が字形と同一であるとは約束しない。
この近似を新しい恒久仕様として採用したものでもない。

## 利用側での二重補正を避ける

明示 top と元の anchor を渡す対応範囲では、描画のための手動 y offset を
さらに選択・検索へ加えると二重補正になり得る。
補正を撤去する前に、同じ BDF・font・viewer mode を固定し、描画、検索矩形、
選択、hit/caret、copy をそれぞれ確認する。
旧 Worker や非対応の複合 object に対する補正を一律に削除してはならない。
今回の変更は test と文書だけなので既存文書の描画座標を変更しない。
将来 runtime を拡張する場合は、旧経路との出力差と利用側補正の移行を独立して検証する。

## 再現条件と解釈

[事前測定 protocol](../compat/continuous/text-baseline-matrix.md) と harness を参照。
公開 OFL font と完全合成 BDF のみを用いる。
共通フォントと実 fallback の 2 構成、倍率 0.75 / 1 / 1.5、DPR 1 / 2、各 2 ページを測る。
Chrome の実使用 font 情報と cmap を確認し、font ロード API の成功だけで fallback 成功としない。

同一 CSS 座標の比較は事前閾値 0.25 CSS px、ink containment は AA 用に 2 device pixels を許容する。
倍率・DPR 間で raster の完全一致は要求しない。
ink の測定は canvas 全幅を行ごとに分割して走査し、分割境界に接する ink は失敗とする。
フォント固有の bearing / line gap と baseline の誤りを混同しない。

単一 run の選択は実 mouse drag、copy はアプリケーションの copy event を使う。
OS clipboard 権限の検証ではない。
複数ページ範囲は明示 DOM Range で確認し、ページをまたぐ mouse drag の検証とは区別する。
DOM Selection の文字列とアプリケーションの copy serializer は異なる separator / 改行契約を持つため、
それぞれの期待値を完全一致で確認し、欠けた文字や空白を正規化して隠さない。

私有利用側の手動補正の有無や誤用は未確認であり、今回の公開 fixture だけから原因を断定しない。
共通 API の確認された範囲と既知の非対応範囲は、利用側の再現結果とは別に扱う。

## 固定実測の結果

測定 test HEAD は `30b75721cfb2c899da1d04129a9a8bd684c1f676`、
条件欠落を検出する analyzer 追補は `274e463e68575409ef5081ebb27585a570f59d8e`。
Linux / Chromium 156.0.8078.4 / Playwright 1.64.1 で 12 条件・144 標本を測定した。
全標本で ink containment、検索矩形、hit/caret、実 font、mouse drag、copy が事前基準内だった。
複数ページ DOM Range / copy も 12 条件で期待値に一致した。
検索と span の座標差の最大値は 0.0000488282 CSS px。
ink overflow の最大値は 1.395206 CSS px で、各条件の許容 2 device pixels 内に収まった。
この値は glyph の輪郭と行ボックスが同一であることを意味しない。

[固定結果・hash 一覧](../compat/continuous/text-baseline-results.json) に bundle、font、
合成 BDF、package-lock の SHA を保存した。
fallback の mixed run は実際に STIX 5 glyphs と M PLUS 3 glyphs を使用した。
Worker 旧契約の browser 試験と、非対応複合条件を含む render 409 tests を各 3 target で確認した。
analyzer は条件重複・欠落を含む 11 種類の改変入力を拒否し、既存出力への上書きも拒否した。
全 repository の test、release、OS clipboard、私有利用側の実行は今回行っていない。

原調査課題の条件について、固定再現、情報伝達の特定、誤差測定、共通側と未確認利用側の分離、
二重補正回避の手順を記録した。
今回の範囲に新規 runtime 不具合は確認されず、Worker 等の既知非対応を修正済みにはしない。
