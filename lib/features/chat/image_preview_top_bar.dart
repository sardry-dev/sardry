// 添付画像プレビューの上部固定バー。

import 'package:material_ui/material_ui.dart';

import '../../app/l10n.dart';
import '../../app/responsive.dart';
import '../../app/theme.dart';

/// プレビュー上部の固定バー（閉じる・ファイル情報・メニュー）。
class ImagePreviewTopBar extends StatelessWidget {
  const ImagePreviewTopBar({
    super.key,
    required this.title,
    required this.onClose,
    required this.menuButton,
    this.actions = const [],
    this.sizeText = '',
    this.pageLabel,
  });

  final String title;
  final VoidCallback onClose;
  final Widget menuButton;

  /// メニューボタンの直前に並べる任意の操作ボタン。
  final List<Widget> actions;
  final String sizeText;
  final String? pageLabel;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final compact = isCompactLayout(context);
    final l10n = context.l10n;
    final page = pageLabel;

    final closeButton = IconButton(
      key: const Key('imagePreview.close'),
      tooltip: l10n.commonClose,
      onPressed: onClose,
      visualDensity: VisualDensity.compact,
      icon: Icon(Icons.close, size: 20, color: colors.textStrong),
    );

    final children = <Widget>[
      closeButton,
      if (compact)
        Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: colors.textStrong,
                  ),
                ),
                if (_compactSubtitle(page, sizeText) case final subtitle?) ...[
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 11.5, color: colors.textMuted),
                  ),
                ],
              ],
            ),
          ),
        )
      else ...[
        if (page != null && page.isNotEmpty) ...[
          const SizedBox(width: 4),
          _TopBarPill(text: page),
        ],
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: colors.textStrong,
            ),
          ),
        ),
        if (sizeText.isNotEmpty) ...[
          const SizedBox(width: 8),
          _TopBarPill(text: sizeText),
        ],
      ],
      ...actions,
      menuButton,
    ];

    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.background.withValues(alpha: 0.94),
        border: Border(bottom: BorderSide(color: colors.border)),
      ),
      child: SafeArea(
        bottom: false,
        child: SizedBox(
          height: 56,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Row(children: children),
          ),
        ),
      ),
    );
  }

  static String? _compactSubtitle(String? page, String size) {
    final hasPage = page != null && page.isNotEmpty;
    final hasSize = size.isNotEmpty;
    if (hasPage && hasSize) return '$page ・ $size';
    if (hasPage) return page;
    if (hasSize) return size;
    return null;
  }
}

class _TopBarPill extends StatelessWidget {
  const _TopBarPill({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: colors.cardRaised,
        borderRadius: MvRadius.brPill,
        border: Border.all(color: colors.border),
      ),
      child: Text(text, style: TextStyle(fontSize: 11, color: colors.textSoft)),
    );
  }
}
