# サイトのベンチマーク節に bdf.mbt の実測（native の RSS/CPU・wasm-gc 変換時間）を追加する

Status: open
Model: SWE-2 Max
Created: 2026-11-18
Updated: 2026-11-22
Branch: feat/20261118-site-benchmark-bdfmbt

## 概要

トップページの「文書変換が速く、メモリと電力も少なく」節（`site/home.mjs`）で、bdf.mbt 側の実測を充実させる。上流と同じ条件で測れる部分（新規プロセスの経過時間・最大 RSS・CPU 時間）は同一環境で再計測し、条件の揃わない系列は別グループのカードに分ける。macOS 向けの電力計測は仕組みを先に作る。

## 背景

- 上流 [shibukawa/bdf](https://github.com/shibukawa/bdf) は、`tools/benchmark-memory.py`（`/usr/bin/time -l` で新規プロセスの最大 RSS・real/user/sys）と `tools/benchmark-power.py`（idle/work 相の powermetrics 積分で文書あたり推定 SoC エネルギー）の結果を `docs/benchmarks/latest.json` にまとめ、トップページに LibreOffice + Poppler 対 BDF Go の棒グラフと「主な結果」ハイライトを出している。計測は「変換＋先頭ページのサムネイル作成」、Apple M3・AC 電源。
- bdf.mbt は `site/benchmark-upstream.mjs` で上流の JSON を取り、`site/benchmark.mjs` が Chromium タブ内で計測した `site/benchmarks/bdfmbt.json` を追記する構成。現状はファイル名で結合して同じ尺度に載せている。
- `moon.mod` は `+js+wasm-gc+native+wasm` を対象とし、`convert/all` も `+js+wasm-gc+native` に対応する。`cmd/bdf` は wasm の読取専用 CLI で、変換バイナリはまだ無い。
- 開発機には Go 1.25.5、`/usr/bin/soffice`、`/usr/bin/pdftoppm`、GNU `time` があり、上流の測定と同じ 3 系統（soffice→PDF、Go `bdf generate`、bdf.mbt native 変換）を同一環境で再現できる。
- 関連 issue: `issues/open/20261113-upstream-performance-comparison.md`（配信サイズ・初回ロードなどを含む広い比較。本件はそのうち実行時コストの一部分を先に仕上げるもの）。

## 問題

bdf.mbt の行は時間グラフの `basic.docx`・`basic.pptx`・`basic.xlsx` の 3 件・JS のみで、`wasm` は未測定（JSON 上 `null`）。`many-sheets.xlsx`・`many-slides.pptx` の 2 件は上流の棒だけが出る。メモリとエネルギーのカードは上流 2 系列のみで、「メモリと電力も少なく」という主張を bdf.mbt 自身の数値で裏付けられていない。上流にある「主な結果」ハイライトも移植されていない。

加えて現状の結合表示は、別環境（Chromium タブ vs Apple M3 の新規プロセス）・別処理範囲（変換のみ vs 変換＋サムネイル）・別入力（未生成の合成ファイル）の値を同じ尺度の棒に並べており、注記があっても同条件の比較に見えてしまう。

## 目標

- 「上流の公開計測（Apple M3・変換＋サムネイル）」と「このリポジトリの計測（変換のみ・同一環境）」を視覚的に別グループに分け、共通尺度の棒に載せるのは比較条件（入力ハッシュ・処理範囲・環境）が一致する系列だけにする。
- 同一環境のグループで、LibreOffice（soffice→PDF）・BDF Go・bdf.mbt native の新規プロセス計測（経過時間・最大 RSS・CPU 時間）を同じ入力で並べる。browser 系（JS・wasm-gc）は「ブラウザ内の変換」として別カードに置く。
- 上流と同じ形式のハイライトチップを、同条件グループの内側だけでデータから自動計算して表示する。
- `site/benchmark-power.mjs（新設）` が macOS（powermetrics）での複数 workflow 計測と `bdfmbt-power.json` 出力を備え、データが存在するときだけエネルギーの行が出る。

## 対象外

- Linux 環境での実電力計測（powermetrics 不在、RAPL `energy_uj` 読み取り不可、`perf_event_paranoid=4`、バッテリー無し）。実計測は Mac で後日行う。
- ブラウザ外ラスタライザによるサムネイル生成。上流の「変換＋サムネイル作成」に相当する指標は取らず、こちらの計測は全系統「変換のみ」に揃える。
- 上流の公開値（Apple M3 の計測）の再現や更新、upstream.json の上流側データの改変。
- 配信サイズ・初回ロード量の比較（`issues/open/20261113-upstream-performance-comparison.md` の範囲に残す）。
- ブラウザ内 `performance.measureMemory()` の採用。Chromium 限定の GC ヒープ指標で RSS と同列にできないため。
- 既存 `--check` 契約の変更。CI／Pages の呼び出しを変えない。

## 提案する方針

### 計測対象と比較条件

- **同条件グループ（この環境・変換のみ・同一入力・新規プロセス）**: `soffice --headless --convert-to pdf`、`bdf generate`（`-thumbnail` なし）、`bdfbench convert`（native）。入力は basic 3 件（`upstream.json` の `inputs[].sha256` と一致を確認して記録）と、こちらで生成する合成 2 件（全系統で同じバイト列）。
- **上流グループ**: upstream.json の公開値を改変せず出す参照カード（変換＋サムネイル、Apple M3）。bdf.mbt 系の行は入れない。上流内の系列間にも入力同一性の条件を適用する。大容量2入力は Go 再測定時に再生成された記録があり LibreOffice 入力とのハッシュ一致が未確認なので、別々の非比較参照値として表示し、共通尺度の棒・倍率・ハイライトから除外する。入力ハッシュ・処理範囲・環境が確認できた場合のみ比較対象へ入れる。
- **ブラウザグループ**: `benchmark.mjs` 既存ハーネス（Chromium タブ）で JS・wasm-gc の変換時間。環境が違うため同条件グループの棒とは別カード。
- **エネルギー**: `bdfmbt-power.json` があるときだけ、同じ Mac・同じサンプラーで測った workflow の行を出す（J/文書は絶対量だが、環境は method 注記で開示）。

### 測定の契約（成功・終端・除外）

- 計測の終端は「変換呼び出しの戻りを解析し BDF バイト列（`soffice` は PDF バイト列）を得る」までを含める。経路ごとに戻り値の形が違うため、成功判定は経路別に定義し、共通結果（出力 bytes）へ正規化する。
  - JS（変換 Worker）: `converter.convert` は `reply.result` で resolve する（`browser/converter_client.mbt`）。resolve して `result.bdf`（BDF bytes）を得れば成功、reject は失敗。外側の `ok` は戻り値に現れない。
  - wasm-gc: `bdf_wasm_convert` 系が `{ok:true, bdf}` を返し、base64 decode で BDF bytes を得る。`ok===false`・parse 失敗は失敗。
  - `bdfbench`・`bdf`: 終了コード 0 かつ出力 BDF が 1 バイト以上。
  - `soffice`: round ごとに一意の専用 UserInstallation profile と新規出力ディレクトリを使い、既存 LibreOffice プロセスへの委譲・既存 PDF 再利用を防ぐ。終了コード 0 と非空 PDF は一次条件のみ。計測区間外で PDF リーダにより読み戻し、fixture 別の期待ページ数とページ別代表内容を確認し、欠落・壊れた PDF・途中までの PDF は failures に記録して中央値から除外する。profile/output の準備は計測外、当該 subprocess と出力 bytes 取得までを計測対象とする。
- 非空・構造正当だけでは入力全体の処理完了を保証しない。`convert/pptx/convert.mbt` はスライド出力が空でも 1 ページの BDF を生成するため、計測区間の外で BDF の読み戻し検証を行う。リポジトリの BDF リーダ（viewer が使う decode 経路）で `views[].pages` の総ページ数を数え、fixture ごとの代表コンテンツ（シート名・スライド本文の期待文字列など、`bdf_wasm_search_text` 相当の全文検索で確認）を検証する。不一致・parse 失敗・検証エラーはその測定値を捨て、failures に記録して棒の数値行を出さない。
- XLSX は総ページ数でシート完全性を代用しない。grid view と print view を区別し、fixture に定義した各 worksheet の ID/名前を grid view の対応関係で一意に確認する。各シートごとに生成最終行の固有値などの期待内容を検証し、同じシートの print view が不足シートを埋め合わせないようにする。欠落・重複・途中で切れたシートは集計対象外とする。
- 期待値は fixture 定義で明示する。生成 2 件は構成から既知（many-slides → 100 ページ、many-sheets → 4 シート／該当ページ数）。basic 3 件は検証済みの値を fixture 定義に固定し、上流 `bdf` バイナリがある環境では同入力の出力ページ数と突き合わせる。
- median は読み戻し検証に合格した測定だけで取り、合格数が 3 未満なら行を出さず失敗リストに残す。
- 入力ごとの sha256 を記録し、basic 3 件は upstream.json の記載値と一致することを検証する。合成 2 件は全系統で変換できることを試験で確かめる。

### ファイル・スクリプト

1. `cmd/bdfbench/`（新設、pkgtype executable、`supported_targets = "native"`）: `bdfbench convert <input> <out.bdf>` が `f4ah6o/bdf/convert/all` の変換を実行して BDF を書き出す。失敗は非 0 終了、警告は stderr。
2. `site/benchmark-process.mjs（新設）`（上流 `benchmark-memory.py` の移植で `benchmark.mjs` のヘルパ）: 対象 pkg を明示して `moon build --target native --release cmd/bdfbench` し、各 workflow を `/usr/bin/time` 経由で入力ごとに 5 ラウンド起動する。上流の `bdf` バイナリは `--upstream-src`（または `.upstream` の checkout）からビルドし、無ければその系統を省略して記録する。`soffice` は存在するときだけ測る。
3. `site/benchmark-fixtures.mjs（新設）`: `node:zlib` と手組み ZIP で `site/benchmarks/fixtures/many-sheets.xlsx`（4 シート × 3,000 行）と `many-slides.pptx`（100 スライド）を生成。生成物は `.gitignore` 管理、上流の実ファイルが Git に無いため同構成の別物であることを注記。`benchmark.mjs` は起動時に `site/benchmarks/fixtures/` を `_build/pages/benchmarks/fixtures/` へ staging してから配る（build 順序に依存しない）。
4. `site/benchmark-power.mjs（新設）`（上流 `benchmark-power.py` 準拠）: `--rounds`・`--work-seconds`・`--workflow libreoffice|bdf|bdfmbt-js|bdfmbt-wasm|bdfmbt-native` を取る。darwin は `sudo -n powermetrics`（事前 `sudo -v` と AC 電源確認）、Linux は RAPL を試して不可なら明示エラー。browser 系は Playwright のタブで、`bdfmbt-native` は子プロセス連打で work 相を回す。ゼロ完了・サンプラー失敗・idle/work 時間の非対称はエラー。既存エネルギーカードと同じ統計（round ごとの `estimated_soc_j_per_document` の平均）で `bdfmbt-power.json` に書く。
5. `site/home.mjs`: 上記グループ構成に再編し、同条件グループの行だけを同じ尺度の棒にする。「主な結果」ハイライトは上流式で、各チップは同一グループ内の比較（例: 同環境での LibreOffice 対 bdf.mbt native）に限る。方法注記は日付・環境・手順・入力ハッシュの出所を網羅する。
6. `bdfmbt.json` の拡張: `office[].wasm.ms` と `office[].process = { libreoffice?, bdf?, bdfmbt }`（`{elapsed_seconds, cpu_seconds, max_rss_bytes}` の中央値）を追加。`benchmark.mjs` が書き込みを一元管理し、`--check` は今どおり JSON を変更しない（クリーン環境で差分が出ないことを試験する）。

### GNU/BSD `time` のパース

- Linux `time -v`: `Maximum resident set size (kbytes)`（×1024 で bytes）、`User time`＋`System time`、`Elapsed (wall clock) time`。
- macOS `time -l`: `maximum resident set size`（bytes）、`peak memory footprint`（bytes）、`real/user/sys`。
- 想定フォーマットに合わない出力はゼロ扱いせず明示エラー。両形式のサンプル出力でパースの試験を書く。

### 表示 matrix の定義

カードごとに「上流のみ／同条件グループあり／ブラウザあり／power あり」の 4 状態を定義し、データの有無で描画が変わる全組み合わせを試験する。条件付き assert で skip するだけにせず、各状態で必要な見出しと行があることを確かめる。

### 付随更新

`package.json`（`bench:site` に fixtures 生成と native ビルドを直列化、`bench:power`・`bench:fixtures` 追加、`--check` の引数転送を確実にする）、`site/copy.txt`、`site/test.mjs`、`site/README.md`、`.gitignore`、`CHANGES.md`。

## 受け入れ条件

- [x] `cmd/bdfbench` が `moon build --target native cmd/bdfbench` で通り、`convert` で入力→BDF を書き出す。retained selector の完備チェックを壊さない（`supported_targets` で js/wasm-gc から自動除外される）。
- [x] 同条件グループの 3 指標（経過時間・最大 RSS・CPU 時間）が同一環境・同一入力・変換のみで記録され、`bdfmbt.json` に workflow 別の中央値が入る。basic 3 件の sha256 が upstream.json と一致する。
- [x] 生成した `many-sheets.xlsx`・`many-slides.pptx` を `bdfbench`・JS Worker・wasm-gc・（あれば）上流 `bdf` の全経路で変換できる。生成物は git 管理外で再生成可能。
- [x] 同条件でない系列は別グループ／カードに分かれ、変換のみ・サムネイルなし・ブラウザ内などの条件差が注記される。上流の公開値に bdf.mbt の行が混ざらない。
- [x] 失敗した変換が数値行を出さないこと（JS の reject・wasm の `ok:false`・非 0 終了・空出力の各ケースを試験する）。
- [x] BDF の読み戻し検証（ページ数・シート数・代表コンテンツの期待値一致）が成功条件に含まれ、不一致は集計対象外になること。部分的な出力（例: 100 スライドの入力から 1 ページだけの BDF）を失敗として検出する試験を含み、検証が計測区間の外であることを明記する。
- [x] ハイライトが同一グループ内のデータから自動計算され、上流と本計測のマシンをまたぐ比較をしない。
- [ ] `site/benchmark-power.mjs（新設）` がこの Linux では計測不能を明示し、macOS での実行手順が出力される。`--workflow` ごとの work 相の回し方と、ゼロ完了・サンプラー失敗の扱いが定義される（サンプラー連続性・計測領域の証明とブラウザ実電力が未完）。
- [x] `benchmarks/bdfmbt*.json` が無い環境でもトップページが従来どおり描画される（4 状態の表示 matrix）。
- [x] `npm run bench:site -- --check` が従来どおり JSON を変更せず終了する。
- [x] `site/check-links.mjs`・`site/test.mjs`・`.github/local/validate-roadmap.mjs` が通る。

- [ ] LibreOffice の専用 profile・新規出力、計測外 PDF 読み戻し検証と途中 PDF の除外が実装される。上流再生成入力の未確認系列は比較・ハイライトに使わない。XLSX はシート ID とシート別末尾内容を確認する（2026-11-18 記録通り、PDF 読み戻し・完全性期待値不足により省略中）。

## テスト計画

- `moon build --target native cmd/bdfbench` の後、`bdfbench convert` を手動実行して BDF が書き出されることを確認。
- `node site/benchmark-fixtures.mjs` で生成した 2 ファイルを全経路で変換できることを確認。
- BDF 読み戻しの試験: 期待ページ数に満たない出力（`convert/pptx` の空ページフォールバックで出る 1 ページの BDF を模した結果）を与え、数値行が出ず failures に残ることを確認。
- 負例: PDF の欠落/途中出力/既存出力、XLSX の欠落シート/末尾切断/同シート print view 重複、上流ハッシュ未確認値を与え、集計・比較・ハイライトから除外されることを確認。専用 profile/output が round 間で重複しないことも検証する。
- GNU/BSD `time` のサンプル出力で RSS・CPU・経過時間のパース試験（単位と失敗時の明示エラー）。
- `npm run bench:site`（ブラウザ部）と process 計測を実行し、`bdfmbt.json` の内容を確認。
- `npm run build:site` → `node site/check-links.mjs` → `node site/test.mjs` でベンチ節の 4 状態を含めて確認。
- `site/benchmarks/bdfmbt*.json` を一時的に除いた状態で `build:site` し、セクションが壊れないことを確認。
- `ROADMAP_BASE=<base> node .github/local/validate-roadmap.mjs` で index と repo path の解決を確認。

## リスク

- 上流 `bdf` のローカルビルドは環境依存（Go・ネットワーク・`.upstream`）。無い環境では workflow を省略して進めるが、同条件グループの比較列が減ることを注記で示す。
- `soffice→PDF` と `*→BDF` は出力形式が異なる（上流も「出力形式と表示結果は異なります」と開示済み）。同じ注意を同条件グループの注記に残す。
- Go と MoonBit native のランタイム差は RSS に出るが、測定法が同じならそのまま情報になる。環境情報とバイナリ SHA を記録して再現可能にする。
- 合成ファイルは上流のものと同一ではないため、ケース名ラベルは構成（4 シート × 3,000 行など）のままにし、方法注記で出所を明記する。上流 `bdf` でも読めることを試験しないと同入力比較にならない。
- 新しい `cmd/` パッケージ追加で retained selector（`compat/retained-test.mjs`）の完備チェックに影響する可能性。`supported_targets = "native"` なら native で選ばれ、チェックを満たす想定だが、CI で確認する。
- `site/benchmarks/` はビルドでそのまま公開されるため、fixtures と `bdfmbt-power.json` の配置・公開範囲に注意する。

## 変更履歴

`CHANGES.md` impact: yes

項目案：

- The site benchmark section gains a same-condition group measured in this environment (soffice→PDF, upstream BDF Go and bdf.mbt native converters compared on elapsed time, max RSS and CPU seconds), browser JS/wasm-gc conversion times for all five inputs, upstream-style highlight chips, and a macOS power-measurement harness whose rows appear when data exists.

## 注記

上流の合成入力（`many-sheets.xlsx`・`many-slides.pptx`）は Git に含まれず、`tools/benchmark-all.py` が「generate the large fixture first」と要求するローカル生成物。上流の電力計測は macOS の `powermetrics` と AC 電源が前提で、同じ前提を `site/benchmark-power.mjs（新設）` にも設ける。検証済みの環境事実: Go 1.25.5・`/usr/bin/soffice`・`/usr/bin/pdftoppm`・GNU `time` あり。`wasm-gc.wasm` は Node 26 で `bdf_wasm_convert` を含めて instantiate 可能（js-string builtins）。RAPL `energy_uj` は読み取り不可、`perf_event_paranoid=4`、電源センサー無しのため、この Linux では電力は計測不能。

## 実装・実測状況（2026-11-18）

- native / Go の新規プロセス（経過時間・CPU・RSS）、ブラウザ JS / wasm-gc の変換時間、条件別表示を実装。別 Codex の完成スコープ APPROVE 後に Apple M2 で 5 入力を実測し、`site/benchmarks/bdfmbt.json` に保存した。
- 実測コードは base `14efba9947b5cae7d63b98a34700bcff7bdf1aec` に適用した実装差分 SHA-256 `7a0d4d74516cc37422e0cea7a9eec97ecafd556d7d9bbf7ca17bd14a81f96f98`。2026-11-18 11:52–11:53 UTC の測定であり、その後の main 統合コードを再測定した数値ではない。
- Mac のサイト build・link 39 ページ・site tests・benchmark unit 15 件、および Chrome での実表示を確認。入力 hash と出力完全性は計測区間外で検証。
- **未完了**: LibreOffice は PDF fixture ごとの完全性期待値・読み戻し・計測区間の実装不足により省略。実電力は sampler の連続性・計測領域を証明できず fail-closed。ブラウザ電力も未実装。これらを測定済みとは扱わず、本 issue は open のまま残す。
- 見出しは優位性を断定しない「文書変換の計測結果」。大容量 XLSX は native が Go より遅い実測値もそのまま表示する。上流の入力 hash 不一致/未確認系列と power 領域未確認値は非比較参考値として分離。
