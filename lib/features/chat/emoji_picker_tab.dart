// 下部タブの種類と選択状態。

import 'package:emoji_picker_flutter/emoji_picker_flutter.dart' show Category;

/// 下部タブの種類。
enum EmojiPickerTabKind { recents, deck, pack, category }

/// 選択中の下部タブ。
typedef EmojiPickerTab = ({
  EmojiPickerTabKind kind,
  String? packId,
  Category? category,
});

EmojiPickerTab recentsTab() =>
    (kind: EmojiPickerTabKind.recents, packId: null, category: null);

EmojiPickerTab deckTab() =>
    (kind: EmojiPickerTabKind.deck, packId: null, category: null);

EmojiPickerTab packTab(String packId) =>
    (kind: EmojiPickerTabKind.pack, packId: packId, category: null);

EmojiPickerTab categoryTab(Category category) =>
    (kind: EmojiPickerTabKind.category, packId: null, category: category);
