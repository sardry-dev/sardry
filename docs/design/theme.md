# テーマと外観設定

設定「外観」で、外観モード（システム / ライト / ダーク）とカラーテーマを選べます。既定はシステム追従 + グリーンです。

## パレットと ThemeExtension

- 色トークンは `AppColorToken`（`lib/app/theme/app_color_token.dart`）の 28 トークンで管理します。各トークンが JSON キー・グループ・表示名・コントラスト基準を集約しています。
  - 面（`AppColorTokenGroup.surfaces`）: `background` `base` `card` `cardRaised` `input` `hover` `border` `borderStrong`
  - テキスト（`AppColorTokenGroup.text`）: `textStrong` `text` `textSoft` `textMuted` `textDim`
  - アクセント（`AppColorTokenGroup.accent`）: `accent` `accentBright` `accentGradientEnd` `accentText` `accentCode` `accentSurface` `accentSurfaceDeep` `onAccent`
  - ステータス（`AppColorTokenGroup.status`）: `danger` `dangerSurface` `warning` `info` `online` `idle`
  - 効果（`AppColorTokenGroup.effect`）: `shadow`（`#AARRGGBB` 可）
- `AppPalette` / `AppThemeDefinition` は `lib/app/theme/app_palette.dart`、`AppTypography` は `lib/app/theme/app_typography.dart` の Freezed の不変モデルです。`AppPalette` は `colorOf` / `withColor` / `fromJson` / `toJson` / `lerp` を `AppColorToken` 経由で提供します。
- `readableForegroundOn(background)` は白と濃色 `#14180A` のうちコントラスト比が高い前景色を返します（アバターや色スウォッチなど固定背景用）。
- `buildAppTheme(palette)` が `ThemeData` と `AppThemeData`（`ThemeExtension`）を生成します。ウィジェットからは `context.appColors` / `context.appText`（`context.appTheme`）で参照します。
- 組み込みテーマは `AppBuiltinThemes`（`lib/app/theme/app_builtin_themes.dart`）に `builtin.green`（既定）/ `builtin.pink` / `builtin.blue` / `builtin.orange` / `builtin.purple` / `builtin.gray` の 6 種があり、各テーマがダーク・ライト両方のパレットを持ちます。パレットの組み立ては `lib/app/theme/app_builtin_palette_builders.dart` に分離しています。

## テーマ定義 JSON

```json
{
  "schema": "sardry.theme",
  "version": 1,
  "id": "custom-sakura-1a2b3c",
  "name": "夜桜",
  "palettes": {
    "dark": { "background": "#151114", "...": "全 28 トークン" },
    "light": { "background": "#F4EEF1", "...": "全 28 トークン" }
  }
}
```

- 色は `#RRGGBB` または `#AARRGGBB`。
- `id` は `^[a-z0-9][a-z0-9._-]{0,63}$`、`name` は 1〜40 文字。
- 未知キーは無視し、必須キーの欠落・型不正・色形式不正は `AppThemeValidationException`（`FormatException` 互換）にします。
- インポートは既存 JSON スキーマ（`schema: "sardry.theme"` / `version: 1`）と互換です。
- 書き出しファイル名は `sardry-theme-<id>.json`（1 ファイル 1 テーマ）。読み込み時に組み込み ID（`builtin.*`）は `custom-<name>` に変換し、既存のカスタムテーマと衝突する場合は `-2`, `-3` … の連番で自動採番して、既存テーマを上書きしません。

## 保存と編集

- 設定は `SharedPreferences` の `theme_settings.v1` に JSON で保存します。`ThemeSettings` は Freezed、`ThemeSettingsNotifier` は `AsyncNotifier` で更新キューを直列化し、保存失敗時は状態と保存値をロールバックします（`lib/app/theme/theme_settings.dart`）。
- カスタムテーマは設定「外観」のカスタムテーマ節から新規作成・編集・複製・削除・JSON 書き出し・読み込みができます（`lib/features/settings/settings_appearance_section.dart` / `settings_theme_cards.dart`）。外観モード選択は `SettingsChoiceCard` を再利用します。
- エディタは Riverpod 化し、ファイルを分割しています。
  - `lib/app/theme/theme_editor_state.dart`: Freezed の `ThemeEditorState` / `ThemeEditorArgs`
  - `lib/app/theme/theme_editor_notifier.dart`: `themeEditorProvider`（`NotifierProvider.autoDispose.family`）
  - `lib/app/theme/theme_editor_page.dart`: ページ本体（`TextEditingController` 管理のみ）
  - `lib/app/theme/theme_color_picker_dialog.dart`: カラーピッカー（`flutter_colorpicker`）と色フィールド
  - `lib/app/theme/theme_contrast_summary.dart`: コントラスト警告サマリー
  - `lib/app/theme/theme_preview_card.dart`: ライブプレビューカード
- エディタではテーマ名、ダーク / ライトのタブ、主要 5 色と全 28 トークン、コントラスト警告、ライブプレビューを扱います。色はスウォッチをタップして `ColorPicker` を開いて編集します。エディタ行の hex 入力欄は削除済みで、ピッカーにも hex 入力はありません（`hexInputBar: false`）。`shadow` のみ alpha スライダーを有効にし、それ以外のトークンは不透明に固定します。プリセットからの選択にも対応しています。
- 「もう一方から生成」は `deriveOtherPalette`（`lib/app/theme/theme_generate.dart`）で HSL の明度反転とアクセント調整を決定的に行います。
- ファイル入出力は `ThemeFileService` / `ThemeFilePicker`（`lib/app/theme/theme_file.dart`）に分離し、`file_picker` を利用します。結果は Freezed の sealed union（`ThemeImportResult` / `ThemeExportResult` の success / cancelled / failure）で返します。
