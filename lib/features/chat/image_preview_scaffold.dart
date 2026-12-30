// 添付画像プレビューの共通ルート起動・ショートカット・上下スワイプクローズ。

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import 'image_preview_logic.dart';

/// 透過ルートで添付画像プレビューを開く。
Future<void> pushImagePreviewRoute(
  BuildContext context, {
  required String routeName,
  required WidgetBuilder builder,
}) {
  final route = ModalRoute.of(context);
  if (route == null || !route.isCurrent) return Future<void>.value();
  // プレビューを閉じた後に背後の入力欄へフォーカスが復元されて IME が
  // 再表示されないよう、テキスト入力にフォーカスがある場合だけ push 前に
  // 明示的にフォーカスを外す（Issue #226）。ボタン等のフォーカス履歴は
  // 消さない。
  final focus = FocusManager.instance.primaryFocus;
  if (focus != null &&
      focus.context?.findAncestorStateOfType<EditableTextState>() != null) {
    focus.unfocus();
  }
  return Navigator.of(context, rootNavigator: true).push<void>(
    PageRouteBuilder<void>(
      settings: RouteSettings(name: routeName),
      opaque: false,
      transitionDuration: const Duration(milliseconds: 150),
      reverseTransitionDuration: const Duration(milliseconds: 150),
      pageBuilder: (ctx, _, _) => builder(ctx),
      transitionsBuilder: (_, animation, _, child) =>
          FadeTransition(opacity: animation, child: child),
    ),
  );
}

/// 添付画像プレビューの共通シェル。
class ImagePreviewScaffold extends StatefulWidget {
  const ImagePreviewScaffold({
    super.key,
    required this.body,
    required this.topBarBuilder,
    required this.onClose,
    this.showTopBar = true,
    this.canVerticalDismiss = true,
    this.extraShortcuts = const {},
    this.overlays = const [],
  });

  final Widget body;
  final Widget Function(BuildContext context, VoidCallback onClose)
  topBarBuilder;
  final VoidCallback onClose;
  final bool showTopBar;
  final bool canVerticalDismiss;
  final Map<ShortcutActivator, VoidCallback> extraShortcuts;
  final List<Widget> overlays;

  @override
  State<ImagePreviewScaffold> createState() => _ImagePreviewScaffoldState();
}

class _ImagePreviewScaffoldState extends State<ImagePreviewScaffold> {
  final _contentKey = GlobalKey();
  double _dismissProgress = 0.0;
  bool _closing = false;

  @override
  void didUpdateWidget(covariant ImagePreviewScaffold oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.canVerticalDismiss && _dismissProgress != 0.0) {
      _dismissProgress = 0.0;
    }
  }

  void _handleClose() {
    if (_closing) return;
    _closing = true;
    widget.onClose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.escape): _handleClose,
        ...widget.extraShortcuts,
      },
      child: Focus(
        autofocus: true,
        child: Scaffold(
          backgroundColor: Colors.transparent,
          body: Stack(
            children: [
              Positioned.fill(
                child: IgnorePointer(
                  child: ColoredBox(
                    key: const ValueKey('imagePreview.backdrop'),
                    color: colors.background.withValues(
                      alpha: previewDismissBackdropOpacity(_dismissProgress),
                    ),
                  ),
                ),
              ),
              Positioned.fill(
                child: KeyedSubtree(
                  key: ValueKey<bool>(widget.canVerticalDismiss),
                  child: Dismissible(
                    key: const ValueKey('imagePreview.dismissible'),
                    direction: widget.canVerticalDismiss
                        ? DismissDirection.vertical
                        : DismissDirection.none,
                    resizeDuration: null,
                    onUpdate: (details) {
                      final next = details.progress;
                      if ((next - _dismissProgress).abs() > 0.01 ||
                          (next == 0.0 && _dismissProgress != 0.0)) {
                        setState(() => _dismissProgress = next);
                      }
                    },
                    onDismissed: (_) => _handleClose(),
                    child: Stack(
                      key: _contentKey,
                      children: [
                        Positioned.fill(child: widget.body),
                        Positioned(
                          top: 0,
                          left: 0,
                          right: 0,
                          child: IgnorePointer(
                            key: const Key('imagePreview.topBar.ignorePointer'),
                            ignoring: !widget.showTopBar,
                            child: AnimatedOpacity(
                              key: const Key('imagePreview.topBar.opacity'),
                              opacity: widget.showTopBar ? 1.0 : 0.0,
                              duration: const Duration(milliseconds: 180),
                              child: widget.topBarBuilder(
                                context,
                                _handleClose,
                              ),
                            ),
                          ),
                        ),
                        ...widget.overlays,
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
