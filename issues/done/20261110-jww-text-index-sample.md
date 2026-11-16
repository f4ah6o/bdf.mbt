# jww: 下流のテキストレイヤー比較失敗を再現できるサンプルを特定する

Status: done
Model: unknown
Created: 2026-11-10
Updated: 2026-11-16
Branch: research/20261110-jww-text-index-sample

## 概要

下流の利用者から「JWW はピクセル差分 0% なのにテキストレイヤー比較で失敗した」と報告された。この worktree の JWW フィクスチャ 2 件では、上流と bdf.mbt のテキスト索引が完全に一致し、再現しない。索引に入る文字列の条件（非表示レイヤー、空白のみ、`^@`、高さ 0）を合成フィクスチャで切り分けた結果、いずれも上流と一致した。元の入力が未提供のため、下流報告そのものの原因は未特定。

## 背景

報告は `bdf.mbt` `6f2918f` に対する匿名の下流観測で、入力サンプルと実行環境は提供されていない。数値から原因を推測しない。

`6f2918f` の worktree で実行した結果（historical な固定 head の測定。main `b05cd93` では再実行していない）:

```sh
MOON_HOME=$PWD/.moon-home moon build --target js        # exit 0
node compat/converter/phase5-test.mjs                   # exit 0
# Phase 5-8 CAD, draw.io and PDF Type1: 15 fixtures convert with the expected
# layers and coverage; ...
```

`compat/converter/phase5-test.mjs:151` は JWW を含む非 DXF/SXF/CGM/draw.io の形式で
`assert.equal(entry.moon.text, entry.upstream.text)` を課す。この assert は通っている。

索引の中身も直接比較した（`_scratch/jww-text-index.mjs`、上流 `@bdfkit/convert-all` 0.2.1 と
`_build/js/debug/build/native_converter_worker/native_converter_worker.js`）:

| フィクスチャ | 上流 run 数 | bdf.mbt run 数 | 文字列 | `a`/`b` が非 0 の run |
| --- | ---: | ---: | --- | ---: |
| `compat/jww/fixtures/shapes.jww` | 13 | 13 | 一致 | 0 / 0 |
| `compat/jww/fixtures/old.jww` | 1 | 1 | 一致 | 0 / 0 |

`shapes.jww` の文字列は `文字のサイズ 5mm`、`Jw_cad 2026 ハンカク`、`字間 あり`、
`ヨコナガ`、`イタリック`、`ボールド`、`カイテン 30°`、`タテガキ`、`4000`、`A`×4。
`old.jww` は `キュウ バージョン`。両者とも `a`/`b` は 0 で、上流も同じなので
索引の矩形欠落は差分の原因ではない。

## 問題

- 報告された失敗を、リポジトリ内のフィクスチャで再現できない。
- 索引に入る文字列の条件が上流と一致しているか、フィクスチャが網羅していない。
- ピクセル差分 0% のまま索引だけ変わりうる経路が、コード上に 4 つある。

`convert/jww/jww.mbt` の該当箇所:

- `jww.mbt:279` `if !self.visible(value.base) { return }` — 非表示レイヤーの文字は描画も索引もしない。上流が索引だけに残すなら、ピクセル 0% で索引だけ差分になる。
- `jww.mbt:623` `if jww_blank(text) { continue }` — 空白のみの文字を索引から落とす。描画は元々何も出ないため、ピクセル差分は 0 のまま。
- `jww.mbt:277` `^@` で始まる特殊文字を警告付きで描画も索引もしない。
- `jww.mbt:280` `value.h <= 0.0` の文字を描画も索引もしない。

いずれも「描画しない」と「索引に入れない」を同じ条件で行っている。上流が両者を別条件に
している場合、今回の報告と同じ形（ピクセル一致・索引不一致）になる。

## 目標

- 非表示レイヤー、空白のみ、`^@`、高さ 0 の文字について、上流と bdf.mbt の索引を実測で比べる。
- 差分がある条件を特定し、上流と同じ索引にする（または上流も同じなら対象外と記録する）。
- 再現する合成フィクスチャを `compat/jww/fixtures/` に置き、`phase5-test.mjs` の比較対象に加える。

## 対象外

- 利用者サンプルの入手・再配布。提供されていないため、合成または再配布可能なフィクスチャだけを使う。
- 報告のパーセントから原因を推測すること。
- 基板、楽譜、EPUB の再導入。
- JWW の書き戻し。
- ピクセル比較のしきい値変更。

## 提案する方針

1. JWW のコンテナを合成する生成スクリプトを `_scratch/` で作り、非表示レイヤーの文字と空白のみの文字を持つ 1 ページ文書を作る。形式は `convert/jww/jww_read.mbt` の読み取り経路に合わせる。
2. 上流 `@bdfkit/convert-all` 0.2.1 と bdf.mbt で変換し、`decodeTextIndex` の run 列を比較する。比較は文字列・順序・`a`/`b` の 3 点。
3. 差分が出た条件について、上流の挙動（索引に残す／残さない）を確定し、bdf.mbt を合わせる。合わせられない場合は警告と docs に記録する。
4. 生成したフィクスチャを `compat/jww/fixtures/` に置き、出所とライセンスを `compat/jww/README.md` に書く。`phase5-test.mjs` のケース一覧に追加する。
5. 索引の `a`/`b` が 0 のままなのは上流と同じなので、変更しない。

## 受け入れ条件

- [x] 非表示レイヤー・空白のみ・`^@`・高さ 0 のそれぞれで、上流と bdf.mbt の索引を実測した結果が記録されている。
- [x] 差分がある条件を修正した、または上流も同じで対象外と記録した。
- [x] 再現フィクスチャが `compat/jww/fixtures/` にあり、出所とライセンスが README にある。
- [x] `node compat/converter/phase5-test.mjs` が通る。
- [x] ピクセル比較のしきい値を変えていない。

## テスト計画

- `MOON_HOME=$PWD/.moon-home moon build --target js`
- `node compat/converter/phase5-test.mjs`
- `node compat/parity/render-diff.mjs --cad --case=jww/shapes --json` と `--cad --case=jww/old --json` を個別に実行し、画素差分を確認する。
- 追加フィクスチャで `decodeTextIndex` の run 列を上流と比較する。

## リスク

- 非表示レイヤーの文字を索引に入れると、検索結果に画面に出ない文字が現れる。上流がそうしている場合でも、利用者には見え方の変化として映る。
- 空白のみの文字を索引に入れると、検索のヒット数が増える。
- 合成 JWW の生成が形式の細部（LZH 圧縮、ヘッダ）で上流の読み取りと一致しない可能性がある。一致しない場合は生成をやめ、再配布可能な実ファイルを探す。
- `phase5-test.mjs` の比較対象を増やすと、既存の 15 フィクスチャの実行時間が伸びる。

## 変更履歴

`CHANGES.md` impact: no。索引の実装と文字列集合は変更していない。

## 注記

- 実測コマンド: `MOON_HOME=$PWD/.moon-home moon build --target js`、`node compat/converter/phase5-test.mjs`、`node _scratch/jww-text-index.mjs`。
- `_scratch/jww-text-index.mjs` は作業用で、リポジトリには含めない。
- 2026-11-10 の調査時点では JWW の描画比較を実行していない。2026-11-16 の比較結果は下記を参照。
- 索引の `a`/`b` が両者 0 であることは実測済み。テキストレイヤーの矩形が無いこと自体は上流と同じで、差分の説明にならない。
- 2026-11-16: 合成入力による上流比較と検証を完了
- 2026-11-16: 合成入力による上流比較と検証を完了
- 2026-11-16: 合成入力による上流比較と検証を完了

## 2026-11-16 合成データでの比較

- 比較対象は main `88b63f44e3613d9512bad212541b798033a36f8d` を基準にした本ブランチ、Node 26.12.1、Chromium 156.0.8078.4、`@bdfkit/convert-all` 0.2.1。合成 `text-index.jww` の SHA-256 は `508eb21303ff6a2e897f607075e0bcf219a379a3d5275a65c3c0023c23028fe1`。MIT の既存 `old.jww` のヘッダーと独自生成した文字データを使い、取得元と生成方法を `compat/jww/README.md` に記載した。
- 上流・移植版の `decodeTextIndex` は、ともに `[{a: 0, b: 0, text: "VISIBLE"}]`。非表示の `HIDDEN`、空白だけ、`^@synthetic.bmp`、高さ 0 の `ZEROHEIGHT` はいずれも索引にない。`^@` は両者とも未描画の警告を出す。警告の配列順は両者で異なる。
- 各条件の対照として、非表示を解除すると `HIDDEN`、空白を `SPACE` に変えると `SPACE`、`^@` を除くと `synthetic.bmp`、高さを 3 にすると `ZEROHEIGHT` が、それぞれ `VISIBLE` の次に索引へ追加された。全 run の `a` と `b` は両者とも 0。`phase5-test.mjs` が期待文字列・順序・座標と両者の一致を検査し、既存を含む 16 fixture が通った。
- 既存 `jww/old` と `jww/shapes` では `render-diff --cad` の conversion-only / render-only / end-to-end はいずれも 0 画素差（それぞれ 842×596、1191×842）。しきい値は変更していない。両ケースとも BDF バイト列とページ寸法の微小な丸め差によりレポート自体は `DIFF` であり、バイナリ一致は主張しない。
- 元の利用者入力と比較環境は依然として未提供で、報告そのものの根因は特定できていない。上記 4 条件は、今回の合成入力では上流との差分要因にならない。
