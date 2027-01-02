// ポップアップメニュー共通コンポーネント（左アイコン ＋ ラベル ＋ 右トグル）。

import 'dart:async';

import 'package:flutter/semantics.dart' show SemanticsRole;
import 'package:material_ui/material_ui.dart';

import '../theme.dart';

const double _itemHeight = 42.0;
const double _horizontalPadding = 14.0;
const double _hoverInset = 6.0;
const double _itemInnerHorizontalPadding = _horizontalPadding - _hoverInset;

/// ポップアップメニュー項目の共通レイアウト定数。
abstract final class SardryPopupMenu {
  /// 危険操作の前の区切り線の高さ。
  static const double dividerHeight = 12.0;

  /// メニュー幅の制約。
  static const BoxConstraints constraints = BoxConstraints(
    minWidth: 240,
    maxWidth: 380,
  );
}

/// メニュー内に置く 36 × 20 px のコンパクトトグル。
class SardryMenuToggleSwitch extends StatelessWidget {
  const SardryMenuToggleSwitch({
    super.key,
    required this.value,
    this.enabled = true,
  });

  final bool value;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final Color trackColor;
    final Color thumbColor;
    final Border? border;
    if (!enabled) {
      trackColor = colors.border;
      border = Border.all(color: colors.border, width: 1.2);
      thumbColor = colors.textDim;
    } else if (value) {
      trackColor = colors.accentBright;
      border = null;
      thumbColor = colors.onAccent;
    } else {
      trackColor = colors.input;
      border = Border.all(color: colors.borderStrong, width: 1.2);
      thumbColor = colors.textMuted;
    }

    return ExcludeSemantics(
      child: AnimatedContainer(
        width: 36,
        height: 20,
        duration: const Duration(milliseconds: 160),
        curve: Curves.easeOutCubic,
        padding: const EdgeInsets.all(3),
        decoration: BoxDecoration(
          color: trackColor,
          borderRadius: MvRadius.brPill,
        ),
        // 枠線は前景で描画し、レイアウト（つまみの内側余白 3px）に影響させない。
        // ON でも非 null の BoxDecoration を渡して要素ツリーの構造を保ち、
        // 切り替え時に子の AnimatedAlign が再生成されないようにする。
        foregroundDecoration: BoxDecoration(
          borderRadius: MvRadius.brPill,
          border: border,
        ),
        child: AnimatedAlign(
          alignment: value ? Alignment.centerRight : Alignment.centerLeft,
          duration: const Duration(milliseconds: 160),
          curve: Curves.easeOutCubic,
          child: AnimatedContainer(
            width: 14,
            height: 14,
            duration: const Duration(milliseconds: 160),
            curve: Curves.easeOutCubic,
            decoration: BoxDecoration(
              color: thumbColor,
              shape: BoxShape.circle,
            ),
          ),
        ),
      ),
    );
  }
}

/// アクション項目・トグル項目で共有するメニュー 1 行のレイアウト。
class _SardryPopupMenuRow extends StatelessWidget {
  const _SardryPopupMenuRow({
    required this.icon,
    required this.label,
    required this.iconColor,
    required this.labelColor,
    this.fontWeight = FontWeight.w500,
    required this.height,
    required this.enabled,
    required this.onTap,
    this.trailing,
  });

  final IconData icon;
  final String label;
  final Color iconColor;
  final Color labelColor;
  final FontWeight fontWeight;
  final double height;
  final bool enabled;
  final VoidCallback? onTap;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final resolvedIconColor = enabled
        ? iconColor
        : iconColor.withValues(alpha: 0.38);
    final resolvedLabelColor = enabled
        ? labelColor
        : labelColor.withValues(alpha: 0.38);
    final labelText = Text(
      label,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        fontSize: 13.5,
        fontWeight: fontWeight,
        color: resolvedLabelColor,
      ),
    );

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: _hoverInset),
      child: InkWell(
        onTap: enabled ? onTap : null,
        canRequestFocus: enabled,
        hoverColor: colors.hover,
        borderRadius: MvRadius.brSm,
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: height),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: _itemInnerHorizontalPadding,
            ),
            child: Row(
              children: [
                SizedBox(
                  width: 20,
                  child: Center(
                    child: Icon(icon, size: 18, color: resolvedIconColor),
                  ),
                ),
                const SizedBox(width: 12),
                if (trailing != null)
                  Expanded(child: labelText)
                else
                  Flexible(child: labelText),
                if (trailing != null) ...[const SizedBox(width: 16), trailing!],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 左アイコン ＋ ラベルの通常アクション / 危険アクション項目。
///
/// タップするとメニューを閉じ、[value] を返す。
class SardryPopupMenuActionItem<T> extends PopupMenuEntry<T> {
  const SardryPopupMenuActionItem({
    super.key,
    required this.value,
    required this.icon,
    required this.label,
    this.active = false,
    this.danger = false,
    this.enabled = true,
    this.trailingText,
  });

  final T value;
  final IconData icon;
  final String label;

  /// 適用済み状態（例: 切り抜き済み）としてアイコンをアクセント色にする。
  final bool active;

  /// 危険操作としてアイコン・ラベルを危険色にする。
  final bool danger;

  final bool enabled;

  /// 右端に控えめに表示する現在状態ラベル（例: メンション / ミュート）。
  final String? trailingText;

  @override
  double get height => _itemHeight;

  @override
  bool represents(T? value) => value == this.value;

  @override
  State<SardryPopupMenuActionItem<T>> createState() =>
      _SardryPopupMenuActionItemState<T>();
}

class _SardryPopupMenuActionItemState<T>
    extends State<SardryPopupMenuActionItem<T>> {
  void _handleTap() {
    Navigator.pop<T>(context, widget.value);
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final iconColor = widget.danger
        ? colors.danger
        : widget.active
        ? colors.accentText
        : colors.textMuted;
    final labelColor = widget.danger ? colors.danger : colors.text;
    final trailingText = widget.trailingText;

    return MergeSemantics(
      child: Semantics(
        role: SemanticsRole.menuItem,
        enabled: widget.enabled,
        button: true,
        child: _SardryPopupMenuRow(
          icon: widget.icon,
          label: widget.label,
          iconColor: iconColor,
          labelColor: labelColor,
          height: widget.height,
          enabled: widget.enabled,
          onTap: _handleTap,
          trailing: trailingText == null
              ? null
              : Text(
                  trailingText,
                  maxLines: 1,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: widget.active
                        ? FontWeight.w600
                        : FontWeight.w500,
                    color: widget.active ? colors.accentText : colors.textMuted,
                  ),
                ),
        ),
      ),
    );
  }
}

/// トグル項目の値変更コールバック。
///
/// 変更を受理した場合は `true`、拒否した場合は `false` を返す。
/// 非同期処理の完了後に受理可否を返すこともできる。
typedef SardryPopupMenuToggleChanged = FutureOr<bool> Function(bool value);

/// 左アイコン ＋ ラベル ＋ 右トグルの項目。
///
/// [PopupMenuEntry] を直接継承し、タップしてもメニューを閉じずに切り替える。
class SardryPopupMenuToggleItem<T> extends PopupMenuEntry<T> {
  const SardryPopupMenuToggleItem({
    super.key,
    required this.icon,
    required this.label,
    required this.value,
    required this.onChanged,
    this.enabled = true,
    this.height = _itemHeight,
  });

  final IconData icon;
  final String label;
  final bool value;
  final SardryPopupMenuToggleChanged onChanged;
  final bool enabled;

  @override
  final double height;

  @override
  bool represents(T? value) => false;

  @override
  State<SardryPopupMenuToggleItem<T>> createState() =>
      _SardryPopupMenuToggleItemState<T>();
}

class _SardryPopupMenuToggleItemState<T>
    extends State<SardryPopupMenuToggleItem<T>> {
  late bool _value = widget.value;
  bool _busy = false;

  @override
  void didUpdateWidget(covariant SardryPopupMenuToggleItem<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.value != oldWidget.value) {
      _value = widget.value;
    }
  }

  void _handleTap() {
    if (!widget.enabled || _busy) return;
    final next = !_value;
    FutureOr<bool> result;
    try {
      result = widget.onChanged(next);
    } catch (_) {
      return;
    }
    if (result is bool) {
      if (result) setState(() => _value = next);
      return;
    }
    unawaited(_awaitToggle(result, next));
  }

  Future<void> _awaitToggle(Future<bool> pending, bool next) async {
    _busy = true;
    bool accepted;
    try {
      accepted = await pending;
    } catch (_) {
      accepted = false;
    } finally {
      _busy = false;
    }
    if (!accepted || !mounted) return;
    setState(() => _value = next);
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;

    return Semantics(
      role: SemanticsRole.menuItem,
      button: true,
      label: widget.label,
      toggled: _value,
      enabled: widget.enabled,
      onTap: widget.enabled ? _handleTap : null,
      excludeSemantics: true,
      child: _SardryPopupMenuRow(
        icon: widget.icon,
        label: widget.label,
        iconColor: _value ? colors.accentText : colors.textMuted,
        labelColor: _value ? colors.textStrong : colors.text,
        fontWeight: _value ? FontWeight.w600 : FontWeight.w500,
        height: widget.height,
        enabled: widget.enabled,
        onTap: _handleTap,
        trailing: SardryMenuToggleSwitch(
          value: _value,
          enabled: widget.enabled,
        ),
      ),
    );
  }
}
