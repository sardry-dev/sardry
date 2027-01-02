// ルーム / スレッドごとのプロバイダーが使われなくなったら破棄されること（Issue #19）のテスト。

import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sardry/app/navigation.dart';
import 'package:sardry/core/client_manager.dart';
import 'package:sardry/features/chat/composer_draft.dart';
import 'package:sardry/features/chat/composer_state.dart';
import 'package:sardry/features/chat/composer_ui_state.dart';
import 'package:sardry/features/chat/pending_attachment_list.dart';
import 'package:sardry/features/chat/pending_file.dart';
import 'package:sardry/features/voice/voice_controller.dart';
import 'package:sardry/features/voice/voice_models.dart';
import 'package:sardry/features/voice/voice_providers.dart';

class _MockEvent extends Mock implements Event {}

class _MockClient extends Mock implements Client {}

class _MockVoiceController extends Mock implements VoiceController {}

/// 1 回のイベントループを回して Riverpod の破棄処理を走らせる。
Future<void> _pump() => Future<void>.delayed(Duration.zero);

void main() {
  const key = '!room:example.org';
  const threadKey = '!room:example.org|\$root';

  group('composerTargetProvider', () {
    test('誰も見ておらず空なら破棄される', () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final sub = container.listen(composerTargetProvider(key), (_, _) {});

      expect(container.read(composerTargetProvider(key).exists), isTrue);
      sub.close();
      await _pump();

      expect(container.read(composerTargetProvider(key).exists), isFalse);
    });

    test('返信先が設定されている間はルームを離れても残り、解除後に破棄される', () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final ev = _MockEvent();

      final sub = container.listen(composerTargetProvider(key), (_, _) {});
      container.read(composerTargetProvider(key).notifier).reply(ev);
      sub.close(); // 別のルームへ移動してコンポーザが消えた
      await _pump();

      expect(container.read(composerTargetProvider(key).exists), isTrue);
      expect(container.read(composerTargetProvider(key)).replyTo, ev);

      // 戻ってきて返信を取り消し、再び離れる
      final sub2 = container.listen(composerTargetProvider(key), (_, _) {});
      container.read(composerTargetProvider(key).notifier).clear();
      sub2.close();
      await _pump();

      expect(container.read(composerTargetProvider(key).exists), isFalse);
    });

    test('リスナーなしで reply しても保持される（メッセージ操作メニューからの返信）', () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final ev = _MockEvent();

      container.read(composerTargetProvider(key).notifier).edit(ev);
      await _pump();

      expect(container.read(composerTargetProvider(key)).editing, ev);
    });

    test('invalidate すると空に戻り、見ていなければ破棄される', () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      container.read(composerTargetProvider(key).notifier).reply(_MockEvent());
      await _pump();

      container.invalidate(composerTargetProvider);
      expect(container.read(composerTargetProvider(key)).isEmpty, isTrue);
      await _pump();

      expect(container.read(composerTargetProvider(key).exists), isFalse);
    });

    test('同じ Event を再指定しても通知される', () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final ev = _MockEvent();
      final sub = container.listen(composerTargetProvider(key), (_, _) {});
      addTearDown(sub.close);
      container.read(composerTargetProvider(key).notifier).reply(ev);

      var notified = 0;
      final sub2 = container.listen(
        composerTargetProvider(key),
        (_, _) => notified++,
      );
      addTearDown(sub2.close);
      container.read(composerTargetProvider(key).notifier).reply(ev);

      expect(notified, 1);
    });
  });

  group('composerUiProvider', () {
    test('同じ候補リストでも通知される', () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final sub = container.listen(composerUiProvider(key), (_, _) {});
      addTearDown(sub.close);

      var notified = 0;
      final sub2 = container.listen(
        composerUiProvider(key),
        (_, _) => notified++,
      );
      addTearDown(sub2.close);
      container
          .read(composerUiProvider(key).notifier)
          .setMentionCandidates(const []);

      expect(notified, 1);
    });

    test('reorderPending は削除後の最終挿入インデックスで並び替え、範囲外と同一位置は no-op', () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final sub = container.listen(composerUiProvider(key), (_, _) {});
      addTearDown(sub.close);
      final notifier = container.read(composerUiProvider(key).notifier);
      final a = PendingFile('a.txt', Uint8List.fromList([1]));
      final b = PendingFile('b.txt', Uint8List.fromList([2]));
      final c = PendingFile('c.txt', Uint8List.fromList([3]));
      notifier.addPendingFiles([a, b, c]);

      List<String> names() => container
          .read(composerUiProvider(key))
          .pending
          .map((f) => f.name)
          .toList();

      // 先頭を末尾へ（削除後の最終挿入インデックスは 2）。
      notifier.reorderPending(0, 2);
      expect(names(), ['b.txt', 'c.txt', 'a.txt']);

      // 末尾を先頭へ。
      notifier.reorderPending(2, 0);
      expect(names(), ['a.txt', 'b.txt', 'c.txt']);

      // 同一位置・範囲外は変更しない。
      notifier.reorderPending(1, 1);
      notifier.reorderPending(-1, 0);
      notifier.reorderPending(3, 0);
      notifier.reorderPending(0, -1);
      notifier.reorderPending(0, 3);
      expect(names(), ['a.txt', 'b.txt', 'c.txt']);
    });

    test('replacePending は同一 ID の添付を同じ位置で置き換え、見つからなければ no-op', () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final sub = container.listen(composerUiProvider(key), (_, _) {});
      addTearDown(sub.close);
      final notifier = container.read(composerUiProvider(key).notifier);
      final a = PendingFile('a.png', Uint8List.fromList([1]));
      final b = PendingFile('b.png', Uint8List.fromList([2]));
      final c = PendingFile('c.png', Uint8List.fromList([3]));
      notifier.addPendingFiles([a, b, c]);

      final replacement = PendingFile(
        b.name,
        Uint8List.fromList([9]),
        originalBytes: b.bytes,
        id: b.id,
      );
      expect(notifier.replacePending(b, replacement), isTrue);
      final pending = container.read(composerUiProvider(key)).pending;
      expect(pending.map((f) => f.name), ['a.png', 'b.png', 'c.png']);
      expect(identical(pending[0], a), isTrue);
      expect(identical(pending[1], replacement), isTrue);
      expect(identical(pending[2], c), isTrue);

      // 同じ内容でも別 ID のインスタンスは対象にならない。
      final clone = PendingFile('a.png', Uint8List.fromList([1]));
      expect(
        notifier.replacePending(
          clone,
          PendingFile('x.png', Uint8List.fromList([0])),
        ),
        isFalse,
      );
      expect(
        container.read(composerUiProvider(key)).pending.map((f) => f.name),
        ['a.png', 'b.png', 'c.png'],
      );
    });

    test(
      'setPendingRandomizeFileNameOverride は同一 ID だけ更新し、見つからなければ no-op',
      () async {
        final container = ProviderContainer();
        addTearDown(container.dispose);
        final sub = container.listen(composerUiProvider(key), (_, _) {});
        addTearDown(sub.close);
        final notifier = container.read(composerUiProvider(key).notifier);
        final a = PendingFile(
          'a.png',
          Uint8List.fromList([1]),
          originalBytes: Uint8List.fromList([9]),
        );
        final b = PendingFile('b.png', Uint8List.fromList([2]));
        notifier.addPendingFiles([a, b]);

        expect(notifier.setPendingRandomizeFileNameOverride(a, true), isTrue);
        final pending = container.read(composerUiProvider(key)).pending;
        expect(pending[0].randomizeFileNameOverride, isTrue);
        expect(pending[0].originalBytes, a.originalBytes);
        expect(pending[1].randomizeFileNameOverride, isNull);
        expect(identical(pending[1], b), isTrue);

        // 同じ値なら置き換えず true。
        expect(
          notifier.setPendingRandomizeFileNameOverride(pending[0], true),
          isTrue,
        );
        expect(
          identical(
            container.read(composerUiProvider(key)).pending[0],
            pending[0],
          ),
          isTrue,
        );

        // 同じ内容でも別 ID のインスタンスは対象にならない。
        final clone = PendingFile('a.png', Uint8List.fromList([1]));
        expect(
          notifier.setPendingRandomizeFileNameOverride(clone, false),
          isFalse,
        );
        expect(
          container
              .read(composerUiProvider(key))
              .pending[0]
              .randomizeFileNameOverride,
          isTrue,
        );
      },
    );

    test('id 引き継ぎにより置換・上書き後も古い参照から続けて操作でき、別 ID には反応しない', () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      var notifications = 0;
      final sub = container.listen(
        composerUiProvider(key),
        (_, _) => notifications++,
      );
      addTearDown(sub.close);
      final notifier = container.read(composerUiProvider(key).notifier);
      final a = PendingFile('a.png', Uint8List.fromList([1]));
      final b = PendingFile('b.png', Uint8List.fromList([2]));
      notifier.addPendingFiles([a, b]);

      // id 未指定の replacement でも target.id を引き継ぐ。
      final replacement = PendingFile(
        b.name,
        Uint8List.fromList([9]),
        originalBytes: b.bytes,
        randomizeFileNameOverride: true,
      );
      expect(identical(replacement.id, b.id), isFalse);
      expect(notifier.replacePending(b, replacement), isTrue);
      final replaced = container.read(composerUiProvider(key)).pending[1];
      expect(identical(replaced.id, b.id), isTrue);
      expect(replaced.bytes, orderedEquals([9]));
      expect(replaced.originalBytes, orderedEquals(b.bytes));
      expect(replaced.randomizeFileNameOverride, isTrue);

      // 置換前の古い参照から連続して上書き・再置換・削除できる。
      expect(notifier.setPendingRandomizeFileNameOverride(b, false), isTrue);
      final updated = container.read(composerUiProvider(key)).pending[1];
      expect(identical(updated.id, b.id), isTrue);
      expect(updated.randomizeFileNameOverride, isFalse);

      final restored = PendingFile(
        b.name,
        b.bytes,
        randomizeFileNameOverride: updated.randomizeFileNameOverride,
        id: b.id,
      );
      expect(notifier.replacePending(b, restored), isTrue);
      expect(
        identical(container.read(composerUiProvider(key)).pending[1], restored),
        isTrue,
      );

      notifier.removePending(b);
      expect(
        container.read(composerUiProvider(key)).pending.map((f) => f.name),
        ['a.png'],
      );

      // 別 ID の削除は no-op かつ不要な通知を起こさない。
      final before = notifications;
      notifier.removePending(PendingFile('a.png', Uint8List.fromList([1])));
      expect(notifications, before);
      expect(
        container.read(composerUiProvider(key)).pending.map((f) => f.name),
        ['a.png'],
      );
    });

    test('clearPending は添付だけを空にし、他の状態を保持する', () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final sub = container.listen(composerUiProvider(key), (_, _) {});
      addTearDown(sub.close);
      final notifier = container.read(composerUiProvider(key).notifier);
      notifier.addPendingFiles([
        PendingFile('a.txt', Uint8List.fromList([1])),
        PendingFile('b.txt', Uint8List.fromList([2])),
      ]);
      notifier.setDragging(true);

      notifier.clearPending();

      expect(container.read(composerUiProvider(key)).pending, isEmpty);
      expect(container.read(composerUiProvider(key)).dragging, isTrue);
    });
  });

  group('composerDraftProvider', () {
    test('本文が空なら誰も見ていなければ破棄される', () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final sub = container.listen(composerDraftProvider(key), (_, _) {});
      expect(container.read(composerDraftProvider(key).exists), isTrue);
      sub.close();
      await _pump();
      expect(container.read(composerDraftProvider(key).exists), isFalse);
    });

    test('現在のルームで本文がある間は保持され、ルームを離れるとクリアされて破棄される', () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      container.read(navProvider.notifier).openRoom(key);
      final sub = container.listen(composerDraftProvider(key), (_, _) {});
      final controller = container.read(composerDraftProvider(key));
      controller.text = '下書き';
      sub.close();
      await _pump();

      expect(container.read(composerDraftProvider(key).exists), isTrue);
      expect(container.read(composerDraftProvider(key)).text, '下書き');

      container.read(navProvider.notifier).openRoom('!other:example.org');
      expect(controller.text, isEmpty);
      await _pump();

      expect(container.read(composerDraftProvider(key).exists), isFalse);
      container.read(navProvider.notifier).openRoom(key);
      expect(container.read(composerDraftProvider(key)).text, isEmpty);
    });

    test('別ルームを開いている間は本文があっても保持されない', () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      container.read(navProvider.notifier).openRoom('!other:example.org');
      final sub = container.listen(composerDraftProvider(key), (_, _) {});
      container.read(composerDraftProvider(key)).text = '下書き';
      sub.close();
      await _pump();

      expect(container.read(composerDraftProvider(key).exists), isFalse);
    });

    test('スレッドキーでも現在のルームで本文がある間は保持され、ルームを離れると破棄される', () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      container.read(navProvider.notifier).openRoom(key);
      final sub = container.listen(composerDraftProvider(threadKey), (_, _) {});
      final controller = container.read(composerDraftProvider(threadKey));
      controller.text = 'スレッドの下書き';
      sub.close();
      await _pump();

      expect(container.read(composerDraftProvider(threadKey).exists), isTrue);
      expect(container.read(composerDraftProvider(threadKey)).text, 'スレッドの下書き');

      container.read(navProvider.notifier).openRoom('!other:example.org');
      expect(controller.text, isEmpty);
      await _pump();

      expect(container.read(composerDraftProvider(threadKey).exists), isFalse);
      container.read(navProvider.notifier).openRoom(key);
      expect(container.read(composerDraftProvider(threadKey)).text, isEmpty);
    });

    test('送信中は本文が空でも下書き controller が保持される', () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      container.read(navProvider.notifier).openRoom(key);
      final sub = container.listen(composerDraftProvider(key), (_, _) {});
      final controller = container.read(composerDraftProvider(key));
      controller.text = '送信する本文';
      final uiNotifier = container.read(composerUiProvider(key).notifier);
      uiNotifier.addPending(PendingFile('a.txt', Uint8List.fromList([1])));
      uiNotifier.beginSend();
      controller.clear();
      sub.close();
      await _pump();

      expect(container.read(composerDraftProvider(key).exists), isTrue);
      // 失敗時に新しい Composer から同じ controller へ復元できる。
      controller.text = '復元する本文';
      expect(container.read(composerDraftProvider(key)).text, '復元する本文');
    });
  });

  group('composerUiProvider の添付保持', () {
    test('現在のルームで添付がある間は保持され、ルームを離れると破棄される', () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      container.read(navProvider.notifier).openRoom(key);
      final sub = container.listen(composerUiProvider(key), (_, _) {});
      container
          .read(composerUiProvider(key).notifier)
          .addPending(PendingFile('a.txt', Uint8List.fromList([1])));
      sub.close();
      await _pump();

      expect(container.read(composerUiProvider(key).exists), isTrue);
      expect(
        container.read(composerUiProvider(key)).pending.single.name,
        'a.txt',
      );

      container.read(navProvider.notifier).openRoom('!other:example.org');
      await _pump();

      expect(container.read(composerUiProvider(key).exists), isFalse);
      container.read(navProvider.notifier).openRoom(key);
      expect(container.read(composerUiProvider(key)).pending, isEmpty);
    });

    test('添付が空になれば現在のルームでも誰も見ていなければ破棄される', () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      container.read(navProvider.notifier).openRoom(key);
      final sub = container.listen(composerUiProvider(key), (_, _) {});
      final file = PendingFile('a.txt', Uint8List.fromList([1]));
      final notifier = container.read(composerUiProvider(key).notifier);
      notifier.addPending(file);
      notifier.removePending(file);
      sub.close();
      await _pump();

      expect(container.read(composerUiProvider(key).exists), isFalse);
    });

    test('スレッドキーでも現在のルームで添付がある間は保持され、ルームを離れると破棄される', () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      container.read(navProvider.notifier).openRoom(key);
      final sub = container.listen(composerUiProvider(threadKey), (_, _) {});
      container
          .read(composerUiProvider(threadKey).notifier)
          .addPending(PendingFile('thread.txt', Uint8List.fromList([1])));
      sub.close();
      await _pump();

      expect(container.read(composerUiProvider(threadKey).exists), isTrue);
      expect(
        container.read(composerUiProvider(threadKey)).pending.single.name,
        'thread.txt',
      );

      container.read(navProvider.notifier).openRoom('!other:example.org');
      await _pump();

      expect(container.read(composerUiProvider(threadKey).exists), isFalse);
      container.read(navProvider.notifier).openRoom(key);
      expect(container.read(composerUiProvider(threadKey)).pending, isEmpty);
    });

    test('送信中は添付が空でも保持され、ルームを離れると送信状態もクリアされる', () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      container.read(navProvider.notifier).openRoom(key);
      final sub = container.listen(composerUiProvider(key), (_, _) {});
      final notifier = container.read(composerUiProvider(key).notifier);
      notifier.addPending(PendingFile('a.txt', Uint8List.fromList([1])));
      notifier.beginSend();
      sub.close();
      await _pump();

      expect(container.read(composerUiProvider(key).exists), isTrue);
      expect(container.read(composerUiProvider(key)).sending, isTrue);

      container.read(navProvider.notifier).openRoom('!other:example.org');
      await _pump();

      expect(container.read(composerUiProvider(key).exists), isFalse);
      container.read(navProvider.notifier).openRoom(key);
      final fresh = container.read(composerUiProvider(key));
      expect(fresh.sending, isFalse);
      expect(fresh.pending, isEmpty);
    });
  });

  group('composerKey とルーム ID のエスケープ', () {
    test('| と % を含むルーム ID・スレッド ID を往復でき、通常の ID は従来と同じキーになる', () {
      const roomId = '!a|b:example.org';
      const threadRootId = r'$root|part%1';

      final mainKey = composerKey(roomId);
      expect(mainKey, '!a%7Cb:example.org');
      expect(roomIdOfComposerKey(mainKey), roomId);
      expect(threadRootIdOfComposerKey(mainKey), isNull);

      final threadKey = composerKey(roomId, threadRootId);
      expect(threadKey, r'!a%7Cb:example.org|$root%7Cpart%251');
      expect(roomIdOfComposerKey(threadKey), roomId);
      expect(threadRootIdOfComposerKey(threadKey), threadRootId);

      // 通常の Matrix ID は従来と完全に同じキー文字列になる。
      expect(composerKey('!room:example.org'), '!room:example.org');
      expect(
        composerKey('!room:example.org', r'$root'),
        r'!room:example.org|$root',
      );
      expect(
        roomIdOfComposerKey(r'!room:example.org|$root'),
        '!room:example.org',
      );
      expect(threadRootIdOfComposerKey(r'!room:example.org|$root'), r'$root');
    });

    test('| を含むルーム ID でも下書きと添付が保持され、ルーム離脱で破棄される', () async {
      const pipeRoomId = '!a|b:example.org';
      final keys = [composerKey(pipeRoomId), composerKey(pipeRoomId, r'$root')];
      for (final key in keys) {
        final container = ProviderContainer();
        addTearDown(container.dispose);
        container.read(navProvider.notifier).openRoom(pipeRoomId);

        final draftSub = container.listen(
          composerDraftProvider(key),
          (_, _) {},
        );
        final uiSub = container.listen(composerUiProvider(key), (_, _) {});
        final controller = container.read(composerDraftProvider(key));
        controller.text = '下書き';
        container
            .read(composerUiProvider(key).notifier)
            .addPending(PendingFile('a.txt', Uint8List.fromList([1])));
        draftSub.close();
        uiSub.close();
        await _pump();

        expect(
          container.read(composerDraftProvider(key).exists),
          isTrue,
          reason: key,
        );
        expect(
          container.read(composerDraftProvider(key)).text,
          '下書き',
          reason: key,
        );
        expect(
          container.read(composerUiProvider(key).exists),
          isTrue,
          reason: key,
        );
        expect(
          container.read(composerUiProvider(key)).pending.single.name,
          'a.txt',
          reason: key,
        );

        container.read(navProvider.notifier).openRoom('!other:example.org');
        expect(controller.text, isEmpty, reason: key);
        await _pump();

        expect(
          container.read(composerDraftProvider(key).exists),
          isFalse,
          reason: key,
        );
        expect(
          container.read(composerUiProvider(key).exists),
          isFalse,
          reason: key,
        );
        container.read(navProvider.notifier).openRoom(pipeRoomId);
        expect(
          container.read(composerDraftProvider(key)).text,
          isEmpty,
          reason: key,
        );
        expect(
          container.read(composerUiProvider(key)).pending,
          isEmpty,
          reason: key,
        );
      }
    });

    test('generation は状態が空でもルーム離脱で進み、破棄で isDisposed が立つ', () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      container.read(navProvider.notifier).openRoom(key);
      final sub = container.listen(composerUiProvider(key), (_, _) {});
      final notifier = container.read(composerUiProvider(key).notifier);
      final initialGeneration = notifier.generation;
      expect(notifier.isDisposed, isFalse);

      container.read(navProvider.notifier).openRoom('!other:example.org');
      expect(notifier.generation, greaterThan(initialGeneration));

      sub.close();
      await _pump();
      expect(notifier.isDisposed, isTrue);
    });
  });

  group('添付ファイル表示用の整形', () {
    test('formatPendingFileSize は単位付きで整形する', () {
      expect(formatPendingFileSize(0), '0 B');
      expect(formatPendingFileSize(512), '512 B');
      expect(formatPendingFileSize(1024), '1.0 KB');
      expect(formatPendingFileSize(1536), '1.5 KB');
      expect(formatPendingFileSize(10 * 1024), '10 KB');
      expect(formatPendingFileSize(1024 * 1024), '1.0 MB');
      expect(formatPendingFileSize(5 * 1024 * 1024 * 1024), '5.0 GB');
    });

    test('pendingFileExtensionLabel は大文字の拡張子を返す', () {
      expect(pendingFileExtensionLabel('photo.JPG'), 'JPG');
      expect(pendingFileExtensionLabel('archive.tar.gz'), 'GZ');
      expect(pendingFileExtensionLabel('README'), '');
      expect(pendingFileExtensionLabel('.gitignore'), '');
    });
  });

  test('roomVoiceParticipantsProvider は誰も見なくなったら購読を解除する', () async {
    final client = _MockClient();
    when(() => client.getRoomById(any())).thenReturn(null);
    final roomChanged = StreamController<String>.broadcast();
    final stateChanged = StreamController<VoiceCallState>.broadcast();
    addTearDown(roomChanged.close);
    addTearDown(stateChanged.close);
    final voice = _MockVoiceController();
    when(() => voice.state).thenReturn(const VoiceCallState());
    when(() => voice.roomParticipantsChanged)
        .thenAnswer((_) => roomChanged.stream);
    when(() => voice.stateStream).thenAnswer((_) => stateChanged.stream);

    final container = ProviderContainer(
      overrides: [
        clientProvider.overrideWithValue(client),
        voiceControllerProvider.overrideWithValue(voice),
      ],
    );
    addTearDown(container.dispose);

    final sub = container.listen(roomVoiceParticipantsProvider(key), (_, _) {});
    await _pump();
    expect(roomChanged.hasListener, isTrue);
    expect(stateChanged.hasListener, isTrue);

    sub.close();
    await _pump();

    expect(container.read(roomVoiceParticipantsProvider(key).exists), isFalse);
    expect(roomChanged.hasListener, isFalse);
    expect(stateChanged.hasListener, isFalse);
  });
}
