// 絵文字ピッカーの公開 API（pickEmoji）とレスポンシブ表示・3 モード管理。

import 'dart:async';
import 'dart:math' as math;

import 'package:emoji_picker_flutter/emoji_picker_flutter.dart' show Category;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/l10n.dart';
import '../../app/responsive.dart';
import '../../app/theme.dart';
import '../../app/widgets/mxc_image.dart';
import 'emoji_deck_settings.dart';
import 'emoji_item.dart';
import 'emoji_packs.dart';
import 'emoji_picker_grid.dart';
import 'emoji_picker_header.dart';
import 'emoji_picker_sections.dart';
import 'reaction_deck_editor.dart';

/// ピッカーの用途（本文へ挿入するか、リアクションキーを選ぶか）。
enum EmojiPickerMode { text, reaction }

/// 絵文字ピッカーを開く。選ばれた挿入テキスト（text）またはリアクションキー
/// （reaction）を返す。キャンセル時は null。
Future<String?> pickEmoji(
  BuildContext context, {
  EmojiCatalog? catalog,
  EmojiPickerMode mode = EmojiPickerMode.text,
  @visibleForTesting MxcImageBuilder? imageBuilder,
}) {
  final colors = context.appColors;
  final resolvedCatalog = catalog ?? EmojiCatalog.empty;
  Widget buildPanel() => EmojiPickerPanel(
    catalog: resolvedCatalog,
    mode: mode,
    imageBuilder: imageBuilder,
  );

  if (isCompactLayout(context)) {
    return showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: colors.card,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: MvRadius.card),
      ),
      builder: (sheetContext) {
        final media = MediaQuery.of(sheetContext);
        final height = math.min(media.size.height * 0.75, 540.0);
        final available = math.max(
          0.0,
          math.min(height, media.size.height - media.viewInsets.bottom),
        );
        return Padding(
          padding: EdgeInsets.only(bottom: media.viewInsets.bottom),
          child: SizedBox(
            key: const Key('emojiPicker.sheet'),
            height: available,
            child: ClipRRect(
              borderRadius: const BorderRadius.vertical(top: MvRadius.card),
              child: buildPanel(),
            ),
          ),
        );
      },
    );
  }

  return showDialog<String>(
    context: context,
    builder: (dialogContext) {
      final size = MediaQuery.sizeOf(dialogContext);
      final width = math.min(420.0, math.max(0.0, size.width - 32));
      final height = math.min(500.0, math.max(0.0, size.height - 32));
      return Dialog(
        backgroundColor: colors.card,
        shape: RoundedRectangleBorder(
          borderRadius: MvRadius.brCard,
          side: BorderSide(color: colors.border),
        ),
        clipBehavior: Clip.antiAlias,
        insetPadding: const EdgeInsets.all(16),
        child: SizedBox(
          key: const Key('emojiPicker.dialog'),
          width: width,
          height: height,
          child: buildPanel(),
        ),
      );
    },
  );
}

enum _PickerPhase { normal, editingDeck, addingToDeck }

class EmojiPickerPanel extends ConsumerStatefulWidget {
  const EmojiPickerPanel({
    super.key,
    required this.catalog,
    required this.mode,
    this.imageBuilder,
  });

  final EmojiCatalog catalog;
  final EmojiPickerMode mode;
  final MxcImageBuilder? imageBuilder;

  @override
  ConsumerState<EmojiPickerPanel> createState() => _EmojiPickerPanelState();
}

class _EmojiPickerPanelState extends ConsumerState<EmojiPickerPanel> {
  final _searchController = TextEditingController();
  final _searchFocus = FocusNode();
  _PickerPhase _phase = _PickerPhase.normal;
  EmojiPickerTab? _selectedTab;
  bool _userSelectedTab = false;
  String _query = '';
  EmojiItem? _hoveredItem;
  bool _showLimitNotice = false;

  @override
  void dispose() {
    _searchController.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  EmojiPickerTab _initialTab(EmojiDeckState deck) {
    if (deck.deck.isNotEmpty) return deckTab();
    if (deck.recents.isNotEmpty) return recentsTab();
    if (widget.catalog.packs.isNotEmpty) {
      return packTab(widget.catalog.packs.first.id);
    }
    return categoryTab(Category.SMILEYS);
  }

  void _selectTab(EmojiPickerTab tab) {
    _searchController.clear();
    setState(() {
      _selectedTab = tab;
      _userSelectedTab = true;
      _query = '';
      _hoveredItem = null;
      _showLimitNotice = false;
    });
  }

  void _onSearchChanged(String value) {
    setState(() {
      _query = value;
      _hoveredItem = null;
      _showLimitNotice = false;
    });
  }

  void _clearSearch() {
    _searchController.clear();
    setState(() {
      _query = '';
      _hoveredItem = null;
      _showLimitNotice = false;
    });
  }

  void _openEditor() {
    _searchController.clear();
    setState(() {
      _query = '';
      _phase = _PickerPhase.editingDeck;
      _selectedTab = deckTab();
      _userSelectedTab = true;
      _hoveredItem = null;
      _showLimitNotice = false;
    });
  }

  void _openAddMode() {
    _searchController.clear();
    setState(() {
      _query = '';
      _phase = _PickerPhase.addingToDeck;
      _selectedTab = deckTab();
      _userSelectedTab = true;
      _hoveredItem = null;
      _showLimitNotice = false;
    });
  }

  void _backToEdit() {
    setState(() {
      _phase = _PickerPhase.editingDeck;
      _hoveredItem = null;
      _showLimitNotice = false;
    });
  }

  void _closeEditor() {
    setState(() {
      _phase = _PickerPhase.normal;
      _selectedTab = deckTab();
      _userSelectedTab = true;
      _hoveredItem = null;
      _showLimitNotice = false;
    });
  }

  void _setHovered(EmojiItem? item) {
    if (_hoveredItem == item) return;
    setState(() => _hoveredItem = item);
  }

  Future<void> _toggleDeck(EmojiItem item) async {
    final result = await ref.read(emojiDeckProvider.notifier).toggleDeck(item);
    if (!mounted) return;
    setState(() => _showLimitNotice = result.limitReached);
  }

  Future<void> _addDefaults() async {
    final result = await ref
        .read(emojiDeckProvider.notifier)
        .addDefaultDeckItems();
    if (!mounted) return;
    setState(() => _showLimitNotice = result.limitReached);
  }

  Future<void> _onTapItem(EmojiItem item) async {
    if (_phase == _PickerPhase.addingToDeck) {
      await _toggleDeck(item);
      return;
    }
    final String? value;
    if (widget.mode == EmojiPickerMode.text) {
      value = item.resolveInsertText(widget.catalog);
      if (value == null) return;
    } else {
      value = item.reactionKey;
    }
    await ref.read(emojiDeckProvider.notifier).recordRecent(item);
    if (!mounted) return;
    Navigator.of(context).pop(value);
  }

  @override
  Widget build(BuildContext context) {
    final deckAsync = ref.watch(emojiDeckProvider);
    final deckState = deckAsync.value ?? const EmojiDeckState();
    final tab = _selectedTab ?? _initialTab(deckState);
    if (_selectedTab == null && !_userSelectedTab && deckAsync.hasValue) {
      final initial = _initialTab(deckState);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || _userSelectedTab || _selectedTab != null) return;
        setState(() {
          _selectedTab = initial;
          _hoveredItem = null;
          _showLimitNotice = false;
        });
      });
    }
    if (_phase == _PickerPhase.editingDeck) {
      return ReactionDeckEditor(
        catalog: widget.catalog,
        imageBuilder: widget.imageBuilder,
        onAdd: _openAddMode,
        onClose: _closeEditor,
      );
    }
    final hovered = _hoveredItem;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_phase == _PickerPhase.addingToDeck)
          EmojiDeckAddModeBanner(onBackToEdit: _backToEdit),
        if (_showLimitNotice)
          EmojiDeckLimitNotice(
            message: context.l10n.chatEmojiDeckLimitReached(
              kMaxReactionDeckEmojis,
            ),
          ),
        EmojiPickerSearchHeader(
          controller: _searchController,
          focusNode: _searchFocus,
          query: _query,
          onChanged: _onSearchChanged,
          onClear: _clearSearch,
          showEditButton: _phase == _PickerPhase.normal,
          onEditDeck: _openEditor,
        ),
        Expanded(
          child: MouseRegion(
            onExit: (_) => _setHovered(null),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: EmojiPickerSections(
                    catalog: widget.catalog,
                    deckState: deckState,
                    tab: tab,
                    query: _query,
                    normalMode: _phase == _PickerPhase.normal,
                    onEditDeck: _openEditor,
                    onOpenAddMode: _openAddMode,
                    onAddDefaults: () => unawaited(_addDefaults()),
                    tileBuilder: (context, item) =>
                        _tile(context, item, deckState),
                  ),
                ),
                EmojiPreviewBar(
                  item: hovered,
                  catalog: widget.catalog,
                  inDeck:
                      hovered != null &&
                      deckState.deck.any(
                        (e) => e.storageKey == hovered.storageKey,
                      ),
                  onToggleDeck: () {
                    final item = _hoveredItem;
                    if (item != null) unawaited(_toggleDeck(item));
                  },
                  imageBuilder: widget.imageBuilder,
                ),
              ],
            ),
          ),
        ),
        EmojiPickerTabBar(
          selectedTab: tab,
          onSelected: _selectTab,
          packs: widget.catalog.packs,
          imageBuilder: widget.imageBuilder,
        ),
      ],
    );
  }

  Widget _tile(BuildContext context, EmojiItem item, EmojiDeckState deckState) {
    final inDeck = deckState.deck.any((e) => e.storageKey == item.storageKey);
    return EmojiGridTile(
      key: Key('emojiPicker.tile.${item.storageKey}'),
      item: item,
      catalog: widget.catalog,
      textMode: widget.mode == EmojiPickerMode.text,
      disableUnavailable: _phase == _PickerPhase.normal,
      inDeck: inDeck,
      showDeckCheck: _phase == _PickerPhase.addingToDeck,
      imageBuilder: widget.imageBuilder,
      onTap: () => unawaited(_onTapItem(item)),
      onToggleDeck: () => unawaited(_toggleDeck(item)),
      onHoverChanged: (hovered) {
        if (hovered) _setHovered(item);
      },
    );
  }
}
