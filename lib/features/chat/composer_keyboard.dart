// コンポーザ共通のキーボード操作処理。

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'chat_settings.dart';
import 'mention_list.dart';

/// 入力欄の選択範囲を [text] で置き換え、カーソルを挿入文字列の末尾へ移動する。
///
/// 選択範囲が無効な場合は末尾へ挿入する。composing はリセットされる。
void insertTextAtSelection(TextEditingController controller, String text) {
  final value = controller.value;
  final source = value.text;
  final selection = value.selection;
  final hasValidSelection =
      selection.isValid &&
      selection.start >= 0 &&
      selection.end <= source.length;
  final start = hasValidSelection ? selection.start : source.length;
  final end = hasValidSelection ? selection.end : source.length;
  controller.value = TextEditingValue(
    text: source.replaceRange(start, end, text),
    selection: TextSelection.collapsed(offset: start + text.length),
  );
}

/// 通常コンポーザと詳細入力画面で共有するキーイベント処理。
///
/// IME 変換中は一切横取りしない。メンション補完・送信キー・Esc・Ctrl+V の
/// 画像貼り付けを処理する。各アクションの具体的な挙動はコールバックで渡す。
KeyEventResult handleComposerKeyEvent({
  required KeyEvent event,
  required TextEditingController controller,
  required SendKeyMode sendKeyMode,
  required List<MentionCandidate> mentionCandidates,
  required int mentionIndex,
  required VoidCallback onNextMention,
  required VoidCallback onPreviousMention,
  required ValueChanged<MentionCandidate> onInsertMention,
  required VoidCallback onClearMentionCandidates,
  required VoidCallback onSend,
  required bool Function() onEscape,
  required VoidCallback onPasteImage,
  bool Function()? onArrowUpEmpty,
}) {
  if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
    return KeyEventResult.ignored;
  }
  // IME 変換中は変換確定 Enter や候補移動キーを横取りしない。
  final isComposing =
      controller.value.isComposingRangeValid &&
      !controller.value.composing.isCollapsed;
  if (isComposing) return KeyEventResult.ignored;

  final shift = HardwareKeyboard.instance.isShiftPressed;
  final ctrl =
      HardwareKeyboard.instance.isControlPressed ||
      HardwareKeyboard.instance.isMetaPressed;
  final alt = HardwareKeyboard.instance.isAltPressed;

  if (mentionCandidates.isNotEmpty) {
    if (event.logicalKey == LogicalKeyboardKey.arrowDown) {
      onNextMention();
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.arrowUp) {
      onPreviousMention();
      return KeyEventResult.handled;
    }
    if (!shift &&
        !ctrl &&
        !alt &&
        (event.logicalKey == LogicalKeyboardKey.enter ||
            event.logicalKey == LogicalKeyboardKey.numpadEnter ||
            event.logicalKey == LogicalKeyboardKey.tab)) {
      if (event is KeyDownEvent) {
        onInsertMention(mentionCandidates[mentionIndex]);
      }
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.escape) {
      onClearMentionCandidates();
      return KeyEventResult.handled;
    }
  }

  if (matchesSendKeyEvent(
    event: event,
    mode: sendKeyMode,
    isComposing: isComposing,
    shift: shift,
    ctrl: ctrl,
    alt: alt,
  )) {
    if (event is KeyDownEvent) onSend();
    return KeyEventResult.handled;
  }
  if (event.logicalKey == LogicalKeyboardKey.escape) {
    if (onEscape()) return KeyEventResult.handled;
  }
  if (ctrl && event.logicalKey == LogicalKeyboardKey.keyV) {
    onPasteImage();
    // テキストの貼り付けは TextField に任せる。
    return KeyEventResult.ignored;
  }
  if (event.logicalKey == LogicalKeyboardKey.arrowUp &&
      controller.text.isEmpty) {
    if (onArrowUpEmpty?.call() ?? false) return KeyEventResult.handled;
  }
  return KeyEventResult.ignored;
}
