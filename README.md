# 主要鋼材生成ジェネレーター (v0.9.0-beta)

**[インストール用ZIPをダウンロード / Download ZIP](https://github.com/Ryujiiwaizumi/Godot-SteelGenerator/raw/refs/heads/main/Godot-SteelGenerator-v0.9.0-beta.zip)**

SHA-256: `370b708e9eb35f2d511cd010a58fc56cf282c82d150acf7a98b5715e353056eb`


Godot 4.8 向けの主要鋼材3D生成アドオンです。断面と部材長を選び、施工手順の説明や現場の3D可視化に使える鋼材を生成します。

![全体概要](images/overview.png)

## 特徴

- **収録規格**: 全12種類・344件（[収録規格一覧.csv](収録規格一覧.csv)）
  - H形鋼 (40) / I形鋼 (7) / リップ溝形鋼 (43) / 不等辺山形鋼 (13) / 丸形鋼管 (39) / 丸鋼 (5) / 平鋼 (39) / 溝形鋼 (10) / 等辺山形鋼 (26) / 角形鋼管 (65) / 軽量溝形鋼 (47) / 鋼板 (10)
- **外観表現（リアル版）**: 表面処理 7種 × 使用状態 7種（`finish.gdshader` 使用）
- **配列配置**: `array_placer` と連携し、X/Y/Z軸方向への等間隔配列（最大1000本）に対応
- **エディタ操作**: プレビュー切替、生成・更新、削除、ノード内設定保存/復元、同位置複製（Undo/Redo対応）

## 導入手順（別プロジェクトへの導入）

> **注意**: 旧版との同居は禁止です。必ず新規またはクリーンな別プロジェクトへ導入してください。

1. `addons/steel48` と `addons/array_placer` を導入先プロジェクトの `res://addons/` へコピーします。
2. プロジェクトを再読み込みします。
   - 再読込後の3本描画例:

   ![再読込後の3本描画例](images/reload.png)
   - `addons/steel48` は `class_name 主要鋼材生成ジェネレーター` により自動登録されます（プラグイン有効化は不要）。
   - `addons/array_placer` は `plugin.cfg`（汎用配列配置ツール ArrayPlacer）を含みます。配列ツール単体をエディタ上で使う場合は「プロジェクト設定 > プラグイン」から有効化してください。
3. シーンに `主要鋼材生成ジェネレーター` ノードを追加して使用します。

## ドキュメント

- 操作方法・具体例・トラブル対策: [日本語操作マニュアル.md](日本語操作マニュアル.md)
- 収録規格一覧: [収録規格一覧.csv](収録規格一覧.csv)
- 権利・出典に関する注記: [NOTICE.md](NOTICE.md)
- ライセンス: [LICENSE](LICENSE)

## 重要な注意事項・免責

- Godot 4.8 の仮想マシン環境で検証しました。物理GPUでの表示は未検証です。
- 収録している寸法・質量は**モデリング用の参考値**であり、正確性・完全性の保証はありません。
- **構造計算・安全確認・設計図書・資材発注等の用途には使用禁止**です。
- [LICENSE](LICENSE)（MIT License）の適用対象は**自作コードのみ**です。第三者資料および寸法データは許諾対象外です。詳細は [NOTICE.md](NOTICE.md) を確認してください。

## English · Quick start

SteelGenerator for Godot 4.8 creates 3D steel members from 344 reference sizes across 12 families. Choose a section, set the length in millimetres, then select a finish and wear level. The interface is in Japanese.

1. Copy both folders inside `addons/` to a clean project's `res://addons/` and reload the project.
2. Add a `主要鋼材生成ジェネレーター` node and edit its properties in the Inspector.
3. To use the standalone array tool, enable ArrayPlacer in Project Settings → Plugins.

For visualization only. Dimensions and masses are approximate. Do not use for design, structural checks, procurement or safety decisions. The MIT license covers original code only. Reference data is excluded. See [NOTICE](NOTICE.md).
