# browser: async キャンセル時の後片付けを defer/errdefer に移す

Status: done
Model: unknown
Created: 2026-11-10
Updated: 2026-11-15
Branch: fix/20261110-async-cancellation

## 概要

`moon check` が browser パッケージで報告していた `fragile_catch_all` 警告 3 件を、`defer` / `errdefer` に置き換える。キャンセル時にも後片付けが走るようにし、通常エラー時の挙動は変えない。

## 背景

MoonBit 0.1.20261104 の `moon check -p browser --target js` は次の 3 箇所を `fragile_catch_all` として報告していた。

- `browser/browser.mbt:529` `paint_child`: `paint_commands(...) catch { error => { restore(ctx); raise error } }` の後に `restore(ctx)`。
- `browser/prepare.mbt:246` `mount_single`: `ignore(wait_lazy_pages(host).wait()) catch { error => { if current_page_record(host, record) { clear_host(host) }; raise error } }`。
- `browser/split.mbt:404` `mount_split`: 同じ形。

コンパイラの警告本文は「`try ... catch` は将来 async キャンセルを捕捉しなくなるため、`catch` での後片付けは危険」と説明し、`errdefer <cleanup>` への書き換えを提案する。

`moonbitlang/async@0.22.5` の README はより明確で、キャンセル信号は `defer` / `errdefer` を発火するが `catch` は捕捉できない、と明記している。つまり現状の `catch` による `clear_host` はキャンセル時に走らない。

## 問題

- キャンセルされた lazy page 待ちのあと、`clear_host(host)` が走らずホストが残る可能性がある。
- 同期処理の `paint_child` は例外時の状態復元を明示的に保証する必要がある。キャンセルが同期関数の途中で発生するとは確認していない。
- 警告が 3 件残ると、新しい警告が埋もれる。

## 目標

- 3 箇所を `defer` / `errdefer` に置き換え、`fragile_catch_all` を 0 件にする。
- 通常のエラー時と成功時の後片付け順序を変えない。
- 既存の restore 回帰テストを維持する。

## 対象外

- 他の警告クラスの削減（`20261110-compiler-warning-classes.md`）。
- ページ表示以外のキャンセル経路の全面的な変更。
- ホスト型 Pages デプロイ。

## 提案する方針

1. `browser/browser.mbt` の `paint_child` は、`save(ctx)` の直後に `defer restore(ctx)` を置き、`catch` と末尾の `restore(ctx)` を削除する。隣の `paint_object` と同じ形になる。
2. `browser/prepare.mbt` と `browser/split.mbt` は、`catch` を `errdefer { if current_page_record(host, record) { clear_host(host) } }` に置き換え、`ignore(wait_lazy_pages(host).wait())` をそのまま呼ぶ。
3. `errdefer` はブロックスコープを抜けるときに走る。`wait_lazy_pages` の後に別の処理を足す場合はスコープに注意する。

## 受け入れ条件

- [x] `moon check browser --target js` が `fragile_catch_all` 0 件、エラー 0 件。
- [x] 現行 `moon test browser --target js` の 49 件が通る。
- [x] 既存の `child_restored` テストが失敗時の `restore` を引き続き検証する。
- [x] lazy page のキャンセルで `clear_host` が走ることをホストフィクスチャで検証する。
- [x] 変更をコミットしてローカル main に統合する。

## テスト計画

- `moon check -p browser --target js`
  - 変更前: 1552 warnings, 0 errors, `fragile_catch_all` 3 件。
  - 変更後: 1549 warnings, 0 errors, `fragile_catch_all` 0 件。
- `moon test -p browser --target js` → 22 passed, 0 failed。
- `moon test -p browser --target wasm-gc` は browser が js 専用のため対象外（exit 255、`Selected package(s) do not support target backend 'wasm-gc'`）。
- 追加の回帰: `browser/child_wbtest.mbt` の `child_restored` が `paint_child` 失敗時に `[["save"],["restore"]]` を要求する。

## リスク

- `defer` は成功時にも `restore` するが、元のコードも成功時に `restore` していたため等価。
- `errdefer` はエラー時だけ走る。成功時に `clear_host` しない点も元のコードと同じ。
- `wait_lazy_pages` の後に処理を足すと `errdefer` のスコープが変わる。将来の変更時に注意する。
- lazy page のキャンセルはホストフィクスチャで検証した。ブラウザーの回帰では unmount 中の保留描画も確認した。

## 変更履歴

`CHANGES.md` impact: yes（lazy page のキャンセル時に残る表示を解消）

## 注記

- 対象の 3 箇所と、その後追加された 2 箇所を修正した。キャンセルを発生させるホストフィクスチャを追加した。
- 変更ファイル: `browser/browser.mbt`, `browser/prepare.mbt`, `browser/split.mbt`。
- 修正は `fix/20261110-async-cancellation` で検証し、ローカル main に統合した。
- 2026-11-15: `paint_child` の restore を `defer` に、single / split の lazy page 待機を共通処理の `errdefer` に移した。`Promise::wait()` は中断不能なので `run_promise` と abort 対応の待機を使用し、キャンセルを待機中に伝播できるようにした。
- 2026-11-15: ホストフィクスチャでキャンセル、通常エラー、成功、新しいページへの置き換えを検証。cleanup を除去するとキャンセルとエラーの 2 テストが失敗することを確認。`moon test browser --target js` は 49 件成功、既存 lazy page の Chromium 回帰と vlmkit `scan scroll` も成功した。
- 2026-11-15: `moon check browser --target js` は 0 errors だが、今回の 3 箇所以外に後から追加された `viewer_controller.mbt:327` と `viewer_file.mbt:210` の `fragile_catch_all` が計 2 件残る。エラー情報を使う経路とページ再読込のキャンセル挙動を別途検討するため、本 Issue は open を維持。キャンセル時の表示復旧は利用者に影響するため `CHANGES.md` に記載した。

- 2026-11-15: 追加の 2 箇所は、選択ページの失敗キーを保存せず伝播する処理と、ページ更新失敗時の `errdefer` に変更した。通常エラーは引き続き外側のエラーハンドラーに伝わる。
- 2026-11-15: `moon check browser --target js` は 1465 warnings、0 errors、`fragile_catch_all` 0 件。`moon test browser --target js` は 49/49 成功。Chromium の `node compat/continuous/page-selection-test.mjs` は、選択準備の失敗と再試行時のエラー保持、ページ更新失敗後の復旧を含め全件成功。
- ブラウザーのページ更新で利用する `Promise::wait()` 自体は中断不能であり、今回の lazy page 待機以外の Promise を中断可能にする作業は対象外。
- 2026-11-15: 受け入れ条件と検証方法を確認。
- 2026-11-15: 残りの警告とキャンセル処理を修正。
- 2026-11-15: MoonBit と Chromium の回帰を検証。
