# conformance と fixture の移植

Status: done
Model: unknown
Created: 2026-11-09
Updated: 2026-11-18
Branch: feat/20261118-conformance-fixture

## 概要

上流 `conformance`（657 行）と `fixture`（416 行）を移植する。

## 背景

`conformance` は BDF v1 の機械可読な適合性スイートを書き出す。`fixture` はテストとデモ用のサンプル文書を組み立てる。

## 問題

適合性スイートの出力とサンプル文書のビルダーが無い。

## 目標

`conformance` が `suite.json` と `inputs/` を書き出し、`fixture` がサンプル文書を組み立てる。

## 対象外

他実装の適合性実行。

## 提案する方針

`conformance` は `core` の読み取り API を使ってケースを生成する。`fixture` は `core` と `convert/parquet` を使ってサンプルを組み立てる。

## 受け入れ条件

- [x] `conformance` が `suite.json` を書き出す
- [x] `fixture` がサンプル文書を返す
- [x] `moon test --target js`、`--target wasm-gc`、`--target native` が green

## テスト計画

- `moon test --target js`
- `moon test --target wasm-gc`
- `moon test --target native`
- `suite.json` の構造を検証する

## リスク

`fixture` はフォントを embed する。MoonBit の embed 相当の扱いを決める必要がある。

## 変更履歴

`CHANGES.md` impact: yes。参照 suite API・明示 I/O adapter・demo builder の追加を記録した。

## 注記

上流の行数は `conformance` 657 と `fixture` 416 の合計 1,073。
- 2026-11-18: Original output/demo/three-target tests verified. Reference differences are retained separately.


## 実装・検証結果（2026-11-18）

- 固定 MoonBit runtime: `54373f625961b492324f30b36a5def6f11d11e65`。
  Node adapter の FIFO 待機対策と負例追補は `e8a6f1c82310ecf08ffcb599f492c685d481ac50`。MoonBit runtime・埋込参照・fixture は前者と同一。
- `build_reference()`、typed Suite/Case/Expect、`observe()`、`compare()`、明示 callback による `write_to` / `read_from` を追加した。
  Node adapter が新規 directory に `suite.json` と `inputs/` を実出力し、公開 reader API から再読込、249 artifact 全サイズ・SHA 一致を確認した。
- 固定上流 `a5e4d7a6b202cfe73de44b0be51f6fb86cd8ee22` の Go Build が生成した 248 synthetic cases の入力・期待値を保持する。
  現 reader の 235 一致・13 差は別レポートであり、期待値を変更していない。
- `fixture.demo()` が Document、`demo_bytes()` が single-file Bytes を返す。
  3 views（slides 3 pages / flow 2 pages / sheet 26 columns × 200 rows、2 tiles）、画像、ライセンス全文付き DejaVu subset fonts、Parquet table、text indexes を構築する。
  独立 Go 比較で 19 parts 中 14 decoded bytes が同一、PNG は 64 × 64 RGBA 全画素同一。
  残り 4 objects は画像 hash と参照子 hash の伝播だけで、対応 hash 置換後は全 bytes 同一。
  manifest も storage と対応 hash 以外（title/date scalar を含む）は同一。
- 全体 `moon check` / `moon test` / `moon build` を JS / wasm-gc / native の計 9 コマンドで実行し全て成功。
  tests は JS **7,271 / 7,271**、wasm-gc **7,183 / 7,183**、native **7,181 / 7,181**。
  focused は conformance 5（内部で全 248 観測）＋fixture 4、各 3 target。
- Node filesystem 2 tests は実 disk roundtrip、overwrite/traversal/symlink/size/type 拒否、callback error 伝播に加え、実 FIFO を timeout 付き子 process で拒否する回帰を含み成功。
- 独立 source review は `54373f62` と FIFO 修正 `e8a6f1c8` を APPROVE、残る阻害指摘なし。独立受入は実出力・参照・fixture の比較を再実行した。
- [再現手順](../../compat/conformance/README.md)、[公開 API の境界](../../conformance/README.md)、[fixture](../../fixture/README.md)を追加した。

原受入の suite 出力・文書返却・3 target tests を満たしたため完了とする。
元の対象外である他実装全体への適合性保証は主張しない。
既存 core の 13 差は [独立した互換性判断課題](../open/20261118-core-reference-conformance-differences.md)で継続し、検査を弱めたり全 248 一致と表示したりしない。
上流の任意 testdata directory 自動走査は移植せず、呼出側が明示期待値を指定する `with_case` として境界を分離した。
全 demo container bytes の Go 一致、公開デプロイ・npm リリースは受入に含めない。
