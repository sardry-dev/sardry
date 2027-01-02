// 絵文字ピッカーの検索ヘッダー・連続追加バナー・上限通知。

import 'package:material_ui/material_ui.dart';

import '../../app/l10n.dart';
import '../../app/theme.dart';

class EmojiPickerSearchHeader extends StatelessWidget {
  const EmojiPickerSearchHeader({
    super.key,
    required this.controller,
    required this.focusNode,
    required this.query,
    required this.onChanged,
    required this.onClear,
    required this.showEditButton,
    required this.onEditDeck,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final String query;
  final ValueChanged<String> onChanged;
  final VoidCallback onClear;
  final bool showEditButton;
  final VoidCallback onEditDeck;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final l10n = context.l10n;
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: colors.border)),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 10),
        child: Row(
          children: [
            Expanded(
              child: Container(
                height: 36,
                decoration: BoxDecoration(
                  color: colors.input,
                  borderRadius: MvRadius.brMd,
                  border: Border.all(color: colors.border),
                ),
                child: TextField(
                  key: const Key('emojiPicker.search'),
                  controller: controller,
                  focusNode: focusNode,
                  onChanged: onChanged,
                  style: TextStyle(fontSize: 13, color: colors.text),
                  decoration: InputDecoration(
                    isDense: true,
                    border: InputBorder.none,
                    hintText: l10n.chatEmojiSearchHint,
                    hintStyle: TextStyle(
                      fontSize: 12.5,
                      color: colors.textMuted,
                    ),
                    prefixIcon: Icon(
                      Icons.search,
                      size: 16,
                      color: colors.textMuted,
                    ),
                    prefixIconConstraints: const BoxConstraints(
                      minWidth: 34,
                      minHeight: 34,
                    ),
                    suffixIcon: query.isEmpty
                        ? null
                        : IconButton(
                            key: const Key('emojiPicker.clearSearch'),
                            tooltip: l10n.chatEmojiClearSearch,
                            icon: Icon(
                              Icons.close,
                              size: 16,
                              color: colors.textMuted,
                            ),
                            onPressed: onClear,
                            visualDensity: VisualDensity.compact,
                            padding: EdgeInsets.zero,
                          ),
                    contentPadding: const EdgeInsets.symmetric(vertical: 10),
                  ),
                ),
              ),
            ),
            if (showEditButton) ...[
              const SizedBox(width: 8),
              Tooltip(
                message: l10n.chatEmojiDeckEditTitle,
                child: InkWell(
                  key: const Key('emojiPicker.editDeck'),
                  borderRadius: MvRadius.brMd,
                  onTap: onEditDeck,
                  child: Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: colors.input,
                      borderRadius: MvRadius.brMd,
                      border: Border.all(color: colors.border),
                    ),
                    child: Icon(
                      Icons.edit_outlined,
                      size: 16,
                      color: colors.textSoft,
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class EmojiDeckAddModeBanner extends StatelessWidget {
  const EmojiDeckAddModeBanner({super.key, required this.onBackToEdit});

  final VoidCallback onBackToEdit;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final l10n = context.l10n;
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 6, 8, 6),
      decoration: BoxDecoration(
        color: colors.accentSurface,
        border: Border(bottom: BorderSide(color: colors.border)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              l10n.chatEmojiDeckAddModeHint,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: colors.accentText,
              ),
            ),
          ),
          const SizedBox(width: 8),
          FilledButton(
            key: const Key('emojiPicker.addMode.backToEdit'),
            onPressed: onBackToEdit,
            style: FilledButton.styleFrom(
              backgroundColor: colors.accentBright,
              foregroundColor: colors.onAccent,
              visualDensity: VisualDensity.compact,
              padding: const EdgeInsets.symmetric(horizontal: 10),
              minimumSize: const Size(0, 28),
            ),
            child: Text(
              l10n.chatEmojiDeckBackToEdit,
              style: const TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class EmojiDeckLimitNotice extends StatelessWidget {
  const EmojiDeckLimitNotice({super.key, required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Semantics(
      liveRegion: true,
      child: Container(
        key: const Key('emojiPicker.notice'),
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: colors.dangerSurface,
          border: Border(bottom: BorderSide(color: colors.danger)),
        ),
        child: Row(
          children: [
            Icon(Icons.error_outline, size: 16, color: colors.danger),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                message,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: colors.textStrong,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
