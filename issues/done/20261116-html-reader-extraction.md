# HTML リーダーモードの記事抽出

Status: done
Model: unknown
Created: 2026-11-16
Updated: 2026-11-16
Branch: feat/html-reader-extraction

## 概要

HTML 変換で本文記事を抽出し、全体保持も選択できるようにする。

## 背景

登録時には `encoding/htmlro` を Readability 相当と記載したが、同パッケージは
HTML tokenizer/parser であり、本文抽出は `converter/html` が担う。
この issue の利用者向け目標は本文抽出であり、同名パッケージを作ることではない。

## 問題

`convert/html` はナビゲーションやサイドバーも本文として出力する。

## 目標

既存 `convert/reader` モデルを維持して記事本文を選択する。

## 対象外

HTML5 tree construction と Readability の完全互換、CSS レイアウト、数式の正規化。
`encoding/htmlro` tokenizer/parser 自体の全面移植は今回の記事抽出とは区別する。

## 提案する方針

上流 `converter/html` の auto/article/none の選択・フォールバック契約に合わせ、
保守的な記事候補スコアリングを導入する。既存の章単位 reader API は全体を保持する。

## 受け入れ条件

- [x] HTML convert が auto/article/none を提供し、無効値を拒否する。
- [x] 上流 article.html と math.html の記事本文・MathMLを保持し、周辺ナビゲーションを除く。
- [x] 短文・リンク集・候補なしの場合は全体を保持し、明示的な全体保持もできる。
- [x] Unicode、raw text、深さ制限、省略された閉じタグの回帰テストが通る。
- [x] js / wasm-gc / native の retained テストが green。

## テスト計画

- `moon test convert/html --target <js|wasm-gc|native>`
- `node compat/retained-test.mjs`

## リスク

heuristic の誤抽出で本文が消える可能性がある。迷う入力は全体保持に倒し、
Readability や完全な HTML5 parser と同一とは表示しない。

## 変更履歴

`CHANGES.md` impact: yes

## 2026-11-16 上流の責務の訂正と記事抽出

固定 upstream `a5e4d7a6b202cfe73de44b0be51f6fb86cd8ee22` の
`encoding/htmlro/README.md` を確認したところ、上記の説明には誤りがあった。
`encoding/htmlro` は HTML の read-only tokenizer と HTML5 tree parser であり、
記事スコアリングや ReaderBlock を返すパッケージではない。
記事抽出は `converter/html/html.go` が `go-readability/v2` を呼び出す処理である。
したがって、同名の薄いラッパーを作ることを移植の完了条件にはしない。

今回の実装は `convert/html.convert` に `extract="auto" | "article" | "none"`
を追加する。`auto` は長文の段落とリンク密度から記事候補を選び、記事の外の
ナビゲーションやサイドバー、記事内の不要領域を除く。短文や確信の低い入力は
全体を保持する。`article` で候補がない場合は警告して全体を保持する。
`HtmlResult.extracted` は選択が行われたかを示す。
既存の `reader_document` は全体保持のままで、章単位の呼び出しを壊さない。

上流 article fixture と math fixture の本文・MathML保持、auto/none、短文、
無効 mode、script/comment内の偽記事、quoted `>`、Unicode、リンク集、
省略された段落終了、深さ制限、記事内の高スコア部分に関する回帰を追加した。
HTML5 tree construction 全体、Readabilityの完全互換、数学表現の正規化は
今回の実装ではない。完全な上流 parser 移植を完了したとは主張しない。


## 検証結果

コード固定 `0baa8ce` で retained の js 3503、wasm-gc 3418、native 3416 件が
すべて成功し、3 ターゲットの check/build も成功した。
独立 snapshot の JS 23 件も成功し、引用なし属性・全 HTML 空白・値内の偽属性・
空の重複属性を含む再レビューで阻害事項は残らなかった。
main #51 統合後の固定 `9c88646` でも retained の js 3505、wasm-gc 3420、native 3418 件がすべて成功し、3 ターゲットの check/build も成功した。
[PR #53](https://github.com/f4ah6o/bdf.mbt/pull/53) は `acb8ffd0a113901890e5c6a359dbce13e1e7103f` として main に統合済み。

## 関連課題

[encoding/htmlro tokenizer / tree parser](../open/20261109-encoding-htmlro.md) は別責務として未完のまま維持する。main の参照一回復号修正も保持する。

## 注記
- 2026-11-16: PR #53 を main にマージ済み。3 ターゲット検証と独立レビューを通過。tokenizer/parser は別の open 課題として維持。
