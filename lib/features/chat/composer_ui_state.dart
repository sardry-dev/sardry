// メッセージコンポーザのローカル UI 状態（ルーム × スレッドごと）。

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show KeepAliveLink;
import 'package:freezed_annotation/freezed_annotation.dart';

import '../../app/navigation.dart';
import 'composer_state.dart';
import 'mention_list.dart';
import 'pending_file.dart';

part 'composer_ui_state.freezed.dart';

/// コンポーザの添付・ドラッグ・送信・メンション補完の状態。
@freezed
class ComposerUiState with _$ComposerUiState {
  const ComposerUiState({
    this.pending = const [],
    this.dragging = false,
    this.sending = false,
    this.mentionCandidates = const [],
    this.mentionIndex = 0,
  });

  /// 送信待ちの添付ファイル。
  final List<PendingFile> pending;

  /// ファイルをドラッグ中か。
  final bool dragging;

  /// 送信処理中か。
  final bool sending;

  /// メンション補完の候補。
  final List<MentionCandidate> mentionCandidates;

  /// メンション補完で選択中の候補インデックス。
  final int mentionIndex;
}

/// キーは `composerKey`（`roomId` または `roomId|threadRootId`）。
class ComposerUiController extends Notifier<ComposerUiState> {
  ComposerUiController(this.key);

  final String key;
  KeepAliveLink? _keepAlive;
  int _generation = 0;
  bool _disposed = false;

  /// 送信開始時のコンテキスト同一性を判定するための世代番号。
  ///
  /// ルームを離れたり provider が作り直されたりすると変わる。
  int get generation => _generation;

  /// この controller が破棄済みか。
  bool get isDisposed => _disposed;

  String get _roomId => roomIdOfComposerKey(key);

  @override
  ComposerUiState build() {
    _keepAlive = null;
    _disposed = false;
    _generation++;
    ref.onDispose(() {
      _disposed = true;
    });
    ref.listen<String?>(navProvider.select((state) => state.roomId), (
      previous,
      next,
    ) {
      if (next != _roomId) {
        _clearOnRoomLeft();
      }
      _syncKeepAlive();
    });
    return const ComposerUiState();
  }

  /// 添付が残っているか送信中で、そのルームを現在開いている間だけ保持する。
  void _syncKeepAlive() {
    final keep =
        (state.pending.isNotEmpty || state.sending) &&
        ref.read(navProvider).roomId == _roomId;
    if (keep) {
      _keepAlive ??= ref.keepAlive();
    } else {
      _keepAlive?.close();
      _keepAlive = null;
    }
  }

  /// ルームを離れたら添付・送信状態・一時状態を破棄する（再訪時に復活させない）。
  void _clearOnRoomLeft() {
    // 状態が空でも世代を進め、離脱前の送信コンテキストを無効化する。
    _generation++;
    if (state.pending.isEmpty &&
        !state.sending &&
        !state.dragging &&
        state.mentionCandidates.isEmpty) {
      return;
    }
    state = state.copyWith(
      pending: const [],
      dragging: false,
      sending: false,
      mentionCandidates: const [],
    );
  }

  void _update(ComposerUiState next) {
    state = next;
    _syncKeepAlive();
  }

  @override
  bool updateShouldNotify(ComposerUiState previous, ComposerUiState next) =>
      // User の == は表示名・アバターを見ないため、候補の表示が変わっても
      // freezed の値等価だと通知が抑制される。旧 setState と同じく再構築する。
      !identical(previous, next);

  void addPending(PendingFile file) {
    _update(state.copyWith(pending: [...state.pending, file]));
  }

  void addPendingFiles(List<PendingFile> files) {
    if (files.isEmpty) return;
    _update(state.copyWith(pending: [...state.pending, ...files]));
  }

  void prependPending(List<PendingFile> files) {
    if (files.isEmpty) return;
    _update(state.copyWith(pending: [...files, ...state.pending]));
  }

  void finishDrop(List<PendingFile> files) {
    _update(
      state.copyWith(pending: [...state.pending, ...files], dragging: false),
    );
  }

  void removePending(PendingFile file) {
    final index = state.pending.indexWhere(
      (pending) => identical(pending.id, file.id),
    );
    if (index < 0) return;
    final next = List<PendingFile>.of(state.pending)..removeAt(index);
    _update(state.copyWith(pending: next));
  }

  /// [target] と同じ ID の添付を [replacement] に置き換える。
  ///
  /// [replacement] の ID が [target] と異なる場合は [target] の ID を引き継ぐ。
  /// 対象が見つかって置き換えた場合は `true`、見つからなかった場合は `false` を返す。
  bool replacePending(PendingFile target, PendingFile replacement) {
    final index = state.pending.indexWhere(
      (file) => identical(file.id, target.id),
    );
    if (index < 0) return false;
    final next = List<PendingFile>.of(state.pending);
    next[index] = identical(replacement.id, target.id)
        ? replacement
        : PendingFile(
            replacement.name,
            replacement.bytes,
            originalBytes: replacement.originalBytes,
            cropRect: replacement.cropRect,
            randomizeFileNameOverride: replacement.randomizeFileNameOverride,
            id: target.id,
          );
    _update(state.copyWith(pending: next));
    return true;
  }

  /// [target] と同じ ID の添付ファイルのファイル名ランダム化上書きを
  /// [override] に更新する。
  ///
  /// 対象が見つかって更新した場合は `true`、見つからなかった場合は `false` を返す。
  bool setPendingRandomizeFileNameOverride(PendingFile target, bool? override) {
    final index = state.pending.indexWhere(
      (file) => identical(file.id, target.id),
    );
    if (index < 0) return false;
    final file = state.pending[index];
    if (file.randomizeFileNameOverride == override) return true;
    final next = List<PendingFile>.of(state.pending);
    next[index] = PendingFile(
      file.name,
      file.bytes,
      originalBytes: file.originalBytes,
      cropRect: file.cropRect,
      randomizeFileNameOverride: override,
      id: file.id,
    );
    _update(state.copyWith(pending: next));
    return true;
  }

  void clearPending() {
    if (state.pending.isEmpty) return;
    _update(state.copyWith(pending: const []));
  }

  /// [ReorderableListView.onReorderItem] と同じ仕様で添付ファイルを並び替える。
  ///
  /// [newIndex] は [oldIndex] の要素を削除した後の最終挿入インデックス。
  /// 範囲外・同一位置の場合は何もしない。
  void reorderPending(int oldIndex, int newIndex) {
    final length = state.pending.length;
    if (oldIndex < 0 || oldIndex >= length) return;
    if (newIndex < 0 || newIndex >= length) return;
    if (oldIndex == newIndex) return;
    final next = List<PendingFile>.of(state.pending);
    final file = next.removeAt(oldIndex);
    next.insert(newIndex, file);
    _update(state.copyWith(pending: next));
  }

  void setDragging(bool dragging) {
    _update(state.copyWith(dragging: dragging));
  }

  /// 添付ファイルを送信対象として取り出し、送信中にする。
  List<PendingFile> beginSend() {
    final files = List<PendingFile>.of(state.pending);
    _update(state.copyWith(sending: true, pending: const []));
    return files;
  }

  void finishSend() {
    _update(state.copyWith(sending: false));
  }

  void setMentionCandidates(List<MentionCandidate> candidates) {
    var nextIndex = 0;
    if (state.mentionCandidates.isNotEmpty &&
        state.mentionIndex >= 0 &&
        state.mentionIndex < state.mentionCandidates.length) {
      final selectedKey =
          state.mentionCandidates[state.mentionIndex].insertText;
      final preserved = candidates.indexWhere(
        (c) => c.insertText == selectedKey,
      );
      if (preserved >= 0) nextIndex = preserved;
    }
    _update(
      state.copyWith(mentionCandidates: candidates, mentionIndex: nextIndex),
    );
  }

  void clearMentionCandidates() {
    if (state.mentionCandidates.isEmpty) return;
    _update(state.copyWith(mentionCandidates: const []));
  }

  void nextMention() {
    final length = state.mentionCandidates.length;
    if (length == 0) return;
    _update(state.copyWith(mentionIndex: (state.mentionIndex + 1) % length));
  }

  void previousMention() {
    final length = state.mentionCandidates.length;
    if (length == 0) return;
    _update(
      state.copyWith(mentionIndex: (state.mentionIndex - 1 + length) % length),
    );
  }
}

final composerUiProvider = NotifierProvider.autoDispose
    .family<ComposerUiController, ComposerUiState, String>(
      ComposerUiController.new,
    );
