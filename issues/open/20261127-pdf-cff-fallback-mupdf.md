# Noto Sans CJKのOpenType/CFFを埋め込んだPDFがMuPDFで白紙になる

Status: open
Created: 2026-11-27
Updated: 2026-11-27
Branch: codex/docs/20261127-pdf-cff-fallback-mupdf

## 観測

npm配布版 `bdf.mbt@2026.11.19` の `exportPdf` に Noto Sans CJK JP Regular（OpenType/CFF）を渡すと、1ページのPDFが警告なしで生成される。Poppler 25.03.0は `日本` を描画・抽出する。PyMuPDF 1.26.6はテキストを抽出するがページ全体を白で描画し、`FT_Load_Glyph(BDFF0,1,FT_LOAD_NO_HINTING): invalid argument` を報告する。同じBDFをNoto Sans JPのTrueType版で出力するとPyMuPDFでも描画される。フォント埋め込みの問題箇所は未特定。

## 最小再現

Linux x64、Node.js 24.22.3、Python 3.12.14。空の作業ディレクトリで次を実行する。

```sh
npm install --save-exact bdf.mbt@2026.11.19
python3 -m pip install python-docx==1.2.0 PyMuPDF==1.26.6
python3 -c 'from docx import Document; d=Document(); d.add_paragraph("{{x}}"); d.save("repro.docx")'
curl -fL https://raw.githubusercontent.com/notofonts/noto-cjk/main/Sans/OTF/Japanese/NotoSansCJKjp-Regular.otf -o noto.otf
```

確認時のフォントSHA-256は `68a3fc98800b2a27b371f2fb79991daf3633bd89309d4ffaa6946fd587f375b5`。

次を `repro.mjs` に保存する。

```js
import { readFile, writeFile } from "node:fs/promises";
import { bdf_form_fill } from "bdf.mbt/forms";
import { exportPdf } from "bdf.mbt/pdf";

const docx = await readFile("repro.docx");
const fill = JSON.parse(bdf_form_fill(docx, '{"x":"日本"}', "[]", true));
if (!fill.ok) throw new Error(fill.error);
const pdf = await exportPdf(Buffer.from(fill.bdf, "base64"), {
  views: ["pages"],
  fallbackFont: await readFile("noto.otf"),
});
console.log(pdf.pages, pdf.warnings);
await writeFile("report.pdf", pdf.bytes);
```

```sh
node repro.mjs
pdftotext report.pdf -
python3 -c 'import fitz; d=fitz.open("report.pdf"); p=d[0]; print(repr(p.get_text()), set(p.get_pixmap().samples)); print(fitz.TOOLS.mupdf_warnings())'
```

現状は `1 []`、抽出テキストに `日本`、MuPDFの画素値は `{255}`。通常のPDFと同一BDFのTrueType版は同じMuPDF環境で白紙にならない。

## 受入条件

- [ ] OpenType/CFFの再現PDFで日本語がMuPDFとPopplerの両方で描画され、文字抽出も成功する。
- [ ] TrueTypeフォールバックの描画と文字抽出に回帰がない。
- [ ] 書き出しがサポートできないフォント構造に遭遇した場合は、結果の警告またはエラーに反映する。

下流の受入状況は [kintone-bdf-form PR #1](https://github.com/f4ah6o/kintone-bdf-form/pull/1) を参照。
