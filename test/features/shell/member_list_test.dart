// 右カラムとルーム情報の表示に関する回帰テスト。

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sardry/app/navigation.dart';
import 'package:sardry/app/theme.dart';
import 'package:sardry/app/widgets/mv_avatar.dart';
import 'package:sardry/core/client_manager.dart';
import 'package:sardry/features/shell/member_list.dart';
import 'package:sardry/features/voice/voice_models.dart';
import 'package:sardry/features/voice/voice_providers.dart';
import 'package:sardry/l10n/generated/app_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _MockClient extends Mock implements Client {}

class _MockRoom extends Mock implements Room {}

class _MockUser extends Mock implements User {}

const _roomId = '!room:example.org';
const _voiceRoomId = '!voice:example.org';

_MockRoom _room({Map<String, PowerLevel> powerLevels = const {}}) {
  final room = _MockRoom();
  when(() => room.id).thenReturn(const RoomId(_roomId));
  when(() => room.encrypted).thenReturn(true);
  when(() => room.getState(EventTypes.RoomCreate)).thenReturn(null);
  when(() => room.getPowerLevelByUserId(any())).thenAnswer((invocation) {
    final userId = invocation.positionalArguments.first as UserId;
    return powerLevels[userId.toString()] ?? PowerLevel.user;
  });
  return room;
}

_MockUser _user(String id, String displayName) {
  final user = _MockUser();
  when(() => user.id).thenReturn(UserId(id));
  when(() => user.calcDisplayname()).thenReturn(displayName);
  when(() => user.avatarUrl).thenReturn(null);
  return user;
}

_MockClient _client(
  Room? room, {
  String? userId,
  List<Room> rooms = const <Room>[],
}) {
  final client = _MockClient();
  when(() => client.userID).thenReturn(userId == null ? null : UserId(userId));
  when(() => client.rooms).thenReturn(rooms);
  when(() => client.getRoomById(const RoomId(_roomId))).thenReturn(room);
  return client;
}

Future<ProviderContainer> _pumpRoomInfo(
  WidgetTester tester, {
  required Room room,
}) async {
  final container = ProviderContainer(
    overrides: [
      clientProvider.overrideWithValue(_client(room)),
      voiceCallStateProvider.overrideWith(
        (ref) => Stream.value(
          const VoiceCallState(
            roomId: _roomId,
            status: VoiceConnectionStatus.connected,
            e2ee: true,
          ),
        ),
      ),
    ],
  );
  addTearDown(container.dispose);

  tester.view.physicalSize = const Size(800, 600);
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
        home: const Scaffold(
          body: Center(
            child: SizedBox(width: 240, child: RoomInfoWidget(roomId: _roomId)),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return container;
}

Future<void> _pumpRightColumn(
  WidgetTester tester, {
  required Room room,
  required Size size,
}) async {
  final container = ProviderContainer(
    overrides: [
      clientProvider.overrideWithValue(_client(room)),
      syncTickProvider.overrideWithValue(const AsyncData(0)),
      roomMembersProvider(_roomId).overrideWith((ref) async => const <User>[]),
      voiceCallStateProvider.overrideWith(
        (ref) => Stream.value(const VoiceCallState()),
      ),
    ],
  );
  addTearDown(container.dispose);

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
        home: const Scaffold(
          body: Center(child: RightColumn(roomId: _roomId)),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _pumpMemberList(
  WidgetTester tester, {
  required Room? room,
  required List<User> users,
  String? selfUserId,
  List<Room> rooms = const <Room>[],
  Map<String, List<VoiceParticipant>> voiceParticipants = const {},
  AppPalette? palette,
}) async {
  final container = ProviderContainer(
    overrides: [
      clientProvider.overrideWithValue(
        _client(room, userId: selfUserId, rooms: rooms),
      ),
      syncTickProvider.overrideWithValue(const AsyncData(0)),
      roomMembersProvider(_roomId).overrideWith((ref) async => users),
      for (final entry in voiceParticipants.entries)
        roomVoiceParticipantsProvider(entry.key)
            .overrideWith((ref) => Stream.value(entry.value)),
    ],
  );
  addTearDown(container.dispose);

  tester.view.physicalSize = const Size(400, 800);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        theme: buildAppTheme(palette ?? AppBuiltinThemes.green.dark),
        locale: const Locale('ja'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: const Scaffold(
          body: SizedBox(width: 240, child: MemberList(roomId: _roomId)),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  final l10n = lookupAppLocalizations(const Locale('ja'));

  setUpAll(() {
    registerFallbackValue(const UserId('@fallback:example.org'));
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('memberRoleGroupOf', () {
    test('オーナーおよび PL 100 以上を admin に分類する', () {
      expect(memberRoleGroupOf(PowerLevel.owner), MemberRoleGroup.admin);
      expect(memberRoleGroupOf(PowerLevel(150)), MemberRoleGroup.admin);
      expect(memberRoleGroupOf(PowerLevel(100)), MemberRoleGroup.admin);
    });

    test('PL 50 以上 100 未満を moderator に分類する', () {
      expect(memberRoleGroupOf(PowerLevel(99)), MemberRoleGroup.moderator);
      expect(memberRoleGroupOf(PowerLevel(50)), MemberRoleGroup.moderator);
    });

    test('PL 50 未満を member に分類する', () {
      expect(memberRoleGroupOf(PowerLevel(49)), MemberRoleGroup.member);
      expect(memberRoleGroupOf(PowerLevel(0)), MemberRoleGroup.member);
      expect(memberRoleGroupOf(PowerLevel(-10)), MemberRoleGroup.member);
    });
  });

  group('MemberList', () {
    testWidgets('ロールごとのセクションに分けて権限降順・表示名昇順で表示する', (tester) async {
      final users = <User>[
        _user('@member_b:example.org', 'Beta'),
        _user('@member_a:example.org', 'alpha'),
        _user('@mod_low:example.org', 'ModLow'),
        _user('@mod_high:example.org', 'ModHigh'),
        _user('@admin:example.org', 'AdminUser'),
        _user('@owner:example.org', 'OwnerUser'),
      ];
      final room = _room(
        powerLevels: {
          '@owner:example.org': PowerLevel.owner,
          '@admin:example.org': PowerLevel.admin,
          '@mod_high:example.org': PowerLevel(80),
          '@mod_low:example.org': PowerLevel.moderator,
          '@member_a:example.org': PowerLevel.user,
          '@member_b:example.org': PowerLevel.user,
        },
      );

      await _pumpMemberList(tester, room: room, users: users);

      expect(find.text(l10n.shellAdminsSection(2)), findsOneWidget);
      expect(find.text(l10n.shellModeratorsSection(2)), findsOneWidget);
      expect(find.text(l10n.shellMembersSection(2)), findsOneWidget);

      final orderedTexts = [
        l10n.shellAdminsSection(2),
        'OwnerUser',
        'AdminUser',
        l10n.shellModeratorsSection(2),
        'ModHigh',
        'ModLow',
        l10n.shellMembersSection(2),
        'alpha',
        'Beta',
      ];
      final ys = [
        for (final label in orderedTexts)
          tester.getTopLeft(find.text(label)).dy,
      ];
      for (var i = 1; i < ys.length; i++) {
        expect(
          ys[i],
          greaterThan(ys[i - 1]),
          reason: '${orderedTexts[i]} は ${orderedTexts[i - 1]} より下にあること',
        );
      }
    });

    testWidgets('該当者が 0 人のロールセクションは表示しない', (tester) async {
      final users = <User>[
        _user('@admin:example.org', 'AdminUser'),
        _user('@member:example.org', 'MemberUser'),
      ];
      final room = _room(
        powerLevels: {
          '@admin:example.org': PowerLevel.admin,
          '@member:example.org': PowerLevel.user,
        },
      );

      await _pumpMemberList(tester, room: room, users: users);

      expect(find.text(l10n.shellAdminsSection(1)), findsOneWidget);
      expect(find.text(l10n.shellModeratorsSection(0)), findsNothing);
      expect(find.text(l10n.shellMembersSection(1)), findsOneWidget);
    });

    testWidgets('オンラインドットやグレーアウトを付けず、自分表記と通話参加中表示を維持する', (tester) async {
      final voiceRoom = _MockRoom();
      when(() => voiceRoom.id).thenReturn(const RoomId(_voiceRoomId));
      when(() => voiceRoom.membership).thenReturn(Membership.join);
      when(() => voiceRoom.getLocalizedDisplayname()).thenReturn('雑談ボイス');

      final users = <User>[
        _user('@me:example.org', 'Alice'),
        _user('@bob:example.org', 'Bob'),
      ];
      final room = _room(
        powerLevels: {
          '@me:example.org': PowerLevel.admin,
          '@bob:example.org': PowerLevel.user,
        },
      );

      await _pumpMemberList(
        tester,
        room: room,
        users: users,
        selfUserId: '@me:example.org',
        rooms: [voiceRoom],
        voiceParticipants: {
          _voiceRoomId: const [
            VoiceParticipant(
              userId: '@me:example.org',
              deviceId: 'DEV_ALICE',
              displayName: 'Alice',
              isLocal: true,
            ),
            VoiceParticipant(
              userId: '@bob:example.org',
              deviceId: 'DEV_BOB',
              displayName: 'Bob',
              isMuted: true,
            ),
          ],
        },
      );

      expect(find.text(l10n.shellSelf('Alice')), findsOneWidget);
      expect(find.text('Bob'), findsOneWidget);
      expect(find.text(l10n.shellInCall('雑談ボイス')), findsOneWidget);
      expect(find.text(l10n.shellInCallMuted('雑談ボイス')), findsOneWidget);

      final avatars = tester.widgetList<MvAvatar>(find.byType(MvAvatar));
      expect(avatars.length, 2);
      for (final avatar in avatars) {
        expect(avatar.presence, PresenceDot.none);
        expect(avatar.dim, isFalse);
      }
    });

    testWidgets('ルームが見つからない場合でもクラッシュせず全員をメンバーとして表示する', (tester) async {
      final users = <User>[
        _user('@member_b:example.org', 'Beta'),
        _user('@member_a:example.org', 'alpha'),
      ];

      await _pumpMemberList(tester, room: null, users: users);

      expect(tester.takeException(), isNull);
      expect(find.text(l10n.shellAdminsSection(2)), findsNothing);
      expect(find.text(l10n.shellModeratorsSection(2)), findsNothing);
      expect(find.text(l10n.shellMembersSection(2)), findsOneWidget);
      expect(
        tester.getTopLeft(find.text('alpha')).dy,
        lessThan(tester.getTopLeft(find.text('Beta')).dy),
      );
    });

    testWidgets('メンバーが 0 人のときはセクション見出しを表示しない', (tester) async {
      await _pumpMemberList(tester, room: _room(), users: const <User>[]);

      expect(tester.takeException(), isNull);
      expect(find.text(l10n.shellAdminsSection(0)), findsNothing);
      expect(find.text(l10n.shellModeratorsSection(0)), findsNothing);
      expect(find.text(l10n.shellMembersSection(0)), findsNothing);
    });

    testWidgets('同一権限・同一表示名はユーザー ID 昇順で並べる', (tester) async {
      final users = <User>[
        _user('@b:example.org', 'SameName'),
        _user('@a:example.org', 'SameName'),
      ];

      await _pumpMemberList(tester, room: _room(), users: users);

      final seeds = tester
          .widgetList<MvAvatar>(find.byType(MvAvatar))
          .map((avatar) => avatar.seed)
          .toList();
      expect(seeds, ['@a:example.org', '@b:example.org']);
    });

    testWidgets('大文字小文字だけが異なる同名もユーザー ID 昇順で並べる', (tester) async {
      final users = <User>[
        _user('@b:example.org', 'alice'),
        _user('@a:example.org', 'ALICE'),
      ];

      await _pumpMemberList(tester, room: _room(), users: users);

      final seeds = tester
          .widgetList<MvAvatar>(find.byType(MvAvatar))
          .map((avatar) => avatar.seed)
          .toList();
      expect(seeds, ['@a:example.org', '@b:example.org']);
    });

    for (final (label, palette) in [
      ('ダークテーマ', AppBuiltinThemes.green.dark),
      ('ライトテーマ', AppBuiltinThemes.green.light),
    ]) {
      testWidgets('$labelで見出しとユーザー名にテーマの文字色トークンを使う', (tester) async {
        final users = <User>[
          _user('@admin:example.org', 'AdminUser'),
          _user('@member:example.org', 'Alice'),
        ];
        final room = _room(
          powerLevels: {
            '@admin:example.org': PowerLevel.admin,
            '@member:example.org': PowerLevel.user,
          },
        );

        await _pumpMemberList(
          tester,
          room: room,
          users: users,
          palette: palette,
        );

        final context = tester.element(find.byType(MemberList));
        expect(context.appColors.textStrong, palette.textStrong);
        expect(context.appColors.textDim, palette.textDim);

        final header = tester.widget<Text>(
          find.text(l10n.shellAdminsSection(1)),
        );
        expect(header.style?.color, context.appText.category.color);

        final userName = tester.widget<Text>(find.text('Alice'));
        expect(userName.style?.color, context.appText.user.color);
      });
    }
  });

  group('roomServerName', () {
    test('通常のドメインをそのまま返す', () {
      expect(roomServerName('!room:example.org'), 'example.org');
    });

    test('ポート付きドメインではポートまで含める', () {
      expect(roomServerName('!room:example.com:8448'), 'example.com:8448');
    });

    test('IPv6 リテラルを省略しない', () {
      expect(roomServerName('!room:[2001:db8::1]'), '[2001:db8::1]');
    });

    test('IPv6 リテラルとポートの組み合わせも省略しない', () {
      expect(roomServerName('!room:[2001:db8::1]:8448'), '[2001:db8::1]:8448');
    });
  });

  group('RightColumn', () {
    testWidgets('ヘッダーにメンバータイトルを表示する', (tester) async {
      await _pumpRightColumn(
        tester,
        room: _room(),
        size: const Size(1200, 700),
      );

      expect(find.text(l10n.shellMembersTab), findsOneWidget);
    });

    testWidgets('コンパクトレイアウトでもヘッダーにメンバータイトルを表示する', (tester) async {
      await _pumpRightColumn(tester, room: _room(), size: const Size(800, 700));

      expect(find.text(l10n.shellMembersTab), findsOneWidget);
    });
  });

  group('NavController right panel', () {
    test('スレッドからメンバーへ切り替えると threadRootId をクリアする', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final nav = container.read(navProvider.notifier);

      nav.openRoom(_roomId);
      nav.openThread(r'$root');
      expect(container.read(navProvider).rightPanel, RightPanel.thread);

      nav.setRightPanel(RightPanel.members);
      final state = container.read(navProvider);
      expect(state.rightPanel, RightPanel.members);
      expect(state.threadRootId, isNull);
      expect(state.showRightPanel, isTrue);
    });

    test('スレッドのルートが無い状態でスレッドを指定してもメンバー一覧として扱う', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final nav = container.read(navProvider.notifier);

      nav.openRoom(_roomId);
      nav.setRightPanel(RightPanel.thread);
      final state = container.read(navProvider);
      expect(state.rightPanel, RightPanel.members);
      expect(state.threadRootId, isNull);
      expect(state.showRightPanel, isTrue);
    });
  });

  group('RoomInfoWidget', () {
    testWidgets('ラベルの長さが違っても値は右揃えで一致する', (tester) async {
      await _pumpRoomInfo(tester, room: _room());

      final labels = [
        find.text(l10n.shellEncryption),
        find.text('RTC SFU'),
        find.text(l10n.shellServer),
      ];
      final values = [
        find.text(l10n.shellEncryptionMegolm),
        find.text('LiveKit（E2EE）'),
        find.text('example.org'),
      ];
      for (final label in labels) {
        expect(label, findsOneWidget);
      }
      for (final value in values) {
        expect(value, findsOneWidget);
      }

      // ラベルは左揃え。
      final labelLeft = tester.getTopLeft(labels.first).dx;
      for (final label in labels.skip(1)) {
        expect(tester.getTopLeft(label).dx, closeTo(labelLeft, 0.1));
      }

      // 値はカードの右端に揃い、長い値は省略される設定になっている。
      final rightEdges = [
        for (final value in values) tester.getTopRight(value).dx,
      ];
      for (final right in rightEdges.skip(1)) {
        expect(right, closeTo(rightEdges.first, 0.1));
      }
      for (final value in values) {
        final text = tester.widget<Text>(value);
        expect(text.textAlign, TextAlign.right);
        expect(text.overflow, TextOverflow.ellipsis);
        expect(text.maxLines, 1);
      }
    });
  });
}
