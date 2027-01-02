// リアクションデッキ（お気に入りパレット）と最近使った絵文字の永続化。

import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/logging.dart';
import 'emoji_item.dart';

part 'emoji_deck_settings.freezed.dart';

/// SharedPreferences の保存キー。
const _prefsKey = 'emoji_deck.v1';

/// リアクションデッキに登録できる最大件数。
const kMaxReactionDeckEmojis = 100;

/// 最近使った絵文字の最大件数。
const kMaxRecentEmojis = 24;

List<EmojiItem> _parseItems(Object? raw, int maxCount) {
  if (raw is! List || maxCount <= 0) return const [];
  final result = <EmojiItem>[];
  final seen = <String>{};
  for (final entry in raw) {
    if (result.length >= maxCount) break;
    final item = EmojiItem.tryFromJson(entry);
    if (item == null) continue;
    if (!seen.add(item.storageKey)) continue;
    result.add(item);
  }
  return result;
}

/// リアクションデッキと最近使った絵文字の状態。
@freezed
class EmojiDeckState with _$EmojiDeckState {
  const EmojiDeckState({this.deck = const [], this.recents = const []});

  factory EmojiDeckState.fromJson(Map<String, Object?> json) => EmojiDeckState(
    deck: _parseItems(json['deck'], kMaxReactionDeckEmojis),
    recents: _parseItems(json['recents'], kMaxRecentEmojis),
  );

  final List<EmojiItem> deck;
  final List<EmojiItem> recents;

  Map<String, Object?> toJson() => {
    'deck': [for (final item in deck) item.toJson()],
    'recents': [for (final item in recents) item.toJson()],
  };
}

/// デッキへの登録／解除を切り替える。
({List<EmojiItem> items, bool added, bool limitReached}) toggleDeckEmoji(
  List<EmojiItem> current,
  EmojiItem item, {
  int maxCount = kMaxReactionDeckEmojis,
}) {
  final key = item.storageKey;
  final existing = current.indexWhere((e) => e.storageKey == key);
  if (existing >= 0) {
    return (
      items: List<EmojiItem>.of(current)..removeAt(existing),
      added: false,
      limitReached: false,
    );
  }
  if (current.length >= maxCount) {
    return (
      items: List<EmojiItem>.of(current),
      added: false,
      limitReached: true,
    );
  }
  return (items: [...current, item], added: true, limitReached: false);
}

/// [oldIndex] の要素を取り除いて [newIndex] へ挿入する。
///
/// 範囲外や [oldIndex] == [newIndex] の場合は無変更のリストを返す。
List<EmojiItem> reorderDeckItems(
  List<EmojiItem> current,
  int oldIndex,
  int newIndex,
) {
  if (oldIndex < 0 ||
      oldIndex >= current.length ||
      newIndex < 0 ||
      newIndex >= current.length ||
      oldIndex == newIndex) {
    return List<EmojiItem>.of(current);
  }
  final list = List<EmojiItem>.of(current);
  final item = list.removeAt(oldIndex);
  list.insert(newIndex, item);
  return list;
}

/// [index] の要素を [delta] だけ前後へ移動する。
List<EmojiItem> moveDeckItemBy(List<EmojiItem> current, int index, int delta) {
  final target = index + delta;
  if (delta == 0 ||
      index < 0 ||
      index >= current.length ||
      target < 0 ||
      target >= current.length) {
    return List<EmojiItem>.of(current);
  }
  return reorderDeckItems(current, index, target);
}

/// 最近使った絵文字の先頭へ [item] を記録する（重複は先頭へ移動）。
List<EmojiItem> recordRecentEmoji(
  List<EmojiItem> current,
  EmojiItem item, {
  int maxCount = kMaxRecentEmojis,
}) {
  if (maxCount <= 0) return const [];
  final key = item.storageKey;
  final next = <EmojiItem>[item, ...current.where((e) => e.storageKey != key)];
  if (next.length > maxCount) next.removeRange(maxCount, next.length);
  return next;
}

class EmojiDeckNotifier extends AsyncNotifier<EmojiDeckState> {
  Future<void> _serial = Future<void>.value();

  @override
  Future<EmojiDeckState> build() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_prefsKey);
    if (raw == null) return const EmojiDeckState();
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return const EmojiDeckState();
      return EmojiDeckState.fromJson(decoded.cast<String, Object?>());
    } catch (e, s) {
      log('chat').warning('絵文字デッキの保存データを読み込めません', e, s);
      return const EmojiDeckState();
    }
  }

  /// 連続呼び出しで更新が失われないよう、状態更新と保存を直列化する。
  Future<T> _serialized<T>(Future<T> Function() action) {
    final completer = Completer<T>();
    _serial = _serial.then((_) async {
      try {
        completer.complete(await action());
      } catch (e, s) {
        completer.completeError(e, s);
      }
    });
    return completer.future;
  }

  Future<EmojiDeckState> _current() async {
    if (state.hasValue) return state.requireValue;
    try {
      return await future;
    } catch (_) {
      return const EmojiDeckState();
    }
  }

  Future<void> _apply(EmojiDeckState next) async {
    if (!ref.mounted) return;
    state = AsyncData(next);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefsKey, jsonEncode(next.toJson()));
    } catch (e, s) {
      log('chat').warning('絵文字デッキの保存に失敗しました', e, s);
    }
  }

  /// デッキへの登録／解除を切り替える。
  ///
  /// 登録できたか（[added]）と、上限到達で追加できなかったか（[limitReached]）を返す。
  Future<({bool added, bool limitReached})> toggleDeck(EmojiItem item) =>
      _serialized(() async {
        final current = await _current();
        if (!ref.mounted) return (added: false, limitReached: false);
        final result = toggleDeckEmoji(current.deck, item);
        if (result.limitReached) return (added: false, limitReached: true);
        await _apply(current.copyWith(deck: result.items));
        return (added: result.added, limitReached: false);
      });

  /// 上限内ならデッキへ追加する。
  Future<void> addToDeck(EmojiItem item) => _serialized(() async {
    final current = await _current();
    if (!ref.mounted) return;
    final key = item.storageKey;
    if (current.deck.any((e) => e.storageKey == key)) return;
    if (current.deck.length >= kMaxReactionDeckEmojis) return;
    await _apply(current.copyWith(deck: [...current.deck, item]));
  });

  /// デッキから外す。
  Future<void> removeFromDeck(EmojiItem item) => _serialized(() async {
    final current = await _current();
    if (!ref.mounted) return;
    final key = item.storageKey;
    if (!current.deck.any((e) => e.storageKey == key)) return;
    await _apply(
      current.copyWith(
        deck: current.deck.where((e) => e.storageKey != key).toList(),
      ),
    );
  });

  /// [oldIndex] の要素を取り除いて [newIndex] へ挿入して保存する。
  Future<void> reorderDeck(int oldIndex, int newIndex) => _serialized(() async {
    final current = await _current();
    if (!ref.mounted) return;
    final next = reorderDeckItems(current.deck, oldIndex, newIndex);
    await _apply(current.copyWith(deck: next));
  });

  /// [index] の要素を [delta] だけ前後へ移動して保存する。
  Future<void> moveDeckBy(int index, int delta) => _serialized(() async {
    final current = await _current();
    if (!ref.mounted) return;
    final next = moveDeckItemBy(current.deck, index, delta);
    await _apply(current.copyWith(deck: next));
  });

  /// デフォルト 6 種のうち未登録のものをデッキ末尾へ追加する。
  ///
  /// 追加できた件数と、上限到達で追加しきれなかったかを返す。
  Future<({int added, bool limitReached})> addDefaultDeckItems() =>
      _serialized(() async {
        final current = await _current();
        if (!ref.mounted) return (added: 0, limitReached: false);
        final items = List<EmojiItem>.of(current.deck);
        final keys = items.map((e) => e.storageKey).toSet();
        var added = 0;
        var limitReached = false;
        for (final item in defaultQuickReactionItems) {
          if (keys.contains(item.storageKey)) continue;
          if (items.length >= kMaxReactionDeckEmojis) {
            limitReached = true;
            break;
          }
          keys.add(item.storageKey);
          items.add(item);
          added++;
        }
        if (added > 0) await _apply(current.copyWith(deck: items));
        return (added: added, limitReached: limitReached);
      });

  /// 最近使った絵文字の先頭へ記録する。
  Future<void> recordRecent(EmojiItem item) => _serialized(() async {
    final current = await _current();
    if (!ref.mounted) return;
    await _apply(
      current.copyWith(recents: recordRecentEmoji(current.recents, item)),
    );
  });
}

final emojiDeckProvider =
    AsyncNotifierProvider<EmojiDeckNotifier, EmojiDeckState>(
      EmojiDeckNotifier.new,
    );
