# パリティ: Markdown のリーダー規則とリソース解決

Status: open
Model: deepseek-v4-1-flash-1017
Created: 2026-11-09
Updated: 2026-11-18
Branch: fix/20261118-markdown-cjk-integration

## 概要

Markdown の行ボックス、見出し、表の規則と、`base`、`remote`、`private` のリソース解決を上流に合わせる。

## 背景

`docs/parity.md` は Markdown のページ高さとフォント数の差、wordproc リーダー規則、リソース解決を挙げている。

## 問題

Markdown の 6 ケースが diff のまま。

## 目標

Markdown の 6 ケースが pass する。

## 対象外

数式組版（`image/formula` の Issue）。

## 提案する方針

上流の wordproc リーダー規則を移植する。`base`、`remote`、`private` のリソース解決を共有 fontset に接続する。

## 受け入れ条件

- [ ] 行ボックス、見出し、表の規則が一致する
- [ ] リソース解決が上流と一致する
- [ ] Markdown の 6 ケースが pass する

## テスト計画

- `node compat/parity/verify.mjs --strict`
- `moon test --target js`
- `moon test --target wasm-gc`

## リスク

リソース解決はネットワークに依存する。テストではローカル fixture に限定する。

## 変更履歴

`CHANGES.md` impact: yes（文字コードの読み取り動作が変わる）

## 注記

`docs/parity.md` の Next gates 4 番目に対応する。

## 2026-11-16 の進捗

- 上流の Markdown 入力と同じ順序で UTF-8、Shift_JIS、EUC-JP、Windows-1252 を判定する。先頭の UTF-8 BOM は非 UTF-8 データでも除き、候補が複数成立する場合は上流の優先順位を使う。既存 CSV の Go 互換デコーダを再利用した。
- `moon test convert/markdown` は native、js、wasm-gc の各ターゲットで 27/27 成功。`node compat/converter/phase11-markdown-test.mjs` は上流と移植版の文字索引を Shift_JIS、EUC-JP、Windows-1252、曖昧な入力、BOM、UTF-8 の置換文字で比較して成功した。
- `node compat/parity/verify.mjs --format=markdown` は 0 pass / 6 diff / 0 error のまま。行レイアウトやリソース解決はこの変更の対象外であり、受け入れ条件は未達のため Issue を open に維持する。

## 2026-11-17 CJK source soft breaks

- 固定上流 `a5e4d7a` の `wordproc/html.go` と `fontdb.IsCJK` に合わせ、source-only soft break の前後が東アジア文字なら余計な空白を挿入しない。inline走査後に判定し、装飾・リンク境界も越えて扱う。フォント・レイアウト・HTML converter・Markdown export は変更しない。
- 明示空白とHardBreak nodeは従来処理を保持する。元のblock readerが行末空白を除去するため、行末空白を持つ境界は従来の1空白として保持する。
- 既存parserは補助面文字を落とし、2空白hardbreakや行末空白のないcode-span改行も上流と異なる。これらはbase `7c702731` の実Workerと比較して既存差として確認し、今回の修正で解決したとは扱わない。CJK補助面判定そのものは直接ASTテストで検証する。
- 対象テストはjs/wasm-gc/native各33/33成功。実Workerの21例は16例が上流の抽出テキストと一致、残る5例は上記既存差の保持を確認。固定6fixture比較は上流digest不変、0 pass / 6 diff / 0 errorのままであり、diff件数減少や全体互換の達成とは扱わない。本issueはopenを維持する。

- 独立レビューで、inline code内の行末空白＋source改行は従来と変わることを確認した。`日本 \n語` と `abc \ndef` は従来の文字連結から1空白を残す上流一致の出力になる。この2件を回帰として追加し、code全般の従来維持という説明を限定した。

## 2026-11-18 main統合候補の再検証

- 旧PR head `f1539c90` と固定main `9be8469b` を別worktreeで統合し、検証対象を `1fa1da78` に固定した。競合はCHANGESのみで両追記を保持し、元worktreeは変更していない。
- standard coreを使う現在のSDKで `moon test convert/markdown --target js`、`wasm-gc`、`native` が各33/33 PASS。browser/native_converter_workerのJS buildも成功した。全repoテスト成功の主張ではない。
- 独立した実Worker比較は21例で終了コード0。16例の上流テキスト完全一致と5例の明示した既存差保持を確認した。5例をparity成功には含めない。
- 独立したMarkdown6fixture比較はbaseline modeで終了コード0だが、結果は0 PASS / 6 DIFF / 0 ERROR。旧検証の各case record（生成BDF、digest、差分数を含む）は6件すべて完全一致し、reportのgeneratedAtだけが変わった。比較器・閾値・fixture・goldenは変更していない。
- 固定候補の独立差分レビューはAPPROVE。layout、font、canvasの変更はこの統合に含めない。元の3受け入れ条件は未達のままなので本issueはopenを維持する。公開push、mainへのmerge、npm公開、deployはこの検証に含まない。

## 2026-11-18 explicit hard-break scoped correction

- 新規の2space hard breakはbacktickも`<`も含まない通常段落に限定。独自HTML scannerは採用しない。いずれかを含む段落はraw前行のspace/tab末尾なら1space、それ以外はnewlineという旧joinを厳密維持（CRLFも旧挙動）。HTML互換性向上・補助Unicode解決は主張しない。
- task marker直後のpadding境界修正は維持。angle/HTMLの既存差は固定base `287ae8b5` との比較に分離し、upstream parity成功には加算しない。親issueはopenのまま。

- math/SVG前処理で`<`やbacktickがplaceholderへ置換される場合も旧joinを保護するため、それらplaceholderを含む段落も保守経路に限定。通常8ケースのupstream比較とは別に、math/SVGを含む11ケースで旧Workerのtext/line grouping維持を検証する。

## PR #108 の保守的な部分対応範囲

- source-only CJK soft break と限定的な two-space hard break を検証する。Issue は open を維持し、全体パリティの完了とはしない。
- `](` を含む段落に `*`、`_`、`~` のいずれかがある場合、または destination が複数行・未閉鎖の場合は、段落全体を旧 parser と旧 join に戻す。URL 内の underscore や escape 済み marker も保守的に対象外。
- destination が単一行の単純な multiline link label、plain/CJK、LF/CRLF の単純な hard break は対象に残す。
- `*[x*](u  \nZ)`、`~~[x](u  \nY~~)` などの literal destination-shaped text の hard break は未対応。曖昧な段落内の別の hard break も旧挙動となる。
- 独立レビューで不安定だった speculative metadata ownership 実装は除去する。task 判定は、通常・HTML・入れ子 list 由来を問わず list が実際に選ぶ最初の paragraph と同一にする。
- 今後は未対応 inline 構文の仕様を整理し、段落の一部だけを変更して他部分を壊さない parser 設計・上流比較を別途行う。

- 入れ子 list から親 list に平坦化され得る継続 paragraph も、生成時から旧 join・旧 parser を使用する。この範囲の新しい two-space break は未対応として残す。

- footnote 書換で消える marker / destination の元行情報も保護する。marker を含む書換対象 footnote は、同じ段落の別行のリンクを含め旧 join を維持し、リンクがない場合も保守的に対象外とする。CRLF 行末の空白前に奇数個の backslash がある既存 hard break は、backslash を可視化せず維持する。
