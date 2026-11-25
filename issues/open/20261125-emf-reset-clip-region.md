# EMF の描画範囲を既定値に戻す

Status: open
Model: unknown
Created: 2026-11-25
Updated: 2026-11-25
Branch: codex/fix-office-attachment-rendering

## 概要

空の領域を伴う `EMR_EXTSELECTCLIPRGN` の `RGN_COPY` を処理する。

## 背景

EMF は描画範囲を行ごとに設定することがある。PowerPoint は EMF をスライド画像として埋め込める。

## 問題

二つの互いに重ならない矩形を順に描く。最初の矩形をクリップに設定し、描画後に空の `EMR_EXTSELECTCLIPRGN` を発行する。次の矩形をクリップに設定して描画すると、二つのクリップが累積して後半の描画が消える。

## 目標

クリップのリセット後に指定した領域で文字や図形を描画する。

## 対象外

領域データを含む `EMR_EXTSELECTCLIPRGN` の合成処理。

## 提案する方針

空の領域と `RGN_COPY` の組み合わせで EMF の描画範囲をリセットする。埋め込み先の外側への描画を防ぐクリップは維持する。[MS-EMF](https://learn.microsoft.com/en-us/openspecs/windows_protocols/ms-emf/c6b9f4e6-27f6-4a4d-a383-c2daf5da11d9)

## 受け入れ条件

- [ ] 空の領域と `RGN_COPY` で既定の描画範囲に戻る。
- [ ] その後のクリップは通常どおり適用される。

## テスト計画

互いに重ならない二つのクリップとリセット命令を含む合成 EMF で BDF のクリップ操作を検査する。

## リスク

クリップをリセットする際、埋め込み先が指定したクリップまで解除すると描画がはみ出す。

## 変更履歴

`CHANGES.md` impact: yes

埋め込み EMF でクリップのリセット後に欠ける文字や図形を表示する。

## 注記

合成データで再現できる。
