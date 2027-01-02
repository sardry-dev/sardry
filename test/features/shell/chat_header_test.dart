// チャットヘッダーのボタン表示に関するウィジェットテスト。

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';
// ignore: implementation_imports
import 'package:matrix/src/utils/space_child.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sardry/app/navigation.dart';
import 'package:sardry/app/responsive.dart';
import 'package:sardry/app/theme.dart';
import 'package:sardry/app/widgets/sardry_popup_menu.dart';
import 'package:sardry/core/client_manager.dart';
import 'package:sardry/features/chat/chat_header.dart';
import 'package:sardry/features/chat/chat_settings.dart';
import 'package:sardry/features/chat/chat_settings_button.dart';
import 'package:sardry/features/chat/members_toggle.dart';
import 'package:sardry/features/chat/threads_toggle.dart';
import 'package:sardry/features/notifications/room_notification_provider.dart';
import 'package:sardry/features/notifications/room_notification_rules.dart';
import 'package:sardry/features/spaces/room_leave_action.dart';
import 'package:sardry/features/voice/voice_controller.dart';
import 'package:sardry/features/voice/voice_models.dart';
import 'package:sardry/features/voice/voice_providers.dart';
import 'package:sardry/l10n/generated/app_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _MockClient extends Mock implements Client {}

class _MockRoom extends Mock implements Room {}

class _MockStrippedStateEvent extends Mock implements StrippedStateEvent {}

class _MockVoiceController extends Mock implements VoiceController {}

SpaceChild _spaceChild(String roomId) {
  final event = _MockStrippedStateEvent();
  when(() => event.type).thenReturn(EventTypes.SpaceChild);
  when(() => event.stateKey).thenReturn(roomId);
  when(() => event.content).thenReturn(const <String, Object?>{});
  return SpaceChild.fromState(event);
}

_MockRoom _spaceRoom(
  String id,
  String name,
  List<SpaceChild> children, {
  bool muted = false,
}) {
  final room = _MockRoom();
  when(() => room.id).thenReturn(RoomId(id));
  when(() => room.membership).thenReturn(Membership.join);
  when(() => room.isSpace).thenReturn(true);
  when(() => room.getLocalizedDisplayname()).thenReturn(name);
  when(() => room.spaceChildren).thenReturn(children);
  when(() => room.roomAccountData).thenReturn(
    muted
        ? {
            kSpaceNotificationAccountDataType: BasicEvent(
              type: kSpaceNotificationAccountDataType,
              content: const {'muted': true},
            ),
          }
        : const {},
  );
  return room;
}

_MockClient _clientWithRooms(List<Room> rooms) {
  final client = _MockClient();
  when(() => client.rooms).thenReturn(rooms);
  when(() => client.getRoomById(any())).thenAnswer((inv) {
    final id = inv.positionalArguments.first as RoomId;
    for (final room in rooms) {
      if (room.id == id) return room;
    }
    return null;
  });
  return client;
}

class _FixedRoomNotificationNotifier extends RoomNotificationNotifier {
  _FixedRoomNotificationNotifier(this.initial);

  final RoomNotificationOverrides initial;

  @override
  RoomNotificationOverrides build() => initial;
}

class _LeaveHarness extends ConsumerWidget {
  const _LeaveHarness({required this.room, this.doubleCall = false});
  final Room room;
  final bool doubleCall;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      body: Center(
        child: TextButton(
          onPressed: () {
            if (doubleCall) {
              unawaited(confirmAndLeaveRoom(context, ref, room));
              unawaited(confirmAndLeaveRoom(context, ref, room));
            } else {
              unawaited(confirmAndLeaveRoom(context, ref, room));
            }
          },
          child: const Text('leave-room'),
        ),
      ),
    );
  }
}

_MockRoom _room() {
  final room = _MockRoom();
  when(() => room.id).thenReturn(const RoomId('!room:example.org'));
  when(() => room.membership).thenReturn(Membership.join);
  when(() => room.isSpace).thenReturn(false);
  when(() => room.isDirectChat).thenReturn(false);
  when(() => room.getLocalizedDisplayname()).thenReturn('general');
  when(() => room.topic).thenReturn('');
  when(() => room.encrypted).thenReturn(false);
  when(() => room.leave()).thenAnswer((_) async {});
  when(() => room.getState(EventTypes.RoomCreate)).thenReturn(null);
  return room;
}

Future<ProviderContainer> _pumpChatHeader(
  WidgetTester tester, {
  required Room room,
  required Size size,
  bool showRightPanel = true,
  bool isDesktop = true,
  VoidCallback? onOpenMembers,
  RoomNotificationOverrides? notificationOverrides,
  _MockClient? client,
  String? selectedSpaceId,
}) async {
  final resolvedClient = client ?? _MockClient();
  if (client == null) {
    when(() => resolvedClient.rooms).thenReturn(const []);
  }
  final container = ProviderContainer(
    overrides: [
      clientProvider.overrideWithValue(resolvedClient),
      isDesktopPlatformProvider.overrideWithValue(isDesktop),
      voiceCallStateProvider.overrideWithValue(
        const AsyncData(VoiceCallState()),
      ),
      if (notificationOverrides != null)
        roomNotificationProvider.overrideWith(
          () => _FixedRoomNotificationNotifier(notificationOverrides),
        ),
    ],
  );
  addTearDown(container.dispose);
  if (!showRightPanel) {
    container.read(navProvider.notifier).toggleRightPanel();
  }
  if (selectedSpaceId != null) {
    container.read(navProvider.notifier).selectSpace(selectedSpaceId);
  }

  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        theme: buildAppTheme(AppBuiltinThemes.green.dark),
        locale: const Locale('ja'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: ChatHeader(room: room, onOpenMembers: onOpenMembers),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return container;
}

Future<ProviderContainer> _pumpLeaveHarness(
  WidgetTester tester, {
  required Room room,
  VoiceCallState callState = const VoiceCallState(),
  VoiceController? voiceController,
  bool doubleCall = false,
}) async {
  final container = ProviderContainer(
    overrides: [
      voiceCallStateProvider.overrideWithValue(AsyncData(callState)),
      if (voiceController != null)
        voiceControllerProvider.overrideWithValue(voiceController),
    ],
  );
  addTearDown(container.dispose);
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        theme: buildAppTheme(AppBuiltinThemes.green.dark),
        locale: const Locale('ja'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: _LeaveHarness(room: room, doubleCall: doubleCall),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return container;
}

void main() {
  final l10n = lookupAppLocalizations(const Locale('ja'));

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  void expectRightButtonsInHeader(WidgetTester tester) {
    final headerRect = tester.getRect(find.byType(ChatHeader));
    final settingsRect = tester.getRect(find.byType(ChatSettingsButton));
    final threadsRect = tester.getRect(find.byType(ThreadsToggle));
    expect(headerRect.contains(settingsRect.center), isTrue);
    expect(headerRect.contains(threadsRect.center), isTrue);
    expect(headerRect.right - settingsRect.right, inInclusiveRange(0, 24));
    expect(threadsRect.right, lessThan(settingsRect.left));
  }

  testWidgets('デスクトップではスレッド・メンバー・表示設定ボタンを表示する', (tester) async {
    await _pumpChatHeader(
      tester,
      room: _room(),
      size: const Size(1200, 700),
      showRightPanel: true,
    );

    expect(find.byType(ThreadsToggle), findsOneWidget);
    expect(find.byType(MembersToggle), findsOneWidget);
    expect(find.byType(ChatSettingsButton), findsOneWidget);
    expect(find.byTooltip(l10n.chatThreads), findsOneWidget);
    expect(find.byTooltip(l10n.chatMembers), findsOneWidget);
    expect(find.byTooltip(l10n.roomSettings), findsOneWidget);
    expectRightButtonsInHeader(tester);

    final membersRect = tester.getRect(find.byType(MembersToggle));
    final settingsRect = tester.getRect(find.byType(ChatSettingsButton));
    expect(membersRect.right, lessThan(settingsRect.left));
  });

  testWidgets('デスクトップで右パネルが閉じているときもメンバーボタンを表示する', (tester) async {
    await _pumpChatHeader(
      tester,
      room: _room(),
      size: const Size(1200, 700),
      showRightPanel: false,
    );

    expect(find.byType(MembersToggle), findsOneWidget);
    expect(find.byTooltip(l10n.chatMembers), findsOneWidget);
    expectRightButtonsInHeader(tester);
  });

  testWidgets('デスクトップのコンパクトレイアウトではメンバーボタンでドロワーを開く', (tester) async {
    var opened = false;
    await _pumpChatHeader(
      tester,
      room: _room(),
      size: const Size(800, 700),
      showRightPanel: true,
      onOpenMembers: () => opened = true,
    );

    expect(find.byType(MembersToggle), findsOneWidget);
    expectRightButtonsInHeader(tester);

    await tester.tap(find.byType(MembersToggle));
    expect(opened, isTrue);
  });

  testWidgets('モバイルではメンバーボタンを表示せず、スレッドと表示設定ボタンを表示する', (tester) async {
    await _pumpChatHeader(
      tester,
      room: _room(),
      size: const Size(400, 700),
      showRightPanel: true,
      isDesktop: false,
    );

    expect(find.byType(MembersToggle), findsNothing);
    expect(find.byIcon(Icons.group_outlined), findsNothing);
    expect(find.byType(ThreadsToggle), findsOneWidget);
    expect(find.byType(ChatSettingsButton), findsOneWidget);
    expect(find.byTooltip(l10n.chatThreads), findsOneWidget);
    expect(find.byTooltip(l10n.roomSettings), findsOneWidget);
    expectRightButtonsInHeader(tester);
  });

  testWidgets('スレッドボタンでスレッド一覧の表示状態を切り替える', (tester) async {
    final container = await _pumpChatHeader(
      tester,
      room: _room(),
      size: const Size(1200, 700),
    );
    expect(container.read(navProvider).showThreadList, isFalse);

    await tester.tap(find.byType(ThreadsToggle));
    await tester.pump();
    expect(container.read(navProvider).showThreadList, isTrue);
    final context = tester.element(find.byType(ThreadsToggle));
    final activeIcon = tester.widget<Icon>(
      find.descendant(
        of: find.byType(ThreadsToggle),
        matching: find.byIcon(Icons.forum_outlined),
      ),
    );
    expect(activeIcon.color, context.appColors.accentBright);

    await tester.tap(find.byType(ThreadsToggle));
    await tester.pump();
    expect(container.read(navProvider).showThreadList, isFalse);
  });

  testWidgets('設定メニューにはスレッド返信の切替とルーム退出があり、開いたままトグルできメニュー外タップで閉じる', (
    tester,
  ) async {
    final container = await _pumpChatHeader(
      tester,
      room: _room(),
      size: const Size(1200, 700),
    );
    expect(
      container.read(chatSettingsProvider).value?.showThreadRepliesInTimeline,
      isTrue,
    );

    await tester.tap(find.byType(ChatSettingsButton));
    await tester.pumpAndSettle();
    final toggleItem = find.byType(SardryPopupMenuToggleItem<String>);
    expect(toggleItem, findsOneWidget);
    expect(find.byType(SardryMenuToggleSwitch), findsOneWidget);
    expect(
      find.descendant(
        of: toggleItem,
        matching: find.byIcon(Icons.forum_outlined),
      ),
      findsOneWidget,
    );
    expect(find.byIcon(Icons.logout), findsOneWidget);
    expect(find.text(l10n.chatThreadRepliesShowInTimeline), findsOneWidget);
    expect(find.text(l10n.roomLeave), findsOneWidget);

    final repliesMenuFinder = find.ancestor(
      of: find.text(l10n.chatThreadRepliesShowInTimeline),
      matching: find.byType(SardryPopupMenuToggleItem<String>),
    );
    SardryMenuToggleSwitch toggleSwitch() =>
        tester.widget<SardryMenuToggleSwitch>(
          find.descendant(
            of: repliesMenuFinder,
            matching: find.byType(SardryMenuToggleSwitch),
          ),
        );
    expect(toggleSwitch().value, isTrue);

    await tester.tap(repliesMenuFinder);
    await tester.pumpAndSettle();
    expect(
      container.read(chatSettingsProvider).value?.showThreadRepliesInTimeline,
      isFalse,
    );
    // メニューは開いたままトグル表示が切り替わる。
    expect(find.text(l10n.chatThreadRepliesShowInTimeline), findsOneWidget);
    expect(toggleSwitch().value, isFalse);

    // 開いたまま再度トグルして元に戻せる。
    await tester.tap(repliesMenuFinder);
    await tester.pumpAndSettle();
    expect(
      container.read(chatSettingsProvider).value?.showThreadRepliesInTimeline,
      isTrue,
    );
    expect(toggleSwitch().value, isTrue);

    // メニュー外タップで閉じる。
    await tester.tapAt(const Offset(2, 2));
    await tester.pumpAndSettle();
    expect(find.text(l10n.chatThreadRepliesShowInTimeline), findsNothing);
    expect(find.byType(SardryPopupMenuToggleItem<String>), findsNothing);
  });

  group('ルームから退出', () {
    const roomId = '!room:example.org';

    Future<void> openLeaveDialog(WidgetTester tester) async {
      await tester.tap(find.byType(ChatSettingsButton));
      await tester.pumpAndSettle();
      await tester.tap(find.text(l10n.roomLeave));
      await tester.pumpAndSettle();
    }

    testWidgets('確認をキャンセルすると退出せずナビゲーションも維持する', (tester) async {
      final room = _room();
      final container = await _pumpChatHeader(
        tester,
        room: room,
        size: const Size(1200, 700),
      );
      container
          .read(navProvider.notifier)
          .openRoom(roomId, view: MainView.voice);
      await tester.pump();

      await openLeaveDialog(tester);
      expect(find.byType(AlertDialog), findsOneWidget);
      expect(find.text(l10n.roomLeaveConfirmTitle), findsOneWidget);
      expect(find.text(l10n.roomLeaveConfirmBody('general')), findsOneWidget);

      await tester.tap(find.text(l10n.commonCancel));
      await tester.pumpAndSettle();

      verifyNever(() => room.leave());
      final nav = container.read(navProvider);
      expect(nav.roomId, roomId);
      expect(nav.mainView, MainView.voice);
    });

    testWidgets('危険色の確定ボタンで退出すると room.leave とナビゲーションを整理する', (tester) async {
      final room = _room();
      final container = await _pumpChatHeader(
        tester,
        room: room,
        size: const Size(1200, 700),
      );
      final nav = container.read(navProvider.notifier);
      nav.openRoom(roomId, view: MainView.voice);
      nav.openThread(r'$root');
      await tester.pump();

      await openLeaveDialog(tester);
      final confirmButton = tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, l10n.roomLeaveAction),
      );
      final context = tester.element(find.byType(AlertDialog));
      expect(
        confirmButton.style?.backgroundColor?.resolve({}),
        context.appColors.danger,
      );

      await tester.tap(find.text(l10n.roomLeaveAction));
      await tester.pumpAndSettle();

      verify(() => room.leave()).called(1);
      final state = container.read(navProvider);
      expect(state.roomId, isNull);
      expect(state.mainView, MainView.chat);
      expect(state.threadRootId, isNull);
      expect(state.rightPanel, RightPanel.members);
      expect(state.showVoiceChatPane, isFalse);
      expect(state.showThreadList, isFalse);
      expect(state.lastRoomBySpace.values, isNot(contains(roomId)));
    });

    testWidgets('退出に失敗するとスナックバーを表示しナビゲーションを維持する', (tester) async {
      final room = _room();
      when(() => room.leave()).thenAnswer((_) async => throw Exception('fail'));
      final container = await _pumpChatHeader(
        tester,
        room: room,
        size: const Size(1200, 700),
      );
      container.read(navProvider.notifier).openRoom(roomId);
      await tester.pump();

      await openLeaveDialog(tester);
      await tester.tap(find.text(l10n.roomLeaveAction));
      await tester.pumpAndSettle();

      verify(() => room.leave()).called(1);
      expect(find.text(l10n.roomLeaveFailed), findsOneWidget);
      expect(container.read(navProvider).roomId, roomId);
    });

    testWidgets('招待中ルームの設定メニューには退出項目と区切り線を出さない', (tester) async {
      final room = _room();
      when(() => room.membership).thenReturn(Membership.invite);
      await _pumpChatHeader(tester, room: room, size: const Size(1200, 700));

      await tester.tap(find.byType(ChatSettingsButton));
      await tester.pumpAndSettle();
      expect(find.text(l10n.chatThreadRepliesShowInTimeline), findsOneWidget);
      expect(find.text(l10n.roomLeave), findsNothing);
      expect(find.byType(PopupMenuDivider), findsNothing);
    });
  });

  group('confirmAndLeaveRoom', () {
    const roomId = '!room:example.org';

    testWidgets('同じルームへの連続呼び出しは1回のダイアログと退出だけで完了後は再試行できる', (tester) async {
      final room = _room();
      await _pumpLeaveHarness(tester, room: room, doubleCall: true);

      await tester.tap(find.text('leave-room'));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsOneWidget);
      verifyNever(() => room.leave());

      await tester.tap(find.text(l10n.roomLeaveAction));
      await tester.pumpAndSettle();
      verify(() => room.leave()).called(1);

      await tester.tap(find.text('leave-room'));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsOneWidget);
      await tester.tap(find.text(l10n.roomLeaveAction));
      await tester.pumpAndSettle();
      verify(() => room.leave()).called(1);
    });

    testWidgets('キャンセル後・失敗後もガードが解除され再試行できる', (tester) async {
      final room = _room();
      var attempts = 0;
      when(() => room.leave()).thenAnswer((_) async {
        attempts++;
        if (attempts == 1) throw Exception('fail');
      });
      final container = await _pumpLeaveHarness(tester, room: room);
      container.read(navProvider.notifier).openRoom(roomId);
      await tester.pump();

      await tester.tap(find.text('leave-room'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(l10n.commonCancel));
      await tester.pumpAndSettle();
      verifyNever(() => room.leave());

      await tester.tap(find.text('leave-room'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(l10n.roomLeaveAction));
      await tester.pumpAndSettle();
      verify(() => room.leave()).called(1);
      expect(find.text(l10n.roomLeaveFailed), findsOneWidget);
      expect(container.read(navProvider).roomId, roomId);

      await tester.tap(find.text('leave-room'));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsOneWidget);
      await tester.tap(find.text(l10n.roomLeaveAction));
      await tester.pumpAndSettle();
      verify(() => room.leave()).called(1);
      expect(container.read(navProvider).roomId, isNull);
    });

    testWidgets('別ルームで通話中でも退出対象が別ルームなら通話を切断しない', (tester) async {
      final room = _room();
      final vc = _MockVoiceController();
      when(() => vc.leave()).thenAnswer((_) async {});
      await _pumpLeaveHarness(
        tester,
        room: room,
        voiceController: vc,
        callState: const VoiceCallState(
          roomId: '!other:example.org',
          status: VoiceConnectionStatus.connected,
        ),
      );

      await tester.tap(find.text('leave-room'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(l10n.roomLeaveAction));
      await tester.pumpAndSettle();

      verifyNever(() => vc.leave());
      verify(() => room.leave()).called(1);
    });

    testWidgets('アクティブ通話中の確認をキャンセルすると通話切断も退出も呼ばない', (tester) async {
      final room = _room();
      final vc = _MockVoiceController();
      when(() => vc.leave()).thenAnswer((_) async {});
      await _pumpLeaveHarness(
        tester,
        room: room,
        voiceController: vc,
        callState: const VoiceCallState(
          roomId: roomId,
          status: VoiceConnectionStatus.connected,
        ),
      );

      await tester.tap(find.text('leave-room'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(l10n.commonCancel));
      await tester.pumpAndSettle();

      verifyNever(() => vc.leave());
      verifyNever(() => room.leave());
    });

    testWidgets('VoiceController.leave が例外を投げると退出せずスナックバーを出し再試行できる', (
      tester,
    ) async {
      final room = _room();
      final vc = _MockVoiceController();
      var calls = 0;
      when(() => vc.leave()).thenAnswer((_) async {
        calls++;
        if (calls == 1) throw Exception('voice fail');
      });
      final container = await _pumpLeaveHarness(
        tester,
        room: room,
        voiceController: vc,
        callState: const VoiceCallState(
          roomId: roomId,
          status: VoiceConnectionStatus.connected,
        ),
      );
      container
          .read(navProvider.notifier)
          .openRoom(roomId, view: MainView.voice);
      await tester.pump();

      await tester.tap(find.text('leave-room'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(l10n.roomLeaveAction));
      await tester.pumpAndSettle();

      verify(() => vc.leave()).called(1);
      verifyNever(() => room.leave());
      expect(container.read(navProvider).roomId, roomId);
      expect(find.text(l10n.roomLeaveFailed), findsOneWidget);

      await tester.tap(find.text('leave-room'));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsOneWidget);
      await tester.tap(find.text(l10n.roomLeaveAction));
      await tester.pumpAndSettle();

      verify(() => vc.leave()).called(1);
      verify(() => room.leave()).called(1);
      expect(container.read(navProvider).roomId, isNull);
    });
  });

  group('ルーム通知設定', () {
    testWidgets('ミュート中ルームはヘッダーにミュートアイコンとツールチップを表示する', (tester) async {
      final room = _room();
      await _pumpChatHeader(
        tester,
        room: room,
        size: const Size(1200, 700),
        notificationOverrides: const RoomNotificationOverrides(
          roomLevels: {'!room:example.org': RoomNotificationLevel.muted},
        ),
      );

      expect(find.byIcon(Icons.notifications_off_outlined), findsOneWidget);
      expect(find.byTooltip(l10n.roomNotificationMutedTooltip), findsOneWidget);
    });

    testWidgets('設定メニューに通知設定と右端の状態ラベルを表示し、ダイアログを開く', (tester) async {
      final room = _room();
      await _pumpChatHeader(
        tester,
        room: room,
        size: const Size(1200, 700),
        notificationOverrides: const RoomNotificationOverrides(
          roomLevels: {'!room:example.org': RoomNotificationLevel.mentionsOnly},
        ),
      );

      await tester.tap(find.byType(ChatSettingsButton));
      await tester.pumpAndSettle();
      final itemFinder = find.ancestor(
        of: find.text(l10n.roomNotificationSettings),
        matching: find.byType(SardryPopupMenuActionItem<String>),
      );
      expect(itemFinder, findsOneWidget);
      expect(
        find.descendant(
          of: itemFinder,
          matching: find.text(l10n.roomNotificationMentionsShort),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: itemFinder,
          matching: find.byIcon(Icons.alternate_email),
        ),
        findsOneWidget,
      );

      await tester.tap(find.text(l10n.roomNotificationSettings));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsOneWidget);
      for (final level in RoomNotificationLevel.values) {
        expect(find.text(level.label(l10n)), findsOneWidget);
      }
    });

    testWidgets('子スペースのみミュートのルームはメニューがミュート表示になりダイアログにバナーが出る', (tester) async {
      final room = _room();
      final child = _spaceRoom('!child:example.org', '雑談カテゴリ', [
        _spaceChild('!room:example.org'),
      ], muted: true);
      final root = _spaceRoom('!space:example.org', 'スペース A', [
        _spaceChild('!child:example.org'),
      ]);
      final client = _clientWithRooms([root, child, room]);
      await _pumpChatHeader(
        tester,
        room: room,
        size: const Size(1200, 700),
        client: client,
      );

      await tester.tap(find.byType(ChatSettingsButton));
      await tester.pumpAndSettle();
      final itemFinder = find.ancestor(
        of: find.text(l10n.roomNotificationSettings),
        matching: find.byType(SardryPopupMenuActionItem<String>),
      );
      expect(
        find.descendant(
          of: itemFinder,
          matching: find.byIcon(Icons.notifications_off_outlined),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: itemFinder,
          matching: find.text(l10n.roomNotificationMuted),
        ),
        findsOneWidget,
      );

      await tester.tap(find.text(l10n.roomNotificationSettings));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsOneWidget);
      expect(
        find.text(l10n.roomNotificationMutedBySpaceNote('雑談カテゴリ')),
        findsOneWidget,
      );
    });

    testWidgets('複数スペース共有ルームは選択中スペースがミュートでも他スペース未ミュートなら未ミュート表示になる', (
      tester,
    ) async {
      final room = _room();
      final spaceA = _spaceRoom('!space-a:example.org', 'Space A', [
        _spaceChild('!room:example.org'),
      ], muted: true);
      final spaceB = _spaceRoom('!space-b:example.org', 'Space B', [
        _spaceChild('!room:example.org'),
      ]);
      final client = _clientWithRooms([spaceA, spaceB, room]);
      await _pumpChatHeader(
        tester,
        room: room,
        size: const Size(1200, 700),
        client: client,
        selectedSpaceId: '!space-a:example.org',
      );

      await tester.tap(find.byType(ChatSettingsButton));
      await tester.pumpAndSettle();
      final itemFinder = find.ancestor(
        of: find.text(l10n.roomNotificationSettings),
        matching: find.byType(SardryPopupMenuActionItem<String>),
      );
      expect(
        find.descendant(
          of: itemFinder,
          matching: find.byIcon(Icons.notifications_outlined),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: itemFinder,
          matching: find.text(l10n.roomNotificationMuted),
        ),
        findsNothing,
      );
      expect(
        find.descendant(
          of: itemFinder,
          matching: find.text(l10n.roomNotificationMentionsShort),
        ),
        findsNothing,
      );
    });
  });
}
