// 詳細入力画面を閉じる前の破棄確認ダイアログ。

import 'package:material_ui/material_ui.dart';

import '../../app/l10n.dart';
import '../../app/theme.dart';

/// 入力中の内容を破棄して詳細入力画面を閉じるか確認する。
Future<bool?> showDetailedComposerDiscardDialog(BuildContext context) {
  return showDialog<bool>(
    context: context,
    builder: (_) => const DetailedComposerDiscardDialog(),
  );
}

/// 破棄確認ダイアログ本体。
class DetailedComposerDiscardDialog extends StatelessWidget {
  const DetailedComposerDiscardDialog({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final colors = context.appColors;
    return AlertDialog(
      title: Text(l10n.chatDetailedComposerDiscardConfirmTitle),
      content: Text(l10n.chatDetailedComposerDiscardConfirmBody),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: Text(l10n.commonCancel),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: colors.danger,
            foregroundColor: Theme.of(context).colorScheme.onError,
          ),
          onPressed: () => Navigator.pop(context, true),
          child: Text(l10n.chatDetailedComposerDiscardConfirmAction),
        ),
      ],
    );
  }
}
