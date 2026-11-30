# pdfme のフィールドを PDF 上で左上基準の位置に描画する

Status: open
Model: gpt-6.2-sol
Created: 2026-11-30
Updated: 2026-11-30
Branch: codex/20261130-pdfme-top-left-pdf-export

## 概要

pdfme の位置指定に従い、帳票の左上から測った位置にフィールドを PDF 出力する。

## 背景

pdfme の `position` はページ左上を原点とする mm 指定である。`bdf_form_fill` は、ページ寸法を持つオブジェクトと固定 PDF のデータ URL を `basePdf` として受け付ける。

## 問題

npm 配布版 `bdf.mbt@2026.11.22` で、A4 縦の `x=110 mm, y=65 mm, w=6 mm, h=8 mm` に指定したチェック欄を PDF に出力すると、ON/OFF の差分が左上原点の `[311,634,329,657]` px に現れる。期待範囲は `[311,184,328,206]` px 付近で、境界のアンチエイリアスと線幅を考慮しても上下方向に約450 px ずれる。矩形の値は左・上・右・下の順で端を含む。寸法オブジェクトと固定 PDF の両方で同じ結果になる。

## 目標

PDF 出力時も pdfme の座標で指定したページ内の位置と大きさを保持する。

## 対象外

テンプレート編集画面と、外部 PDF のフォント互換性全般。

## 提案する方針

`form/pdfme/pdfme.mbt` の `FieldPainter::draw_field` が作る座標と、BDF のページレイヤーを PDF に書き出す際の座標変換を照合する。寸法オブジェクトの経路でも再現するため、固定 PDF のインポートだけに原因を限定せず、共通経路で変換を特定する。

## 受け入れ条件

- [ ] 縦・横ページで、チェック欄の ON/OFF の画素差が指定矩形の内側または境界から2 px以内に収まる。
- [ ] 固定 PDF と寸法オブジェクトの両方で、指定したページに描画される。固定 PDF の背景と未配置ページの描画を維持する。
- [ ] 文字フィールドと既存 BDFT の再出力を確認し、BDF と PDF の描画位置を照合する。

## テスト計画

空のディレクトリで `npm install --save-exact bdf.mbt@2026.11.22` を実行し、以下を `repro.mjs` に保存して `node repro.mjs` を実行する。

```js
import { writeFile } from "node:fs/promises";
import { bdf_form_fill } from "bdf.mbt/forms";
import { exportPdf } from "bdf.mbt/pdf";

const encode = (object) => new TextEncoder().encode(JSON.stringify(object));

async function render(basePdf, fields, data) {
  const filled = JSON.parse(bdf_form_fill(
    encode({ basePdf, schemas: [fields] }), JSON.stringify(data), "[]", true,
  ));
  if (!filled.ok || filled.warnings.length) throw new Error(JSON.stringify(filled));
  const pdf = await exportPdf(Uint8Array.from(Buffer.from(filled.bdf, "base64")));
  if (pdf.warnings.length) throw new Error(pdf.warnings.join("\n"));
  return pdf.bytes;
}

const size = { width: 210, height: 297 };
const blank = await render(size, [], {});
const fixed = "data:application/pdf;base64," + Buffer.from(blank).toString("base64");
const field = {
  name: "check", type: "checkbox", position: { x: 110, y: 65 }, width: 6, height: 8,
};
for (const [kind, base] of [["empty-page", size], ["fixed-pdf", fixed]]) {
  for (const check of [true, false]) {
    await writeFile(`pdfme-${kind}-${check}.pdf`, await render(base, [field], { check }));
  }
}
```

`pdftoppm -gray -r 72 -singlefile pdfme-fixed-pdf-true.pdf pdfme-on` と、同じ引数で OFF 版を PGM に描画する。グレースケールの画素が異なる座標の最小・最大値を計測する。寸法オブジェクトを使う `pdfme-empty-page-*.pdf` にも同じ比較を行う。Linux x86_64、Node.js 26.13.1、Poppler 26.05.0 ではいずれも114画素が上記の実測範囲で異なった。

## リスク

共通の座標変換を変更する場合は、既存 BDFT の位置と他形式の PDF 出力への影響を確認する。

## 変更履歴

`CHANGES.md` impact: yes

- pdfme 形式から PDF を出力する際に、フィールドを指定した左上基準の位置に描画する。

## 注記

再現コードは公開 API と空白の合成ページだけを使用する。
