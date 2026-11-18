# サイトのベンチマーク節に bdf.mbt の実測（native の RSS/CPU・wasm-gc 変換時間）を追加する

Status: open
Model: SWE-2 Max
Created: 2026-11-18
Updated: 2026-11-18
Branch: feat/20261118-site-benchmark-bdfmbt

## 概要

トップページの「文書変換が速く、メモリと電力も少なく」節（`site/home.mjs`）で、bdf.mbt 側の実測を充実させる。native バイナリの新規プロセス max RSS・CPU 時間・経過時間、ブラウザ内 wasm-gc の Office 変換時間、合成大容量入力、上流式ハイライトを追加し、macOS 向けの電力計測の仕組みを作る。

## 背景

- 上流 [shibukawa/bdf](https://github.com/shibukawa/bdf) のサイトは、`tools/benchmark-memory.py`（`/usr/bin/time -l` で新規プロセスの最大 RSS・real/user/sys を計測）と `tools/benchmark-power.py`（idle/work 相の powermetrics 積分で文書あたり推定 SoC エネルギー）の結果を `docs/benchmarks/latest.json` にまとめ、トップページに LibreOffice + Poppler 対 BDF Go の棒グラフと「主な結果」ハイライトを出している。
- bdf.mbt は `site/benchmark-upstream.mjs` で上流の JSON を取り、`site/benchmark.mjs` が Chromium タブ内で計測した `site/benchmarks/bdfmbt.json` を追記する構成。
- `moon.mod` は `+js+wasm-gc+native+wasm` を対象とし、`convert/all` も `+js+wasm-gc+native` に対応する。`cmd/bdf` は wasm の読取専用 CLI で、変換バイナリはまだ無い。
- 関連 issue: `issues/open/20261113-upstream-performance-comparison.md`（配信サイズ・初回ロードなどを含む広い比較。本件はそのうち実行時コストの一部分を先に仕上げるもの）。

## 問題

bdf.mbt の行は時間グラフの `basic.docx`・`basic.pptx`・`basic.xlsx` の 3 件・JS のみで、`wasm` は未測定（JSON 上 `null`）。`many-sheets.xlsx`・`many-slides.pptx` の 2 件は上流の棒だけが出る。メモリとエネルギーのカードは上流 2 系列のみで、「メモリと電力も少なく」という主張を bdf.mbt 自身の数値で裏付けられていない。上流にある「主な結果」ハイライトも移植されていない。

## 目標

- メモリと CPU 時間のグラフに、上流と同じ測定法（新規プロセス・`/usr/bin/time`）で取った `bdf.mbt（native）` の行が出る。
- 時間グラフに `bdf.mbt（wasm-gc）` 行が入り、5 件すべての入力に bdf.mbt の棒が出る。
- 上流と同じ形式のハイライトチップが、測定データから自動計算で表示される。
- `site/benchmark-power.mjs` が macOS（powermetrics）での計測と `bdfmbt-power.json` 出力を備え、データが存在するときだけエネルギーカードに bdf.mbt 行が出る。

## 対象外

- Linux 環境での実電力計測（powermetrics 不在、RAPL `energy_uj` 読み取り不可、`perf_event_paranoid=4`）。実計測は Mac で後日行う。
- ブラウザ外ラスタライザによるサムネイル生成。上流の「変換＋サムネイル作成」に相当する指標は取らず、bdf.mbt 側は変換のみと明記する。
- 配信サイズ・初回ロード量の比較（`issues/open/20261113-upstream-performance-comparison.md` の範囲に残す）。
- 上流の LibreOffice・BDF Go の再計測、ならびに `20261113-` issue の完了。
- ブラウザ内 `performance.measureMemory()` の採用。Chromium 限定の GC ヒープ指標で RSS と同列にできないため。

## 提案する方針

1. `cmd/bdfbench/`（pkgtype executable、`supported_targets = "native"`）を新設し、`bdfbench convert <input> <out.bdf>` が `f4ah6o/bdf/convert/all` の変換を実行して BDF を書き出す。失敗は非 0 終了、警告は stderr。
2. `site/benchmark-process.mjs` を新設（上流 `benchmark-memory.py` の移植、`benchmark.mjs` から呼ぶヘルパ）。`moon build --target native --release` したバイナリを `/usr/bin/time` 経由で入力ごとに 5 ラウンド起動し、Linux `-v`（`Maximum resident set size (kbytes)` など）と macOS `-l`（`maximum resident set size`、`real/user/sys`）の両形式をパースする。中央値を返し、`benchmark.mjs` が `bdfmbt.json` の `office[].native = {elapsed_seconds, cpu_seconds, max_rss_bytes}` に記録。環境情報とバイナリの SHA-256・バイト数も保存する。
3. `site/benchmark-fixtures.mjs` を新設し、`node:zlib` と手組み ZIP で `site/benchmarks/fixtures/many-sheets.xlsx`（4 シート × 3,000 行）と `many-slides.pptx`（100 スライド）を生成。生成物は `.gitignore` に入れ、上流の実ファイルが Git に無いため同構成の別物であることを注記する。`benchmark.mjs` の入力を 5 件に拡張し、wasm-gc の変換時間も測る（`wasm.convertAny` = `bdf_wasm_convert`）。
4. `site/benchmark-power.mjs` を新設（上流 `benchmark-power.py` 準拠）。`--rounds`・`--work-seconds`・`--engine js|wasm|native` を取り、darwin では `sudo -n powermetrics`（事前 `sudo -v` と AC 電源確認）、Linux では RAPL を試して不可なら明示エラー。work 相は既存のローカルサーバー + Playwright で basic 3 件を繰り返し変換する。上流と同形の `pairs`・`median_estimated_soc_j_per_document`・`range`・`inputs`・`method` を `site/benchmarks/bdfmbt-power.json` に書く。
5. `site/home.mjs` を更新: メモリグラフに `bdf.mbt（native）` 行、「1 文書あたりの CPU 時間（中央値）」カード（`cpu_seconds` は upstream.json にもある 3 系列共通の指標）を追加、`bdfmbt-power.json` があればエネルギーカードに行を追加、`ul.benchmark-highlights` を上流式で追加（マシンをまたぐ比率は出さない）。方法注記を全測定の日付・環境・手順に合わせて更新。
6. 付随更新: `package.json`（`bench:site` に fixtures 生成と native ビルドを直列化、`bench:power`・`bench:fixtures` 追加）、`site/copy.txt`、`site/test.mjs`（条件付きアサーション）、`site/README.md`、`.gitignore`、`CHANGES.md`。

## 受け入れ条件

- [ ] `cmd/bdfbench` が `moon build --target native` で通り、`convert` で入力→BDF を書き出す。retained selector の完備チェックを壊さない（`supported_targets` で js/wasm-gc から自動除外される）。
- [ ] `bdfmbt.json` の `office[]` に `wasm.ms`（5 件）と `native.{elapsed_seconds,cpu_seconds,max_rss_bytes}`（5 件）が入る。
- [ ] 生成した `many-sheets.xlsx`・`many-slides.pptx` を native・JS Worker・wasm-gc の 3 経路で変換できる。生成物は git 管理外で再生成可能。
- [ ] メモリ・CPU グラフに `bdf.mbt（native）` 行、時間グラフに `bdf.mbt（wasm-gc）` 行が出る。変換のみ（サムネイルなし）である点と合成ファイルの出所が注記される。
- [ ] ハイライトが測定データから自動計算され、上流・bdf.mbt 間でマシンをまたぐ比較をしない。
- [ ] `site/benchmark-power.mjs` がこの Linux では計測不能を明示し、macOS での実行手順が README または出力に示される。
- [ ] `benchmarks/bdfmbt*.json` が無い環境でもトップページが従来どおり描画される。
- [ ] `site/check-links.mjs` と `site/test.mjs` が通る。

## テスト計画

- `moon build --target native cmd/bdfbench` の後、`bdfbench convert` を手動実行して BDF が書き出されることを確認。
- `node site/benchmark-fixtures.mjs` で生成した 2 ファイルを 3 経路で変換できることを確認。
- `npm run bench:site`（ブラウザ部）と native 計測を実行し、`bdfmbt.json` の内容を確認。
- `npm run build:site` → `node site/check-links.mjs` → `node site/test.mjs` でベンチ節のアサーションを含めて確認。
- `site/benchmarks/bdfmbt*.json` を一時的に除いた状態で `build:site` し、セクションが壊れないことを確認。

## リスク

- 変換のみの計測は上流の「変換＋サムネイル」より有利に見える。グラフの注記で差異を開示する（既存の methodology note と同じ方針）。
- Go と MoonBit native のランタイム差は RSS に出るが、測定法が同じならそのまま情報になる。環境情報とバイナリ SHA を記録して再現可能にする。
- 合成ファイルは上流のものと同一ではないため、ケース名ラベルは構成（4 シート × 3,000 行など）のままにし、方法注記で出所を明記する。
- 新しい `cmd/` パッケージ追加で retained selector（`compat/retained-test.mjs`）の完備チェックに影響する可能性。`supported_targets = "native"` なら native で選ばれ、チェックを満たす想定だが、CI で確認する。
- `site/benchmarks/` はビルドでそのまま公開されるため、fixtures と `bdfmbt-power.json` の配置・公開範囲に注意する。

## 変更履歴

`CHANGES.md` impact: yes

項目案：

- The site benchmark section reports measured bdf.mbt rows — native-process max RSS and CPU time plus browser wasm-gc conversion times across all five inputs — and the upstream-style highlight chips; a macOS power-measurement harness adds bdf.mbt rows to the energy card when data exists.

## 注記

上流の合成入力（`many-sheets.xlsx`・`many-slides.pptx`）は Git に含まれず、`tools/benchmark-all.py` が「generate the large fixture first」と要求するローカル生成物。上流の電力計測は macOS の `powermetrics` と AC 電源が前提で、同じ前提を `benchmark-power.mjs` にも設ける。検証用メモ: この Linux では `wasm-gc.wasm` が Node 26 で `bdf_wasm_convert` を含めて instantiate 可能（js-string builtins）。計画の詳細はセッションの調査結果に基づく。
