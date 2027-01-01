// コンポーザの下書き本文（ルーム × スレッドごと）。

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show KeepAliveLink;
import 'package:material_ui/material_ui.dart';

import '../../app/navigation.dart';
import 'composer_state.dart';
import 'composer_ui_state.dart';

/// キーは `composerKey`（`roomId` または `roomId|threadRootId`）。
///
/// 本文が非空で、そのルームを現在開いている間だけ保持する。
/// ルームを離れたら下書きをクリアして破棄する（再訪時に復活させない）。
class ComposerDraftNotifier extends Notifier<TextEditingController> {
  ComposerDraftNotifier(this.key);

  final String key;
  KeepAliveLink? _keepAlive;
  bool _focusRestorePending = false;

  String get _roomId => roomIdOfComposerKey(key);

  @override
  TextEditingController build() {
    _keepAlive = null;
    _focusRestorePending = false;
    final controller = TextEditingController();
    var sending = ref.read(composerUiProvider(key)).sending;
    void syncKeepAlive() {
      final keep =
          (controller.text.isNotEmpty || sending) &&
          ref.read(navProvider).roomId == _roomId;
      if (keep) {
        _keepAlive ??= ref.keepAlive();
      } else {
        _keepAlive?.close();
        _keepAlive = null;
      }
    }

    controller.addListener(syncKeepAlive);
    ref.listen<bool>(composerUiProvider(key).select((state) => state.sending), (
      previous,
      next,
    ) {
      sending = next;
      syncKeepAlive();
    });
    ref.onDispose(() {
      controller.removeListener(syncKeepAlive);
      controller.dispose();
    });
    ref.listen<String?>(navProvider.select((state) => state.roomId), (
      previous,
      next,
    ) {
      if (next != _roomId) {
        _focusRestorePending = false;
        if (controller.text.isNotEmpty) {
          controller.clear();
        }
      }
      syncKeepAlive();
    });
    return controller;
  }

  /// 詳細入力画面を開いたままこの Composer が破棄されたときに復帰フラグを立てる。
  void markFocusRestorePending() {
    _focusRestorePending = true;
  }

  /// 新しく作られた Composer が復帰フラグを消費する。立っていた場合は true。
  bool consumeFocusRestorePending() {
    final pending = _focusRestorePending;
    _focusRestorePending = false;
    return pending;
  }
}

final composerDraftProvider = NotifierProvider.autoDispose
    .family<ComposerDraftNotifier, TextEditingController, String>(
      ComposerDraftNotifier.new,
    );
