# image/barcode と image/rowenc の移植

Status: open
Model: unknown
Created: 2026-11-09
Updated: 2026-11-22
Branch: feat/20261118-barcode-upce-msi

## 概要

上流 `image/barcode`（1,356 行）と `image/rowenc`（930 行）を移植する。

## 背景

`form/pdfme` は既に Code 39、Code 93、Code 128、GS1-128、EAN-13、EAN-8、UPC-A、UPC-E、ITF、NW-7、MSI を実装している。upstream の `image/barcode` はモジュールから BDF の vector Path / Object を作り、`image/rowenc` は画像の行から PNG / TIFF を書き出す別の機能である。

## 問題

修正前は独立した barcode の BDF Path / Object 生成経路が無かった。`form/pdfme` のバーコード実装を共通化できるかは未検証。

## 目標

`image/barcode` が対応形式の BDF Path / Object を生成し、`image/rowenc` が PNG / TIFF を行単位で書き出す。

## 対象外

QR（`moon-qrcode` で既に実装済み）。

## 提案する方針

`form/pdfme` のバーコード実装を `image/barcode` に抽出し、`form/pdfme` から参照する。`image/rowenc` は行エンコーダとして独立に移植する。

## 受け入れ条件

- [ ] `image/barcode` が各形式の BDF Path / Object を返す
- [x] `image/rowenc` が行をエンコードする
- [ ] `form/pdfme` が新しい `image/barcode` を使う
- [x] `moon test --target js`、`--target wasm-gc`、`--target native` が green

## テスト計画

- `moon test --target js`
- `moon test --target wasm-gc`
- `moon test --target native`
- 上流 fixture のバーコードを変換する

## リスク

`form/pdfme` の既存実装を壊す可能性がある。先にテストで固定してから抽出する。

## 変更履歴

`CHANGES.md` impact: yes

## 注記

上流の行数は `image/barcode` 1,356 と `image/rowenc` 930 の合計 2,286。

## 2026-11-13 Code 39 スライス

- `image/barcode` に Code 39 のモジュール、矩形、BDF Path / Object を追加する。quiet zone、開始・停止文字、無効入力、8192 bytes 上限を upstream 固定版に合わせる。
- EAN・Code 128・ITF など他の形式、barcode MARK、rowenc、`form/pdfme` の共通化は未実装のまま。この issue は open を維持する。PDFMe の既存描画と入力規則は変更しない。
- 上流 `shibukawa/bdf` 固定 `a5e4d7a6b202cfe73de44b0be51f6fb86cd8ee22` は MIT（`licenses/Shibukawa-bdf.txt`）。Code 39 とオブジェクト出力について適用し、全体の barcode API 移植完了は主張しない。
- 安全な描画境界として、上流が倍率に使う負の幅・高さは拒否し、正の幅でも float32 のモジュール幅が 0 にアンダーフローする場合はエラーとする。幅・高さが 0 の縮退オブジェクトは許可する。

## 2026-11-15 ITF スライス

- `image/barcode` に ITF と ITF-14 を追加。奇数桁のゼロ埋め、ITF-14 の検査数字の生成・検証、quiet zone と BDF パスを提供する。上流 `a5e4d7a6` の実行結果を固定ベクタとして比較する。
- `moon check image/barcode` と `moon test image/barcode` は js / wasm-gc / native の各ターゲットで成功し、テストは各 11 件成功。`moon info image/barcode --target js` に公開型の差分はなかった。
- 描画座標の有限値検査を `is_nan` / `is_inf` で表現し、利用中の MoonBit toolchain でも既存の非有限値拒否を保つ。
- Code 128 等、barcode MARK、rowenc、`form/pdfme` の共通化は残るため、この Issue は open のままとする。PDFMe の既存入力規則や描画は変更しない。

## 2026-11-15 NW-7 スライス

- NW-7 / Codabar の数字・記号と A–D guard、既定 guard、quiet zone を追加。上流 `a5e4d7a6` の実行結果と BDF object を検証する。
- `moon test image/barcode` は js / wasm-gc / native の各ターゲットで 13 件成功。

## 2026-11-15 EAN / UPC スライス

- EAN-13（JAN）・EAN-8・UPC-A のバー列、GTIN 検査数字の生成・検証、format ごとの quiet zone を追加。上流 `a5e4d7a6` の実行結果を固定ベクタとして比較する。
- `moon check image/barcode` と `moon test image/barcode` は js / wasm-gc / native の各ターゲットで成功し、テストは各 15 件成功。
- 上流の既定描画にはバーの下に可読数字があるが、この実装の BDF path / object はバーだけを出力する。数字の描画は未実装であり、Issue 完了条件に含めて追跡する。

## 2026-11-15 Code 128 / GS1-128 スライス

- Code 128 の A/B/C コードセット切替と検査文字、GS1-128 の FNC1 と可変長フィールド区切りを追加した。上流 `a5e4d7a6` の固定モジュール列と最大 8192 bytes の検査文字を比較した。
- `moon test image/barcode` は js / wasm-gc / native の各ターゲットで 17 件成功。`moon info image/barcode --target js` で公開型の差分はなかった。
- GS1 の括弧付き識別子は構文と空データを検査するが、上流と同様にすべての AI の桁数や内容を検証しない。
- EAN / UPC の可読数字、barcode MARK、rowenc、および `form/pdfme` の共通化は未実装のため Issue は open に保つ。

## 2026-11-15 BARCODE MARK スライス

- 対応済み各形式の symbol に MARK payload と、既存 object への MARK + fill path を追加した。EAN / UPC は現状の bars-only 描画に合わせて `noText: true` とし、テキストが JSON で含まれることを明示する。
- `moon test image/barcode` は js / wasm-gc / native 各 20 件成功。全形式の正規化した kind / text、quiet、EAN の noText、MARK とパスの命令順、不正な矩形での object 非変更を検証した。
- MARK の読み取り・再生成、EAN / UPC の可読数字、rowenc、`form/pdfme` 共通化は残るため、この Issue は open のままとする。

## 2026-11-15 BARCODE MARK 読み取りスライス

- 実装済み線形形式の MARK を検証・解析し、記録された quiet zone 等から同じモジュール列を再生成する。未対応の可読数字を必要とする EAN / UPC の再生成は明示的に拒否する。
- MARK payload の上限は upstream と同じ 16,640 UTF-8 bytes。JSON エスケープで上限を超える場合は書き込み前に拒否する。js / wasm-gc / native の各 23 テストが成功。EAN / UPC の数字、rowenc、`form/pdfme` 共通化は未実装のため open を維持する。

## 2026-11-15 EAN / UPC の可読数字スライス

- EAN-13 / EAN-8 / UPC-A の既定描画に、M PLUS 1p の SIL OFL 1.1 アウトラインによる可読数字を追加した。`no_text=true` でバーだけを描画し、MARK の noText を保持する。ライセンスは `licenses/MPLUS-OFL.txt`。
- 上流 `a5e4d7a6` の各形式と bars-only の path 全命令・float32 座標の固定ハッシュ、および MARK 往復を比較する。極小サイズで数字スケールがゼロになる描画は拒否する。
- `moon test image/barcode` は js / wasm-gc / native の各 25 件成功。rowenc と `form/pdfme` の共通化は未実装のため open を維持する。

## 2026-11-15 行単位 TIFF スライス

- `image/rowenc` に同期 sink へヘッダーと各行を順に書く非圧縮 TIFF を追加。RGBA は premultiplied alpha、Gray は 8-bit、Bilevel は gray の 128 閾値で出力する。画像全体は保持しない。
- 上流 `a5e4d7a6` の 3 種の TIFF バイト列と比較し、複数回の行書き込み、サイズ不整合、不完全な画像、sink エラーと close を検証する。js / wasm-gc / native の各 3 テストが成功。PNG、圧縮、paletted input、`form/pdfme` 共通化は残るため open を維持する。

## 2026-11-15 行単位 PNG スライス

- `image/rowenc` にストリーミング zlib 圧縮の PNG を追加。premultiplied RGBA の非乗算化、gray、閾値白黒と 0/1 indexed 白黒、DPI、圧縮レベル 1–9 を扱う。TIFF にも 0/1 indexed 白黒を追加した。
- PNG は None filter の逐次圧縮で、upstream の並列 filtering や同一バイト出力は保証しない。js / wasm-gc / native の各 9 テストが成功。独立した pngjs で各形式の画素、CRC、DPI を確認し、TIFF は上流バイト列に加えて Go の TIFF decoder で画素を確認した。
- `form/pdfme` のバーコード描画共通化は残るため open を維持する。

## 2026-11-15 PDFMe 共通化スライス

- PDFMe の Code 39、Code 128、EAN-13、EAN-8、UPC-A のうち、従来のバー列と入力規則が一致する入力で共有 encoder を使用する。アスタリスク、長い Code 39、Code 128 の別コードセット、GTIN の不正な既存検査数字などは従来経路を維持する。
- 変更前の BDF 全体の固定 SHA-256 と照合し、全 Code 39 文字、小文字、特殊な framing、Code 128 の切替有無、GTIN の検査数字の有無・不正値を確認する。入力エラーも維持する。
- `moon test form/pdfme` は js / wasm-gc / native 各 41 件成功。ITF / NW-7 / GS1 などには PDFMe と共有 encoder の幅、guard、入力規則の差が残る。その他 PDFMe 固有形式も含めた共通化は未完了のため、この Issue は open を維持する。

## 2026-11-15 GS1-128 の共通化

- PDFMe が従来使用する Code Set B の FNC1・検査文字を含む全モジュールと共有 encoder の結果が完全一致する場合、共有 encoder で描画する。コードセット自動切替や AI の解釈が異なる場合、従来経路に戻して既存の表示と入力規則を維持する。
- 変更前の BDF 全体の SHA-256 を固定し、短い AI、複数 AI、数値圧縮、括弧なし、空入力を比較する。共有経路が実際に選ばれる例と、出力が異なるため従来経路へ戻る例も検証する。ITF、NW-7、PDFMe 固有形式などは未完了のため Issue は open を維持する。
- `moon test form/pdfme` は js / wasm-gc / native 各 44/44 成功。同じ幅でも内容が異なるバー列は一致と誤認しない。

## 2026-11-17 Code 93 の共有 API

- `image/barcode` に基本 Code 93（数字、大文字英字、`- . space $ / + %`）を追加。C は重み 1–20、K は C を含め重み 1–15 とし、固定 ZXing パターン表・計算と照合する。拡張 ASCII は対象外。既存の 8192 bytes 上限、quiet zone、Path/Object、BARCODE MARK の往復を適用する。
- PDFMe は既存の大文字化と 1 モジュール単位の矩形を維持する。既存の K は重み 1–20 のため長い入力で標準と異なる。全モジュールが同じ場合だけ共有 symbol を使い、それ以外は従来出力を保持する。既存入力・エラー・BDF ハッシュの回帰を固定する。
- ITF は比率 1:3 と 2:5、NW-7 は guard 等のパターンに差があり、常時 fallback の共通化は追加しない。Code 93 も full ASCII は未対応で、他の PDFMe 固有形式の共通化などが残るため本 issue は open を維持する。
- `moon test image/barcode form/pdfme` は js / wasm-gc / native 各 75/75 成功。7 ケースの変更前 BDF ハッシュ、短入力の共有経路、長入力の fallback、同幅・異内容の拒否、8192 bytes 境界、MARK/描画の往復を検証した。コード固定 HEAD `8d662a67` で全 repository の MoonBit check/test/build を3targetすべて実行し成功。テスト件数は js 3723、wasm-gc 3638、native 3636（全件成功）。ブラウザー/配布/actrun の全ゲートは今回未実行。
- 固定 BDF upstream `a5e4d7a6` の `Kinds` に Code 93 はなく、今回の追加は既存 PDFMe 形式を共通 API に拡張したもの。上流 Code 93 実装の移植完了とは主張しない。
- 既存 PDFMe の長入力 K=20 は標準 K=15 に対する未修正の互換性不具合として残る。本変更は既存利用者の出力を維持するため修正しない。標準への切替は別途互換性方針を決めて対応する。
- BDF 全体 SHA-256 は変更前 `b43db35e` で7入力（短文・小文字・14/15文字・26文字・記号・空）から採取し、`form/pdfme/code93_compat_wbtest.mbt` に固定。変更後の値から期待値を作り直していない。


## 2026-11-18 UPC-E / MSI 共有 API スライス

- UPC-E のNS0/1、6桁body・7桁NS+body・検証済み8桁、全展開分岐、check計算/検証を追加。text/MARKは8桁へ正規化する。quiet既定は左9/右7、`no_text=false` は既存EAN/UPCのM PLUS数字アウトライン描画を再利用する。独立した上流UPC-E可読数字レイアウトを移植したとの主張ではない。
- MSIは非空ASCII数字の **checksum無し** 方式のみ追加。Mod10/11等は未対応で、非空levelを指定したMARKの再生成は拒否する。MAX_TEXT8192、quiet、Path/Object/MARK往復と不正描画時の無変更を検証。
- 固定bwip-js4.7.0/BWIPPの独立418module rows（UPC-E400/MSI18）に一致。入力の6桁adapter、末尾空白・空MSIの拒否というoracleとの差を [再現手順](../../compat/barcode/upce-msi/README.md) に明記。固定BDF上流にUPC-E/MSIは無いため、移植完了ではなく既存PDFMe形式への共有API拡張。
- PDFMeは全modulesが同じ場合のみ共通化。NS1の正規check入力、MSI0–7には実共有例がある。NS0、指定check不正、MSI8/9は旧経路を維持。変更前base `287ae8b5` で15 BDF SHA256を採取して固定し、変更後期待値の再作成はしていない。
- 未解決の既存PDFMe互換性バグ：UPC-EはNS0のparity逆転・指定check未検証、MSI8/9は誤pattern。旧出力を保持しただけで正しいと扱わない。既存Code93 K20同様、修正には別途互換性方針が必要。ITF/NW7の比率・guard差などを含む全共通化は未完了のため、本issueはopenを維持する。
- 固定実装 `29eef1c5` のscoped3targetは各502/502 PASS（既存Code93/basic/full-ASCIIを含む）。固定29eef1c5で全repositoryのcheck/test/buildを3target一度ずつ実行し、9コマンド成功。test件数はJS7686、wasm-gc7598、native7596（すべて成功）。配布・ブラウザー・npmリリースの全ゲートは今回未実施。独立受入でも3target各502、418oracle rowsと旧15hashを照合した。

## 2026-11-22 トリアージおよび PR #282 レビュー・再検証

- **PR #282 (`feat/20261122-pdfme-msi-standard-opt-in`, `daa30b32` -> `main` `6c83b751` マージ済み) 読み取り専用レビュー**:
  - `format: "msi-standard"` を opt-in 経路として追加し、`@barcode.encode("msi", value, quiet=0)` によりチェックサムなし標準 MSI（1〜256 ASCII 数字、前後 10 モジュール quiet zone、不透明白背景＋黒バー、背景色・枠線・不透明度を非継承、空文字列時は無描画）を実装。
  - `Float::from_double(right_edge - left.to_double())` と `drawn_right != right_edge` による module 境界崩壊・Float32 精度落ち拒否が機能しており、既存の `msi`（8/9 誤パターン互換維持）や他形式・大文字小文字バリアントへの退行リスクはない。`CHANGES.md`・`docs/port-status.md` への記載もコードと一致する。
  - ソース上の重大欠陥は未検出であり、`6c83b751` として `main` に統合済み。
- **3 ターゲット再検証（`main` `6c83b751`, `moon 0.1.20261119` / `moonc v0.10.22+124d61d05`）**:
  - `moon test -p f4ah6o/bdf/image/barcode -p f4ah6o/bdf/image/rowenc -p f4ah6o/bdf/form/pdfme` を実行し、`js` / `wasm-gc` / `native` の 3 ターゲットすべてで **513/513 PASS**（`msi_standard_wbtest.mbt` を含む）。
- **完了境界の残論点**: `image/barcode` と `image/rowenc` の移植自体は主要範囲が完了済み。親 issue を `done` にするには、(a) PR #282 等の opt-in 方式を許容して「旧 PDFMe 互換バグ（Code 93 K=20・UPC-E NS0・MSI 8/9・ITF 比率・NW-7 guard）の標準移行」を別互換方針 issue へ分離するか、(b) 破壊的変更で全面共通化するかの判断が残るため open を維持する。
