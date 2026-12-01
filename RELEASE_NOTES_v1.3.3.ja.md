# Text+ Style Gallery v1.3.3

[English](https://github.com/tetsutaroh0/DaVinci-Resolve-TextPlus-Style-Gallery/blob/main/RELEASE_NOTES_v1.3.3.md) | **日本語**

v1.3.3 では、スタイルを適用しても文字の位置が動かないようにしました。初期設定では、適用先クリップのアンカーと揃え（Anchor / Justify）がそのまま残ります。

## 新機能

- Apply To の下に **Apply alignment (Anchor / Justify)** のチェックボックスを追加しました。
  - **オフ（初期値）：** 適用先クリップの H / V アンカーと揃えを残すため、文字の位置は変わりません。
  - **オン：** スタイルに保存された位置合わせも適用します（従来の動作）。
  - この設定は次回起動時にも引き継がれます。

[Issue #1](https://github.com/tetsutaroh0/DaVinci-Resolve-TextPlus-Style-Gallery/issues/1) への対応です。

## シェーディングのレベルとラウンド

ボーダー塗り／ボーダーアウトラインの **レベル**（テキスト／行／単語／文字）、**ラウンド**、**延長（横／縦）** はキャプチャ・適用されます。これは v1.1.0 からの動作で、今回のリリースでも改めて確認しました。v1.0.x でキャプチャしたスタイルにはこれらの値が入っていないため、キャプチャし直してください。

## 互換性

- 既存のスタイルライブラリ（`textplus_styles_10x10_lua.json`）はそのまま読み込めます。位置合わせの値はこれまでどおり保存されるので、あとからオプションをオンにすれば適用されます。
- 適用先の `StyledText` と、レイアウト・位置に関する値は従来どおり保持されます。

## インストール

下の `TextPlus_Style_Gallery.lua` をダウンロードし、Fusion の `Scripts/Utility` フォルダーにある旧バージョンと置き換えてください。フォルダーの場所は [README（日本語）](https://github.com/tetsutaroh0/DaVinci-Resolve-TextPlus-Style-Gallery/blob/main/README.ja.md) をご覧ください。
