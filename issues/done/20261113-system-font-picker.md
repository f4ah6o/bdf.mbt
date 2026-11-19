# Linux・macOS・Windows でシステムフォントを選びやすくする

Status: done
Model: unknown
Created: 2026-11-13
Updated: 2026-11-19
Branch: feat/20261113-system-font-picker

## 概要

共通 Web UI にフォント検索と明確な許可・非対応時の導線を用意する。

## 背景

共通 UI は `site/assets/local-fonts.js`、契約は `docs/local-fonts-ui.md`。責務は bdf.mbt の Web UI とブラウザーアダプターで、下流プラグインは共通機能を利用する。
参考: https://developer.chrome.com/docs/capabilities/web-apis/local-fonts 、https://wicg.github.io/local-font-access/

## 問題

Local Font Access の利用可否は OS 名だけでは判定できず、ブラウザー・secure context・権限に依存する。既存のファイル選択 fallback を維持しながら、多数の書体からの選択を改善する。

## 目標

共通 Web UI にフォント検索と明確な許可・非対応時の導線を用意する。

## 対象外

ブラウザー制限の回避、自動権限要求、OS のフォントディレクトリ直接読取、ネイティブ CLI アダプター、フォント配布・ライセンス判断。

## 提案する方針

feature detection を使い、利用可能・許可拒否・非対応を区別して説明する。fullName/family/style を検索できる UI と選択数・解除導線を設ける。検索しても既選択状態を失わない。非対応または拒否時は手動ファイル選択へ誘導し、OS ごとの利用手順をドキュメント化する。

## 受け入れ条件

- [x] OS 名だけで対応を断定せず、queryLocalFonts と secure context を検出する。
- [x] API 呼び出しは利用者操作時だけ行い、拒否・非対応・空一覧からファイル選択へ進める。
- [x] 表示名・family・style を検索でき、検索解除後も選択状態とキーボード操作が維持される。
- [x] Linux/macOS/Windows の確認手順とブラウザー制約を文書化し、未実機検証は未検証と明記する。
- [x] 選択したフォント以外の bytes を読まず、一覧や bytes を保存・送信・ログ出力しない。
- [x] 実 OS・ブラウザーで権限、選択と描画を確認し、統合版が配信された Pages の動作を確認する。

## テスト計画

`node site/local-fonts-test.mjs` と `node site/test.mjs` を実行する。API success/denial/unsupported/insecure/empty を mock で検証する。検索・空結果・選択保持・キーボードを検証し、利用可能な OS/ブラウザーだけ実機結果を記録する。

## リスク

表示名は一意識別子ではない。既存のサイズ上限、TTC セレクター、ユーザー操作時のみの許可要求、メモリのみでの保持を維持する。OS フォントをテスト用 fixture としてコミットしない。

## 変更履歴

`CHANGES.md` への影響: yes

項目案：
- 共通 Web UI にフォント検索と明確な許可・非対応時の導線を用意する。

## 注記

確認基点: main 相当の `ea2d633a`。同基点の issues に本件の重複なし。GitHub の最新 PR 状態は着手時に再確認する。二件は独立レビュー可能だが共通 UI を触るため、表示名分離を先に実装し、その後に検索・導線改善を行う。

- 2026-11-13: [PR #34](https://github.com/f4ah6o/bdf.mbt/pull/34) の実装を main に統合。書体検索、選択保持、ファイル選択、読み込み完了前の初回プレビュー防止を追加した。
- 固定 head `4ad30b3aa1589cdc343eec2a9c7c246f5fb4e36e` のローカル actrun site gate は PASS、終了コード 0。合成データと mock による権限・検索・選択テスト、および配布可能なテストフォントと実 Worker を使う変換テストが成功。独立 worktree で `node site/local-fonts-test.mjs` の 35 ケースも成功し、独立レビューの指摘は修正済み。
- Linux・macOS・Windows 上の実フォント権限と実描画、統合版の Pages 配信は未確認。これらを追跡するため、この issue は open のままにする。site 以外の actrun gate はこの変更について未実行。
- 手動選択した TTC は個別フェイスを指定せず読める全フェイスを読み込む。XLSX の埋め込み制約など既存の形式別制限は [UI 契約](../../docs/local-fonts-ui.md)を参照。
- 2026-11-19: Linux Chrome の実 Local Font Access と公開 Pages の受入を確認し、独立レビューで完了条件を満たすと判定。詳細は末尾の受入記録を参照。

## 2026-11-19 実機・公開版の受入結果

- Linux x86_64 / Google Chrome 154.0.8037.57 の [公開 viewer](https://f4ah6o.github.io/bdf.mbt/viewer/) で確認。secure context は true、実 Local Font Access API が存在し、権限状態は `granted`。既存許可経路を使用し、新しい権限ダイアログは表示されなかった。
- 実書体を 1 つ検索・選択・適用し、一覧ラベルと適用後サマリーの表示名が完全一致することを確認。解除後、同じ書体を再選択・適用して表示名の一致を再確認した。比較結果だけを記録し、実書体の一覧や bytes は保存・送信していない。
- 合成 CSV（3 列・見出しと 2 データ行）を選択書体で変換し、表示と「1 書体を変換に渡した」通知を確認。解除・再選択後に同じ CSV を再変換し、表の実描画も確認した。BDF/PDF の保存・アップロードは行っていない。
- `9412492c` の `site/local-fonts-test.mjs` は合成ブラウザテスト 35/35 成功。公開 `local-fonts.js` は同基点のソースと byte 一致（SHA-256 `e8badf2a5e8e4696187d2d4785d871f0c71171bc14d2f990f629a15d9a998be3`）。配信同一性の確認はこの asset に限定し、配信全体の commit 一致は主張しない。
- 実証報告と受入条件の独立レビューで blocking 指摘なし。上記で以前の実機・Pages 未確認の保留を解消した。macOS/Windows、新規許可・拒否ダイアログ、今回の full site suite は未検証。全 OS の動作保証や許可拒否経路の実機検証とは区別する。
- 今回は受入記録と状態整理のみ。実装変更はなく、既存 PR #33/#34 の変更履歴を維持するため `CHANGES.md` に新しい機能項目は追加しない。
