# 固定 conformance 参照に対する core の 13 差分を分類・判断する

Status: open
Model: unknown
Created: 2026-11-18
Updated: 2026-11-18
Branch: research/20261118-core-reference-conformance-differences

## 概要

固定 Go 参照の合成 248 ケースと MoonBit reader の 13 差分について、仕様・安全性・互換性を分けて対応方針を決める。
上流に無条件追随したり、期待値や入力検査を弱めて一致件数を増やしたりしない。

## 背景

[conformance と fixture の移植](../done/20261109-conformance-fixture.md)で、固定上流 `a5e4d7a6b202cfe73de44b0be51f6fb86cd8ee22` の入力・期待値をそのまま出力できるようになった。
MoonBit 観測結果は別レポートに保持し、235 一致・13 差を確認した。
これは suite 出力・demo 構築の未実装ではなく、既存 core の互換性判断を要する別の責務である。

## 問題

詳細は [分類資料](../../compat/conformance/differences.md)と再現コマンドの `observations.json` にある。

- Manifest の型・省略値に関する 6 件: `json/null-part`、`json/opset-1`、`json/part-name-uppercase`、`json/short-run`、`json/version-not-integer`、`json/whitespace`。
  `opset-1` と `whitespace` は `parts` 省略が最初の失敗理由であり、opset 1 や空白を拒否した証拠ではない。
  `short-run` と uppercase hash は複合条件を含む。
  `version-not-integer` は字句 `1.0` を Go の int デコーダーが拒否し、MoonBit が数値 1 として受理する差である。数学的非整数 1.5 の受理を意味しない。
- Object の 1 件: `object/trailing-bytes`。Go は有界 opstream 後の余剰バイトを無視し、MoonBit は拒否する。
- Part の検証段階 6 件: `part/negative-size`、`part/range-negative-length`、`part/range-negative-offset`、`part/range-offset-overflows`、`part/range-past-the-end`、`part/unknown-encoding`。
  Go の open 成功・part read 失敗に対して MoonBit は open 時点で拒否する。Int32 上限も含み、単なるタイミング差として一括しない。

暗号化 outer を unencrypted 専用 API に渡していた初期観測器の 1 差は、既存 encrypted API の適切な使用で解消したため、この 13 件に含めない。

## 目標

各差について規範仕様、実装制約、安全性を根拠に、実装修正または明示的な非互換維持を決定する。

## 対象外

期待値の自動上書き、無条件な Go 追随、入力検査の包括的緩和、fixture の PNG 圧縮バイト一致、他言語実装全体の適合性保証。

## 提案する方針

合成入力を最小化して独立要因を分ける。
仕様判断が必要な箇所を先に整理し、変更する場合だけ影響範囲を限定した core 修正と負例回帰を追加する。
参照 suite は不変に保ち、意図的な差は別の比較方針として文書化する。

## 受け入れ条件

- [ ] 13 件すべてについて最小入力・失敗段階・仕様または互換性の判断根拠が記録される
- [ ] 修正対象と意図的に維持する差が明示され、固定参照を改変せず再比較できる
- [ ] 実装変更がある場合、関連 core の正例・負例と 3 target 回帰が成功する

## テスト計画

- `moon build compat/conformance --target js`
- `node compat/conformance/run.mjs NEW_OUTPUT_DIRECTORY`
- 参照 249 artifact の SHA 不変と全 248 観測を確認する
- core を変更した場合は JS / wasm-gc / native の関連 tests と full regression を実行する

## リスク

早期拒否の解除は不正入力への安全性を変え得る。
受理範囲、エラー段階、Int32 制約をそれぞれ評価し、差があることだけを修正理由にしない。

## 変更履歴

`CHANGES.md` impact: conditional。reader の受理範囲または公開エラー契約を変更した場合は記録する。

## 注記

初回観測器 runtime は `54373f625961b492324f30b36a5def6f11d11e65`。
現時点で共有 core は変更していない。
