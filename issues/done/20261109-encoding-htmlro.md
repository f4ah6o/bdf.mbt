# encoding/htmlro の移植: HTML トークナイザー・ツリーパーサー

Status: done
Model: unknown
Created: 2026-11-09
Updated: 2026-11-17
Branch: feat/20261109-encoding-htmlro

## 概要

固定上流 `encoding/htmlro` の読み取り専用 HTML トークナイザー・ツリーパーサーとの互換性を整備する。

## 背景

[固定上流 README](https://github.com/shibukawa/bdf/blob/a5e4d7a6b202cfe73de44b0be51f6fb86cd8ee22/encoding/htmlro/README.md) は読み取り専用 HTML tokenizer / tree parser と値の参照復号を説明している。Readability 本文抽出器という旧記載は誤り。`convert/reader` の描画用ブロックモデルとは異なる責務である。

## 問題

現 `convert/html` の簡易タグ・属性処理と上流 tokenizer / tree parser の互換性が未検証。

## 目標

上流に対応するトークン、属性値、ツリーの契約を確認し、必要な HTML 読み取り機能を提供する。

## 対象外

CSS レイアウト、Readability による本文選定、既定の全文変換を記事だけへ変更すること。

## 提案する方針

上流の tokenizer、値の復号、tree parser を独立して照合する。まず既存 HTML 変換の参照復号を修正し、完全な名前付き参照・数値参照、トークン境界、HTML ツリー構築は後続とする。既存の全文変換とブロック描画は維持し、薄い別名パッケージだけで移植完了としない。

## 受け入れ条件

- [x] `encoding/htmlro` パッケージが存在する
- [x] 上流 fixture のトークン・属性値・ツリー構造を照合する
- [x] `convert/html` の既存契約を維持した統合と回帰検証を行う
- [x] `moon test --target js`、`--target wasm-gc`、`--target native` が green

## テスト計画

- `moon test --target js`
- `moon test --target wasm-gc`
- `moon test --target native`
- 上流 fixture の HTML を変換する

## リスク

最大の単一ギャップ。1 Issue に収まらない場合は分割する。

## 変更履歴

`CHANGES.md` impact: no

## 注記

上流の行数は 5,278。`convert/reader` の既存ブロックモデルを再利用できるか最初に確認する。

## 2026-11-16: 既存参照復号の限定修正

- `convert/html` が現在対応する7種類の参照を入力から一度だけ復号する。`&amp;lt;` は `&lt;` に留め、繰り返し出現も処理する。タイトル・本文run・画像altを検証し、altの属性処理とrun処理による二重復号も避ける。未知参照はそのまま保持する。
- 完全なHTML5参照集合・一般数値参照・tokenizer/tree parser移植は未完。新規パッケージ追加や記事選択は行っておらず、このissueはopenのまま。

## 関連課題

記事選定は [HTML リーダーモードの記事抽出](../done/20261116-html-reader-extraction.md) で独立して扱う。この記事選定の追加は tokenizer / tree parser 移植完了を意味しない。

## 2026-11-16: 数値文字参照の復号

- 固定上流 `a5e4d7a6b202cfe73de44b0be51f6fb86cd8ee22` の `encoding/htmlro/entity.go` の数値参照契約に合わせ、10進・x/X接頭辞の16進・セミコロン省略を処理する。
- NUL・surrogate・Unicode範囲外は U+FFFD、0x80–0x9F は Windows-1252 対応文字へ置換する。巨大な入力は数値蓄積を上限で停止し、残りの桁を消費するため整数オーバーフローしない。
- 入力を一回だけ読み、復号結果を再解釈しない。タイトル・本文・pre・画像alt・最終BDFテキスト索引を検証する。既存の名前付き参照集合は変更しない。
- この変更は完全な名前付き参照集合やHTML tokenizer/tree parserの移植ではなく、issueはopenを維持する。
- `moon test convert/html --target <js|wasm-gc|native>` は各25/25成功。固定上流の `TestValueDecoding|TestUnescapeString` も成功。全体検証結果はPRに記録する。

## 2026-11-17: 名前付き文字参照

- 固定上流の2231名をハッシュ固定した生成処理で取り込み、Go Authors BSDライセンスを保持した。最長一致、複数scalar、本文のlegacy省略と属性の曖昧な省略拒否を実装。
- 画像altの大小文字と属性文脈を保持し、後続本文へ文脈が漏れないようにした。復号は単一pass、数値参照は変更なし。
- `&nbsp;` を従来のASCII空白ではなく正式な U+00A0 に揃える互換変更を明示し、別名・数値参照との一致を固定した。
- HTML scoped testsはjs/wasm-gc/native各29/29成功。全2231名・未知名・最大長・長い不正名・title/body/altを確認。完全なtokenizer/tree parserは未実装のためopenを維持する。

## 2026-11-17: Value と文脈別復号の基盤

- `encoding/htmlro` に独立した Bytes ベースの `Value` と明示的な文脈を追加。raw/needs_decoding/bytes復号/append/文字列化/比較を提供する。名前付き2231参照と数値参照を `convert/html` から共有パッケージへ移し、generator の出力先・ライセンス・全件テストを追随する。
- CRLF/CR 正規化、文脈別の literal NUL 置換、属性の曖昧なセミコロン省略を single-pass で扱う。`&#13;` が生成した CR や `&amp;lt;` の出力は再処理しない。未知の `&bogus;` も needs_decoding=true になる保守的契約を保持する。
- 固定上流の Comment/Doctype は文字参照を復号するため、その直感と異なる挙動も文書化。一般WHATWG互換の主張ではない。tokenizerが文脈を選ぶ機能、token/属性列挙、tree parserそのものは未実装であり、本issueはopenを維持する。
- 不正UTF-8はraw/decoded bytesでそのまま保持する。MoonBit文字列化はlossyでBOMは保持し、equal(String)はUTF-8 bytes比較とする。upstreamの借用bufferではなくimmutable Bytesを保持し、reader無割当・寿命の同等性は主張しない。
- `convert/html` はCRLF/NULを変更しない references-only APIへ委譲。旧 `b43db35e` から取得した7入力のBDF全体hashと既存title/body/alt/numeric回帰を保持する。
- 固定上流 Value の3ソースをSHA固定したGo実行oracleで203ケースを比較。これは明示flag値の比較であり、Reader/tokenizer/parser全体の比較ではない。
- scoped tests は js/wasm-gc/native 各34/34成功（203 oracleケースと2231名の全件ループを含む）。pristine baselineの変換テストは30/30成功。固定コードHEAD `bd162c338287b30cf62def0c5f5ae5e0b49f95c3` の全repo check/test/buildも3target成功（js 3722/3722、wasm-gc 3637/3637、native 3635/3635）。

## 2026-11-17: Bytes-input pull tokenizer

- 固定上流 reader/scan のBytes入力版を追加。raw/script/RCDATA、tag/属性の先頭重複保持、comment/doctype、CDATA、fragment、token上限、resetとEOF/error契約を移植する。既存Valueを利用し、raw bytesとoffsetを公開する。
- EOF繰返し、`>=`上限とlookahead、部分token後のerrorなど固定実装の挙動を明記。上流コメントと実装の差を隠さない。stream I/O・借用buffer寿命・tree construction・convert/html切替は対象外。本issueはtree parser未実装のためopen維持。
- SHA固定の上流Go Reader実行oracleは529ケース・910フェーズ・4248 Next callsを比較。upstream tokentestsの全入力、CDATA両値、raw/script/fragment、malformed/不正UTF-8/NUL/重複属性、上限境界、resetとEOF繰返しを含む。scoped js/wasm-gc/nativeは各565/565成功。固定コードHEAD `81e2c25ba955c911e5b153c1b18195de50bd29c9` で全repo check/test/buildも3target成功（js 4253/4253、wasm-gc 4168/4168、native 4166/4166）。独立レビューは同HEADを対象とする。

## 2026-11-17: UTF-8 Bytes-input tree parser

- 固定上流 parse/node/foreign/doctype/const と x/net atom表を基にdocument/fragment構築を追加。adoption agency、table foster parenting、foreign namespace、template、noscript、doctype quirks、MaxDepth/token上限を含む。convert/htmlは切り替えない。
- Nodeはopaque handleで外部からリンク/属性配列を変更できず、getterはコピーを返す。Eqはidentity。fragment context/祖先を変更せず、エラー時はpartial treeを返さない。
- Go stringの不正UTF-8保持とMoonBit Stringの境界を明記し、tree APIではInvalidUtf8を返す。Reader/ValueのBytes lossless契約は維持。Unicode lower/simple-foldとGo byte lex比較を固定データで再現する。
- upstream html5lib/Go fixture全体と追加境界を独立Go oracleで比較。既知の6 parse blacklistを明示し、不正UTF-8契約差も別分類してGo結果を保存。stream I/O・converter統合・任意入力の完全parityは主張せず、本issueはopen維持。
- Go oracleは2,841ケース、既知skip 6、不正UTF-8別契約90を明示。生成Moon tests 2,835と既存tokenizer/Value/converter/APIを含めscoped 3target各3,405/3,405成功。Nodeは公開interfaceでopaque型となり、外部からattrsへ触るnegative compile検証も意図通り拒否された。独立レビュー指摘を受け短token多数時の二次String copyを上流同様byte bufferへ修正し、20,000短token回帰を追加。固定コード `3ef9eaac30a1054b49710708499de6f4db575648` の全repo check/test/buildは3target成功（js 7,093/7,093、wasm-gc 7,008/7,008、native 7,006/7,006）。独立レビューも修正HEADを対象とする。


## 2026-11-17: 完了判定の整理

PR #85、#86、#87 は main に統合済み。最終確認 main は
`f91711e3945883135fe357aab9e42794f1e09180`。上記の各時点の「open維持」は
当時の進捗記録であり、本節の完了判定が最新状態となる。

- 独立した `encoding/htmlro` パッケージを提供する。
- 固定上流の Value 203 ケース、Reader 529 ケース、tree oracle 2,841 ケースを
  照合した。既知 skip 6 と不正 UTF-8 の別契約 90 を隠さず記録している。
- `convert/html` は `@htmlro.unescape_string` を利用する。共有参照復号の統合と、
  変更前から採取した BDF 7 hash・既存変換回帰によって既存契約を確認した。
- 統合済みコードを含む全 repository の check/test/build は JS 7,194、
  wasm-gc 7,109、native 7,107 テストすべて成功。最終 main の tree は
  この検証済み PNG HEAD と完全一致し、独立レビューで証跡も再確認した。

受け入れ条件の「統合」は上記の共有復号と回帰で満たす。既存 converter の
独自タグ走査・属性解析・ブロック構築を Reader/Node へ全面置換したわけではない。
上流全 tree fixture を converter へ通したという主張でもない。
stream I/O、任意入力の完全 parity、converter の全面置換は、この完了判定に
新しい必須条件として追加しない。必要になれば既存出力への影響と受け入れ条件を
定めた別課題で扱う。既知の API 制限は `encoding/htmlro/README.md`、
`TOKENIZER.md`、`TREE.md` に引き続き記録する。
