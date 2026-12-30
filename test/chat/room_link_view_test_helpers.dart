// ルームリンク表示テスト用の共通ヘルパー。

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:markdown/markdown.dart' as md;
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';
// `SpaceChild` は SDK の公開 API から export されていないが、
// `Room.spaceChildren` の要素型として組み立てる必要がある。
// ignore: implementation_imports
import 'package:matrix/src/utils/space_child.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sardry/app/navigation.dart';
import 'package:sardry/app/theme.dart';
import 'package:sardry/core/app_config.dart';
import 'package:sardry/core/client_manager.dart';
import 'package:sardry/features/chat/mention_view.dart';
import 'package:sardry/features/chat/message_body.dart';
import 'package:sardry/features/chat/room_link_view.dart';
import 'package:sardry/features/spaces/space_actions.dart';
import 'package:sardry/features/spaces/space_tree.dart';
import 'package:sardry/l10n/generated/app_localizations.dart';

class MockClient extends Mock implements Client {}

class MockRoom extends Mock implements Room {}

class MockStrippedStateEvent extends Mock implements StrippedStateEvent {}

class FakeDb extends Fake implements DatabaseApi {}

const testSpaceId = '!space:example.org';
const testTextId = '!text:example.org';
const testVoiceId = '!voice:example.org';
const testChildSpaceId = '!subspace:example.org';
const testTargetId = '!target:example.org';
const testOtherSpaceId = '!other-space:example.org';

MockStrippedStateEvent stateEvent(Map<String, Object?> content) {
  final event = MockStrippedStateEvent();
  when(() => event.content).thenReturn(content);
  return event;
}

MockRoom mockRoom({
  required String id,
  String? name,
  bool isSpace = false,
  bool voice = false,
  Membership membership = Membership.join,
  String canonicalAlias = '',
  List<SpaceChild> spaceChildren = const [],
}) {
  final room = MockRoom();
  when(() => room.id).thenReturn(RoomId(id));
  when(() => room.getLocalizedDisplayname()).thenReturn(name ?? id);
  when(() => room.isSpace).thenReturn(isSpace);
  when(() => room.membership).thenReturn(membership);
  when(() => room.canonicalAlias).thenReturn(RoomAlias(canonicalAlias));
  when(() => room.spaceChildren).thenReturn(spaceChildren);
  when(() => room.spaceParents).thenReturn(const []);
  final createEvent = voice
      ? stateEvent({'type': AppConfig.voiceRoomType})
      : null;
  when(() => room.getState(EventTypes.RoomCreate)).thenReturn(createEvent);
  return room;
}

SpaceChild spaceChild(String roomId, {List<String> via = const []}) {
  final event = stateEvent({'via': via});
  when(() => event.type).thenReturn(EventTypes.SpaceChild);
  when(() => event.stateKey).thenReturn(roomId);
  return SpaceChild.fromState(event);
}

MockClient mockClient({
  Map<String, Room> byId = const {},
  Map<String, Room> byAlias = const {},
  List<Room> rooms = const [],
}) {
  final client = MockClient();
  when(() => client.getRoomById(any())).thenAnswer((invocation) {
    final id = invocation.positionalArguments.first as RoomId;
    return byId[id.value];
  });
  when(() => client.getRoomByAlias(any())).thenAnswer((invocation) {
    final alias = invocation.positionalArguments.first as RoomAlias;
    return byAlias[alias.value];
  });
  when(() => client.rooms).thenReturn(rooms);
  when(() => client.userID).thenReturn(const UserId('@me:example.org'));
  return client;
}

Map<String, SpaceRoomInfo> spaceHierarchy({
  List<SpaceChildRef> children = const [
    SpaceChildRef(testTextId),
    SpaceChildRef(testVoiceId),
    SpaceChildRef(testChildSpaceId),
  ],
}) => {
  testSpaceId: SpaceRoomInfo(
    id: testSpaceId,
    name: '開発チーム',
    isSpace: true,
    joined: true,
    children: children,
  ),
  testTextId: const SpaceRoomInfo(
    id: testTextId,
    name: 'お知らせ',
    joined: false,
    canonicalAlias: '#news:example.org',
  ),
  testVoiceId: const SpaceRoomInfo(
    id: testVoiceId,
    name: '雑談通話',
    isVoice: true,
    joined: false,
  ),
  testChildSpaceId: const SpaceRoomInfo(
    id: testChildSpaceId,
    name: 'サブスペース',
    isSpace: true,
    joined: false,
  ),
};

Future<ProviderContainer> pumpMarkdown(
  WidgetTester tester, {
  required Client client,
  required String data,
  EventRoomLinkSet? roomLinks,
  EventMentionSet? mentions,
  Map<String, SpaceRoomInfo> hierarchy = const {},
  Future<Map<String, SpaceRoomInfo>> Function(String id)? loadHierarchy,
  String? spaceId,
  Room? room,
}) async {
  final container = ProviderContainer(
    overrides: [
      clientProvider.overrideWithValue(client),
      syncTickProvider.overrideWithValue(const AsyncData(0)),
      spaceHierarchyProvider.overrideWith(
        (ref, id) => loadHierarchy?.call(id) ?? Future.value(hierarchy),
      ),
    ],
  );
  addTearDown(container.dispose);
  if (spaceId != null) {
    container.read(navProvider.notifier).selectSpace(spaceId);
  }
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        theme: buildAppTheme(AppBuiltinThemes.green.dark),
        locale: const Locale('ja'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: MarkdownText(
            data,
            roomLinks: roomLinks,
            mentions: mentions,
            room: room,
          ),
        ),
      ),
    ),
  );
  await tester.pump();
  await tester.pump();
  return container;
}

String renderMarkdown(String data, EventRoomLinkSet links) {
  final document = md.Document(inlineSyntaxes: [RoomLinkInlineSyntax(links)]);
  final nodes = document.parseLines(data.split('\n'));
  return md.HtmlRenderer().render(nodes);
}
