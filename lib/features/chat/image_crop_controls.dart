// 画像切り抜きダイアログの補助ウィジェット（枠・ヘッダー・縦横比ツールバー・フッター）。

import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:sardry_image_tools/sardry_image_tools.dart';

import '../../app/l10n.dart';
import '../../app/theme.dart';

const _applySpinner = SizedBox(
  width: 14,
  height: 14,
  child: CircularProgressIndicator(strokeWidth: 2),
);

/// 広幅は中央ダイアログ、狭幅はフルスクリーンで包む切り抜きダイアログ枠。
class CropDialogFrame extends StatelessWidget {
  const CropDialogFrame({
    super.key,
    required this.wide,
    required this.child,
    this.wideMaxHeight = 700.0,
  });

  final bool wide;
  final Widget child;
  final double wideMaxHeight;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    if (!wide) {
      return Dialog.fullscreen(
        backgroundColor: colors.card,
        child: SafeArea(
          minimum: const EdgeInsets.fromLTRB(14, 8, 14, 12),
          child: child,
        ),
      );
    }
    final media = MediaQuery.sizeOf(context);
    final height = math.min(
      math.max(0.0, media.height - 48.0),
      math.min(media.height * 0.9, wideMaxHeight),
    );
    return Dialog(
      backgroundColor: colors.card,
      surfaceTintColor: Colors.transparent,
      insetPadding: const EdgeInsets.all(24),
      constraints: const BoxConstraints(maxWidth: 920),
      shape: RoundedRectangleBorder(
        borderRadius: MvRadius.brCard,
        side: BorderSide(color: colors.border),
      ),
      child: SizedBox(
        width: double.infinity,
        height: height,
        child: Padding(padding: const EdgeInsets.all(16), child: child),
      ),
    );
  }
}

/// 切り抜きダイアログのタイトル・ファイル情報・閉じるボタン。
class CropDialogHeader extends StatelessWidget {
  const CropDialogHeader({
    super.key,
    required this.name,
    required this.preview,
    required this.onClose,
  });

  final String name;
  final ImageCropPreview? preview;
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final currentPreview = preview;
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(l10n.chatCropTitle, style: context.appText.section),
              if (currentPreview != null) ...[
                const SizedBox(height: 2),
                Text(
                  l10n.chatCropSubtitle(
                    name,
                    currentPreview.imageWidth,
                    currentPreview.imageHeight,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.appText.dim,
                ),
              ],
            ],
          ),
        ),
        IconButton(
          key: const Key('imageCrop.close'),
          tooltip: l10n.commonClose,
          onPressed: onClose,
          icon: const Icon(Icons.close, size: 18),
          color: context.appColors.textMuted,
          visualDensity: VisualDensity.compact,
        ),
      ],
    );
  }
}

/// 切り抜き後の出力サイズと形式を表示するテキスト。
class CropOutputLabel extends StatelessWidget {
  const CropOutputLabel({
    super.key,
    required this.controller,
    required this.formatLabel,
  });

  final ImageCropController controller;
  final String formatLabel;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) => Text(
        context.l10n.chatCropOutput(
          controller.outputWidth,
          controller.outputHeight,
          formatLabel,
        ),
        key: const Key('imageCrop.output'),
        style: context.appText.dim,
      ),
    );
  }
}

/// 切り抜きダイアログの広幅・狭幅アクションフッター。
class CropDialogFooter extends StatelessWidget {
  const CropDialogFooter({
    super.key,
    required this.wide,
    required this.wrap,
    required this.stacked,
    required this.applying,
    required this.canRevertOriginal,
    required this.outputLabel,
    required this.onApply,
    required this.onCancel,
    required this.onRevertOriginal,
  });

  final bool wide;
  final bool wrap;
  final bool stacked;
  final bool applying;
  final bool canRevertOriginal;
  final Widget outputLabel;
  final VoidCallback onApply;
  final VoidCallback onCancel;
  final VoidCallback onRevertOriginal;

  Widget _applyButton(BuildContext context) {
    final l10n = context.l10n;
    return FilledButton(
      key: const Key('imageCrop.apply'),
      onPressed: applying ? null : onApply,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (applying) ...[_applySpinner, const SizedBox(width: 8)],
          Text(l10n.chatCropApply),
        ],
      ),
    );
  }

  List<Widget> _secondaryButtons(BuildContext context) => [
    TextButton(
      key: const Key('imageCrop.cancel'),
      onPressed: applying ? null : onCancel,
      child: Text(context.l10n.commonCancel),
    ),
    if (canRevertOriginal)
      OutlinedButton(
        key: const Key('imageCrop.revertOriginal'),
        onPressed: applying ? null : onRevertOriginal,
        child: Text(context.l10n.chatCropRevertOriginal),
      ),
  ];

  @override
  Widget build(BuildContext context) {
    final secondary = _secondaryButtons(context);
    final apply = _applyButton(context);
    if (wide) {
      final buttons = [...secondary, apply];
      if (wrap) {
        return Wrap(
          alignment: WrapAlignment.end,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          runSpacing: 8,
          children: [outputLabel, ...buttons],
        );
      }
      return Row(
        children: [
          Expanded(child: outputLabel),
          const SizedBox(width: 12),
          for (var i = 0; i < buttons.length; i++) ...[
            if (i > 0) const SizedBox(width: 8),
            buttons[i],
          ],
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(width: double.infinity, child: apply),
        const SizedBox(height: 6),
        if (stacked || secondary.length == 1)
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = 0; i < secondary.length; i++) ...[
                if (i > 0) const SizedBox(height: 6),
                secondary[i],
              ],
            ],
          )
        else
          Row(
            children: [
              for (var i = 0; i < secondary.length; i++) ...[
                if (i > 0) const SizedBox(width: 8),
                Expanded(child: secondary[i]),
              ],
            ],
          ),
      ],
    );
  }
}

/// 縦横比プリセットとリセットボタンを横スクロールで並べるツールバー。
class CropRatioBar extends StatelessWidget {
  const CropRatioBar({super.key, required this.controller});

  final ImageCropController controller;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final options = <(CropAspectRatio, String, String)>[
      (CropAspectRatio.free, l10n.chatCropFree, 'free'),
      (CropAspectRatio.square, l10n.chatCropRatioSquare, 'square'),
      (CropAspectRatio.ratio4x3, l10n.chatCropRatio43, '4x3'),
      (CropAspectRatio.ratio16x9, l10n.chatCropRatio169, '16x9'),
      (CropAspectRatio.ratio3x4, l10n.chatCropRatio34, '3x4'),
      (CropAspectRatio.ratio9x16, l10n.chatCropRatio916, '9x16'),
    ];
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        return SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (final (ratio, label, id) in options) ...[
                _CropChip(
                  key: Key('imageCrop.ratio.$id'),
                  label: label,
                  selected: controller.aspectRatio == ratio,
                  onTap: () => controller.setAspectRatio(ratio),
                ),
                const SizedBox(width: 6),
              ],
              _CropChip(
                key: const Key('imageCrop.reset'),
                label: l10n.chatCropReset,
                selected: false,
                onTap: () {
                  controller.setAspectRatio(CropAspectRatio.free);
                  controller.reset();
                },
              ),
            ],
          ),
        );
      },
    );
  }
}

class _CropChip extends StatelessWidget {
  const _CropChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final shape = RoundedRectangleBorder(
      borderRadius: MvRadius.brPill,
      side: BorderSide(color: selected ? colors.accent : colors.border),
    );
    return Material(
      color: selected ? colors.accentSurface : colors.cardRaised,
      shape: shape,
      child: InkWell(
        customBorder: shape,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
              color: selected ? colors.accentText : colors.textSoft,
            ),
          ),
        ),
      ),
    );
  }
}
