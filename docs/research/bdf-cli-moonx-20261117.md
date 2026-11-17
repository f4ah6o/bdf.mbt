# BDF CLI / moonx 実行契約の調査

## 結論

最初の製品範囲は単一BDFの読み取り専用 `manifest` / `ls` とする。
既存APIのソース変更なしでlinear-memory wasm実行まで到達したが、
現在の配布物をそのままmoonxから使えるわけではない。
target宣言の対応と公開executableの準備が必要であり、公開は未実施。

基点は `7c7027313c84f03dbcfe614885e4fa460c214bbb`。
moon / moonrun / moonx は `0.1.20261104`、moonは
`940aa18 2026-11-04`、coreは `0.10.20+65efd5b93`。
既存依存の `moonbitlang/x@0.5.5` を使用し、新規依存は追加していない。

## 実測

1. 無変更の `moon check core --target wasm` はtarget非対応で拒否された。
   moduleとcore packageは `+js+wasm-gc+native` を宣言している。
2. 隔離snapshotだけで同一のsupported_targets宣言へ `+wasm` を追加した。
   これは製品全体のwasm対応を示すものではなく、依存到達性の実験である。
3. 既定coreも既存の隔離coreもlinear wasm bundleのbigint.miが欠けていた。
   coreソースを別のscratchへコピーし、`moon bundle --target wasm` で
   132 tasks成功。グローバルtoolchainは変更していない。
4. このcoreを `MOON_CORE_OVERRIDE` に指定すると、
   `moon check core --target wasm` は17 tasks、
   `moon check convert/csv --target wasm` は39 tasks成功した。
5. 添付の調査用wrapperをlinear wasmへbuildし、moonrunで実行した。
   引数、UTF-8 CSV→BDF、BDFの検証とmanifest JSON出力が成功した。
6. 同じwrapperを既存wasm-gc targetでもbuildし、両backendで合成CSVから
   生成したBDFとmanifestが完全一致した。BDF SHA-256は
   `1cdcb93d73464b1af78b739e7014133d0bcaa27e3d3fe5a7e75e581f83e9515b`。
   これは一つの合成入力の結果であり全形式の互換保証ではない。
7. `moonx hello.mbtx` は成功した。
   `moonx --target wasm-gc hello.mbtx` はexit 2で拒否された。
   BDFのregistry coordinateを実行した結果ではない。

## 入出力の実証

[調査用wrapper](cli-probe/main.mbt.txt) と
[package宣言](cli-probe/moon.pkg.txt) は製品CLIではなく、通常build対象外。
[結果一覧](cli-probe/results.json) の11ケースが成功した。

- help/versionはwrapper固有のstdout完全一致と空stderr、exit 0を検証。
  helpは `probe manifest INPUT | csv INPUT OUTPUT (no overwrite)`、
  versionは `research-only 7c702731`（いずれも末尾改行）。
- 不正引数はstderr、exit 2。
- CSV生成とmanifest取得はexit 0。
- 空白・日本語を含む入力／出力パスを使用。
- 不存在・不正BDF・空BDF・出力先親ディレクトリなしはexit 1。
- 既存出力はexit 3で拒否し、既存bytesの不変を確認。
- 実行policyは合成fixtureディレクトリだけread/writeを許可。
  許可外の読取はexit 1。ネットワーク／子プロセスは許可していない。

既存出力の事前存在チェックは競合に対して原子的ではない。
並行作成やsymlink攻撃を防ぐ製品の出力保護を実証したとは扱わない。
CSV書込コマンドは別の実装範囲とし、最初は読み取り専用に限定する。

## 再現手順

製品worktreeではなく、固定commitを展開した使い捨てsnapshotで行う。

1. `git archive 7c702731 | tar -x -C "$SNAPSHOT"`。
2. snapshot内のmoon.mod/moon.pkgにある
   `supported_targets = "+js+wasm-gc+native"` を
   `supported_targets = "+js+wasm-gc+native+wasm"` へ変更。
   本調査では全一致宣言を変更した。製品では必要依存だけを特定して検証する。
3. 使用中coreをビルド生成物抜きで `$CORE_COPY` にコピーし、
   そこで `moon bundle --target wasm`。
4. `MOON_CORE_OVERRIDE="$CORE_COPY"` とし、添付2ファイルを
   snapshotの `cli_probe/main.mbt` / `moon.pkg` にコピー。
5. `moon build cli_probe --target wasm`。
6. 合成CSVは `name,value\nalpha,42\n日本語,7\n`。
   policy例は `{"fs":{"read":["./probe-data"],"write":["./probe-data"]}}`。
7. `moonrun --policy probe-policy.json _build/wasm/debug/build/cli_probe/cli_probe.wasm -- csv INPUT OUTPUT`、
   同様に `-- manifest OUTPUT` を実行。
   `--` は必須。これを省略した初回help/versionはmoonrun自身の出力だった。
   exit 0だけの初回判定を撤回し、separator付きで11ケース全てを再測定した。
   [再測定スクリプト](cli-probe/recheck.py) は終了値とstdout/stderrの完全一致を
   assertし、BDF bytesとwasm-gc manifestの一致も確認する。
   snapshotで `python3 recheck.py "probe-data/空 白/fresh-output.bdf"` を実行する。
   既存ファイルを削除しないよう、新しい出力パスを指定する。
8. wasm-gc比較は対応bundleのあるcoreを指定し、targetをwasm-gcへ変更して実行。
   .mbtxの実証は `fn main { println("moonx linear wasm probe") }` をmoonxで実行。

## 上流コマンドとの対応

| 上流入口 | 既存API・実測 | 最初の製品範囲 |
| --- | --- | --- |
| manifest | core.open_single / manifest_json、wasm実行済み | 単一BDF、stdout JSON |
| ls | Document.manifest のview/part情報、CLI出力未実証 | 次の実装で固定仕様とテスト |
| generate | CSV convert_no_fonts、合成wasm実行済み | 書込安全性のため別範囲 |
| text | core.decode_text_index、CLI未実証 | 後続 |
| split/join/extract | coreの既存API、ホスト処理未実証 | 後続 |
| pdf/render/markdown/fill | APIはあるがlinear wasm CLI未実証 | 後続 |
| 印刷・署名・鍵管理 | この調査では未確認 | 対象外 |

## 配布契約と未実施事項

[公式moonx文書](https://docs.moonbitlang.com/en/latest/toolchain/moon/moonx.html)
とローカルhelpでは、`moonx user/module/package@1.2.3` がバージョン固定形式。
製品候補は `f4ah6o/bdf/cmd/bdf@<公開済みmodule版>` だが、
そのpackage/版が存在するとは確認しておらず、実行可能なコマンドとして案内しない。
npmのCalVer版はMooncakesのmodule版と別。

公開後に別のクリーン環境でcoordinate取得・help/version・合成BDF読取を確認するまで、
moonx配布完了とはしない。公開資格情報、publish操作、npm公開、全上流CLI互換は
本調査の対象外。Go上流CSVとの全文比較も未実施。
