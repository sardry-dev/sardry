// 詳細入力画面のモバイル / デスクトップフレーム。

import 'package:material_ui/material_ui.dart';

import '../../app/responsive.dart';
import '../../app/theme.dart';

/// 詳細入力画面の外枠。モバイルは全画面、デスクトップは中央モーダルで表示する。
class DetailedComposerFrame extends StatelessWidget {
  const DetailedComposerFrame({
    super.key,
    required this.onRequestClose,
    required this.child,
  });

  /// Android のシステム戻るなどで閉じる要求があったときに呼ばれる。
  final VoidCallback onRequestClose;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final Widget content;
    if (isCompactLayout(context)) {
      content = Scaffold(
        backgroundColor: colors.base,
        resizeToAvoidBottomInset: true,
        body: SafeArea(child: child),
      );
    } else {
      content = Scaffold(
        backgroundColor: colors.background.withValues(alpha: 0.72),
        resizeToAvoidBottomInset: true,
        body: SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) => Center(
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: 720,
                  maxHeight: constraints.maxHeight * 0.86,
                ),
                child: Material(
                  key: const Key('detailedComposer.modal'),
                  color: colors.card,
                  elevation: 12,
                  borderRadius: MvRadius.brCard,
                  clipBehavior: Clip.antiAlias,
                  child: child,
                ),
              ),
            ),
          ),
        ),
      );
    }

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        onRequestClose();
      },
      child: content,
    );
  }
}
