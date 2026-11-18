# BDF 読み取り専用 CLI の linear wasm 実装

Status: done
Model: unknown
Created: 2026-11-17
Updated: 2026-11-17
Branch: feat/20261117-bdf-cli-readonly-wasm

## 概要

単一BDFを読み取り、manifestまたはview/part一覧をstdoutへ出す最小CLIを実装する。

## 背景

[moonx調査](../../docs/research/bdf-cli-moonx-20261117.md) で既存core APIが
target宣言の調整後にlinear wasmで実行できた。製品CLIと配布は未実装。

## 問題

ブラウザや独自ホストコードなしでBDF内容を確認する入口がない。
現target宣言とmoonxが要求するlinear wasmも整合していない。

## 目標

help/version、manifest、lsを持つ読み取り専用executableと検証を追加する。

## 対象外

生成・書込・split/join、全形式変換、印刷、署名、鍵管理、パッケージ公開。
npm/既存APIの破壊的変更。

## 提案する方針

cmd/bdfの依存をcore・既存fs/envへ限定し、到達するpackageだけlinear wasm対応を検証する。
manifestはcore.open_singleで検証後JSONをstdoutへ出す。
lsはmanifest順でview ID・型とpart hash・型を表示し、版付き出力仕様を固定する。
usageはexit 2、読取・形式エラーはstderrとexit 1、成功は0とする。
読取上限を設けて過大入力を拒否する。出力ファイル引数は受け付けない。

## 受け入れ条件

- [x] 固定toolchainでlinear wasm build/run、既存3target回帰が成功する。
- [x] help/version/manifest/ls、stdoutとstderr、終了コードがテストされる。
- [x] 非ASCIIパス、不存在、空・不正BDF、過大入力、読取権限拒否を確認する。
- [x] 入力・既存ファイルを変更せず、ネットワーク不要で動作する。
- [x] 未公開coordinateを実行可能と記載せず、Mooncakes公開は別承認の工程に残す。

## テスト計画

合成BDFを使い、manifest JSONをcore APIと比較、lsの順序と件数を固定する。
moonrunのread-only policyで実行し、書込許可なしで成功させる。
入力前後のハッシュと、既存targetのcheck/test/buildを確認する。

## リスク

moduleのwasm対応宣言だけでは全package対応にならない。
調査機の欠けたcore bundleは隔離コピーで補ったため、標準配布toolchainでも再現確認が必要。

## 変更履歴

`CHANGES.md` impact: yes

項目案：単一BDFのmanifestとview/part一覧を確認できる読み取り専用CLIを追加する。

## 注記

- 2026-11-17: 調査結果から分割。CSV書込は原子的な上書き防止を別途設計する。
- 2026-11-17: 統合済み実装と明示された受け入れ条件を照合した。
- 2026-11-17: 固定 main で受け入れ回帰を再実行し、統合証跡を確認した。
- 2026-11-17: 本件の実装・受け入れ検証・独立確認・統合を完了。証跡と対象外の残件は末尾に記録した。

## 実装進捗（2026-11-17）

`cmd/bdf` に読み取り専用実装を追加。16 MiB+1固定buffer、open/read全体2秒deadline、opened-handle種類確認を使用する。
通常FIFOとsymlink FIFOのtimeout終了を確認する。入力上限はparser展開メモリ/CPU上限ではない。
[CLI手順と制約](../../docs/cli.md)に固定experimental bundleの隔離再現と未対応環境エラーを記録する。
製品の公開・配布は未実施。ソース実装の統合・独立確認と最終検証は末尾に記録する。

検証: 新規隔離core copyのwasm bundle 132 tasks、CLI buildとunit2/2、subprocess24/24成功。
既存js3620/wasm-gc3535/native3533テストおよび各check/build成功。
既定bundle不足と誤ったcore source指定は明示失敗。公開は引き続き対象外。

## 2026-11-17 受け入れ確認

- [PR #64](https://github.com/f4ah6o/bdf.mbt/pull/64) は `99ef6ecf9af4aa992a13362530b8dc74fd719171` で main に統合済み。実装 head は `cddf69831b2c0f158b9b87f87af72881dd96fead`。
- main `b43db35e06989355267bac8b6941580f10705077` で、実装者とは別の受け入れ担当が `cmd/bdf` の引数、入出力、opened-handle 種別検査、16 MiB+1 上限、open/read timeout、失敗時終了、版付き JSON とテストハーネスを照合した。本件の読み取り専用契約に阻害事項を確認しなかった。
- 固定 Moon 0.1.20261104 と対応する既存の隔離 core 0.10.20+65efd5b93 bundle を使用し、`python3 tests/cli/build.py`、`moon test cmd/bdf --target wasm` 2/2、`python3 tests/cli/readonly.py` 24/24 が成功。日本語・空白パス、標準出力/エラー、終了コード、ファイル不変、上限境界、permission/policy、通常・symlink FIFO の timeout を再確認した。
- グローバル core は変更していない。既定の bundle 不足は docs/cli.md の既知制約のままであり、一般配布環境や registry coordinate の検証成功とはしない。[moonx調査](20261113-bdf-cli-moonx.md) は調査として完了。公開・配布の成功は主張せず、公開後の検証項目は [研究報告](../../docs/research/bdf-cli-moonx-20261117.md) の「配布契約と未実施事項」で追跡する。
- CHANGES.md の experimental source-only linear-wasm CLI 項目を確認。本変更は完了証跡と状態整理のみ。入力上限は parser 展開のメモリ/CPU制限ではなく、sync parsing は timeout 範囲外という既存の制限も維持する。

- 追加の全体回帰: 同じ固定 main の `moon check` / `moon test` / `moon build` は js、wasm-gc、native すべて成功。テストは js 3717/3717、wasm-gc 3632/3632、native 3630/3630。既知警告は残る。対応する core source の隔離コピーで各 target を bundle し、グローバル toolchain は変更していない。ブラウザー・全 actrun gate・配布/公開はこの再確認に含めない。
