# 固定 conformance 参照に対する core の 13 差分を分類・判断する

Status: done
Model: unknown
Created: 2026-11-18
Updated: 2026-11-18
Branch: research/20261118-core-reference-conformance-differences

## 概要

固定 Go 参照の合成 248 ケースと MoonBit reader の 13 差分について、仕様・安全性・互換性を分けて対応方針を決める。
上流に無条件追随したり、期待値や入力検査を弱めて一致件数を増やしたりしない。

## 背景

[conformance と fixture の移植](20261109-conformance-fixture.md)で、固定上流 `a5e4d7a6b202cfe73de44b0be51f6fb86cd8ee22` の入力・期待値をそのまま出力できるようになった。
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

- [x] 13 件すべてについて最小入力・失敗段階・仕様または互換性の判断根拠が記録される
- [x] 修正対象と意図的に維持する差が明示され、固定参照を改変せず再比較できる
- [x] 実装変更がある場合、関連 core の正例・負例と 3 target 回帰が成功する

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
- 2026-11-18: All thirteen original differences minimized and classified; current policies retained without changing core acceptance or reference expectations.


## 調査結果（2026-11-18）

- 実装・policy 回帰固定: `9ed69bc164110a042830a82fd32308e7b25c3c13`。
  独立 Go oracle と比較 CLI/negative の追補: `22a4d80039f92fc3f0c4aec3c5d611cfe422c245`。
- [最小対照と13件の判断表](../../compat/conformance/minimal/README.md)を作成した。
  元の複合入力を 42 個の自作最小例に分解し、manifest parse / open / part read / object decode を分けて記録した。
- **原13件は全て現在の受理・拒否を維持する。**
  小文字 hash と数値範囲の明示規定、省略値・全 buffer 消費の API policy、Int32 実装上限、検証段階の選択を区別した。
  spec に明示されていない拒否を MUST と表現せず、`1.0` / `1e0` は数値 1 として受理する現在の契約を維持する。
- 負の `size` は encoding 別に確認した。
  Go identity は size を検査せず read 成功、Go deflate は open 成功・read 失敗。MoonBit は双方を manifest parse 時点で拒否する。
  valid empty raw DEFLATE `03 00` の size 0 / −1 対照で、壊れた圧縮 bytes との混同を避けた。
- 独立した固定 Go Observe 実行で全 42 入力の hash を照合し、**17 一致・25 差**を公開 `oracle.json` と比較レポートに保持した。
  これは原 248 ケースの代替ではなく、policy tests の成功とも区別する。
- 原 248 入力・期待値は一切変更せず、実 disk 出力の 249 artifact 全 SHA 一致、元の **235 一致・13 差**を再確認した。
- `moon test core --target js/wasm-gc/native` は各 **156 / 156 PASS**（新42回帰を含む）。
  `moon test conformance --target js/wasm-gc/native` は各 **5 / 5 PASS**（内部で原248全観測）。
  JS bridge build と比較 CLI の実行、hash/coverage/path/overwrite 負例テストも成功した。
- 独立 source review は `9ed69bc1` と `22a4d800` を APPROVE。独立動的受入も 42 最小例・原 249 artifacts・公開 Go oracle の一致を確認した。
- 本番 core runtime と受理範囲は変更していない。
  全 repo aggregate / deploy / publish を今回再実行したとの主張はしない。関連3targetと参照不変を受入とした。

元の3条件である最小入力・方針・再比較/関連回帰が揃ったため、**調査 issue として完了**する。
13 差が修正されて消えた、全 reader が互換になった、という意味ではない。

### 原13件外の追加論点（未決・確定バグではない）

未参照の未知 `t` と identity は双方で open/read 成功し、未知 type 自体での拒否ではない。
未知 `t` と unsupported encoding の組合せでは Go が open 成功/read 失敗、MoonBit が encoding を先に検証して open 失敗となる。
これは type と encoding の forward-compatibility の交点であり、未知 type の規定だけから未知 encoding も無条件に受理すべきとは断定しない。
現在の API・遅延 read・allocation 境界を変える必要があると決まった際に、本節と最小 `part-unknown-kind-encoding` を根拠に別途設計する。
必須修正が確認されたわけではないため形式的な新 issue は作らず、本節を追跡資料として残す。

`CHANGES.md` impact は今回 no。受理範囲・公開 reader 契約を変更せず、調査資料と tests のみ追加した。
