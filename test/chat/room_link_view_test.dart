// ルームリンク（ルーム ID・エイリアス・matrix.to URL）の
// パース・インライン表示・タップ遷移のテスト。

import 'dart:ui' show SemanticsAction;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:logging/logging.dart' as lg;
import 'package:markdown/markdown.dart' as md;
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sardry/app/navigation.dart';
import 'package:sardry/app/theme.dart';
import 'package:sardry/features/chat/mention_view.dart';
import 'package:sardry/features/chat/room_link_view.dart';
import 'package:sardry/features/spaces/space_tree.dart';

import 'room_link_view_test_helpers.dart';

void main() {
  setUpAll(() {
    registerFallbackValue(const RoomId('!fallback:example.org'));
    registerFallbackValue(const RoomAlias('#fallback:example.org'));
    registerFallbackValue(<String>[]);
  });

  group('parseMatrixToRoomLink', () {
    test('Room v12 の !hash と via を抽出し MatrixRoomLink として値比較できる', () {
      final link = parseMatrixToRoomLink(
        'https://matrix.to/#/!AbCdEfGhIjKlMnOpQrStUvWxYz0123456789_-abcde?via=example.org',
      );
      expect(link, isNotNull);
      expect(link!.target, '!AbCdEfGhIjKlMnOpQrStUvWxYz0123456789_-abcde');
      expect(link.via, ['example.org']);
      expect(link.isRoomId, isTrue);
      expect(link.isAlias, isFalse);
      expect(
        link,
        const MatrixRoomLink(
          target: '!AbCdEfGhIjKlMnOpQrStUvWxYz0123456789_-abcde',
          via: ['example.org'],
        ),
      );
    });

    test('従来の !id:server・#alias:server・パーセントエンコード・大文字ホストを扱う', () {
      final idLink = parseMatrixToRoomLink(
        'http://matrix.to/#/!room:example.org?via=example.org',
      );
      expect(idLink?.target, '!room:example.org');
      expect(idLink?.via, ['example.org']);
      final encodedAlias = parseMatrixToRoomLink(
        'https://matrix.to/#/%23general%3Aexample.org',
      );
      expect(encodedAlias?.target, '#general:example.org');
      expect(encodedAlias?.isAlias, isTrue);
      expect(encodedAlias?.isRoomId, isFalse);
      final upper = parseMatrixToRoomLink(
        'HTTPS://MATRIX.TO/#/!room:example.org',
      );
      expect(upper?.target, '!room:example.org');
    });

    test('via は空文字・重複を除去して正規化する', () {
      final link = parseMatrixToRoomLink(
        'https://matrix.to/#/#general:example.org'
        '?via=hs2.example.org&via=hs1.example.org&via=hs2.example.org&via=',
      );
      expect(link?.via, ['hs2.example.org', 'hs1.example.org']);
      expect(
        link,
        const MatrixRoomLink(
          target: '#general:example.org',
          via: ['hs2.example.org', 'hs1.example.org'],
        ),
      );
      expect(
        link,
        isNot(
          const MatrixRoomLink(
            target: '#general:example.org',
            via: ['hs1.example.org', 'hs2.example.org'],
          ),
        ),
      );
      expect(
        const MatrixRoomLink(
          target: '!room:example.org',
          via: ['a.example.org', '', 'a.example.org'],
        ),
        const MatrixRoomLink(
          target: '!room:example.org',
          via: ['a.example.org'],
        ),
      );
    });

    test('matrix.to 以外やイベント・ユーザーリンク・不正な ID を除外する', () {
      const invalidUrls = <String?>[
        null,
        '',
        'not-a-url',
        'ftp://matrix.to/#/!room:example.org',
        'https://example.org/#/!room:example.org',
        'https://matrix.to/#/!room:example.org/\$event:example.org',
        'https://matrix.to/#/!room:example.org%2Fevent',
        'https://matrix.to/#/@alice:example.org',
        'https://matrix.to/#/',
        'https://matrix.to/#/?via=example.org',
        'https://matrix.to/#/%ZZ',
        'https://matrix.to/#/!',
        'https://matrix.to/#/!:example.org',
        'https://matrix.to/#/!room:',
        'https://matrix.to/#/!room%20x:example.org',
        'https://matrix.to/#/#general',
        'https://matrix.to/#/#:example.org',
        'https://matrix.to/#/#general:',
      ];
      for (final url in invalidUrls) {
        expect(parseMatrixToRoomLink(url), isNull, reason: '$url');
      }
    });
  });

  group('parseEventRoomLinks', () {
    test('mx-reply を除外し Cinny 形式のルームリンクを抽出する', () {
      const html =
          '<mx-reply><blockquote>'
          '<a href="https://matrix.to/#/!quoted:example.org">quoted</a>'
          '</blockquote></mx-reply>'
          '<a href="https://matrix.to/#/!AbCdEfGhIjKlMnOpQrStUvWxYz0123456789_-abcde?via=example.org">'
          '!AbCdEfGhIjKlMnOpQrStUvWxYz0123456789_-abcde</a> 作っておいた '
          '<a href="https://matrix.to/#/%23general%3Aexample.org">#一般</a>';
      final links = parseEventRoomLinks(formattedBody: html);
      expect(links.isNotEmpty, isTrue);
      expect(links.isEmpty, isFalse);
      expect(
        links.linksByTarget.keys,
        containsAll([
          '!AbCdEfGhIjKlMnOpQrStUvWxYz0123456789_-abcde',
          '#general:example.org',
        ]),
      );
      expect(links.linksByTarget.keys, isNot(contains('!quoted:example.org')));
      expect(
        links
            .linksByTarget['!AbCdEfGhIjKlMnOpQrStUvWxYz0123456789_-abcde']
            ?.via,
        ['example.org'],
      );
      expect(
        links.formattedLabels['!AbCdEfGhIjKlMnOpQrStUvWxYz0123456789_-abcde'],
        '!AbCdEfGhIjKlMnOpQrStUvWxYz0123456789_-abcde',
      );
      expect(links.formattedLabels['#一般'], '#general:example.org');
      expect(links.signature, isNotEmpty);
    });

    test('対象リンクがなければ empty を返す', () {
      final links = parseEventRoomLinks(
        formattedBody: '<a href="https://example.org/">example</a>',
      );
      expect(links, same(EventRoomLinkSet.empty));
      expect(links.isEmpty, isTrue);
      expect(links.isNotEmpty, isFalse);
      expect(links.signature, isEmpty);
      expect(parseEventRoomLinks().isEmpty, isTrue);
    });
  });

  group('parseComposerRoomLinks', () {
    test('Markdown のラベル付き matrix.to ルームリンクを抽出する', () {
      final links = parseComposerRoomLinks(
        '[開発](https://matrix.to/#/!room:example.org?via=example.org) を見て',
      );
      expect(links.linksByTarget.keys, contains('!room:example.org'));
      expect(links.linksByTarget['!room:example.org']?.via, ['example.org']);
      expect(links.formattedLabels['開発'], '!room:example.org');
      expect(links.signature, isNotEmpty);
    });

    test('プレーンテキストの URL・エイリアスも抽出する', () {
      final links = parseComposerRoomLinks(
        'https://matrix.to/#/!room:example.org と #general:example.org',
      );
      expect(links.linksByTarget.keys, contains('!room:example.org'));
      expect(links.linksByTarget.keys, contains('#general:example.org'));
      expect(
        links.formattedLabels['#general:example.org'],
        '#general:example.org',
      );
    });

    test('生の HTML アンカーはルームリンクとして解析しない', () {
      final links = parseComposerRoomLinks(
        '<a href="https://matrix.to/#/!room:example.org">room</a>',
      );
      expect(links.isEmpty, isTrue);
    });

    test('ルームリンクがなければ empty を返す', () {
      expect(parseComposerRoomLinks('ただのテキスト'), same(EventRoomLinkSet.empty));
    });
  });

  group('resolveRoomLinkDisplay', () {
    test('ローカル Room を ID / エイリアスから優先して解決する', () {
      final textRoom = mockRoom(
        id: testTextId,
        name: '#一般',
        canonicalAlias: '#general:example.org',
      );
      final voiceRoom = mockRoom(id: testVoiceId, name: '通話', voice: true);
      final spaceRoom = mockRoom(id: testSpaceId, name: '開発', isSpace: true);
      final client = mockClient(
        byId: {
          testTextId: textRoom,
          testVoiceId: voiceRoom,
          testSpaceId: spaceRoom,
        },
        byAlias: {'#general:example.org': textRoom},
      );
      final text = resolveRoomLinkDisplay(
        link: const MatrixRoomLink(target: testTextId),
        client: client,
        rawLabel: '別名',
      );
      expect(text.name, '#一般');
      expect(text.kind, RoomLinkKind.text);
      expect(text.resolvedId, testTextId);
      expect(text.joined, isTrue);
      expect(text.canonicalAlias, '#general:example.org');
      final alias = resolveRoomLinkDisplay(
        link: const MatrixRoomLink(target: '#general:example.org'),
        client: client,
      );
      expect(alias.name, '#一般');
      expect(alias.resolvedId, testTextId);
      expect(alias.canonicalAlias, '#general:example.org');
      expect(
        resolveRoomLinkDisplay(
          link: const MatrixRoomLink(target: testVoiceId),
          client: client,
        ).kind,
        RoomLinkKind.voice,
      );
      expect(
        resolveRoomLinkDisplay(
          link: const MatrixRoomLink(target: testSpaceId),
          client: client,
        ).kind,
        RoomLinkKind.space,
      );
    });

    test('階層 API の ID / canonicalAlias から未参加ルームを解決する', () {
      final client = mockClient();
      final hierarchy = spaceHierarchy();
      final byId = resolveRoomLinkDisplay(
        link: const MatrixRoomLink(target: testVoiceId),
        client: client,
        hierarchy: hierarchy,
      );
      expect(byId.name, '雑談通話');
      expect(byId.kind, RoomLinkKind.voice);
      expect(byId.joined, isFalse);
      expect(byId.resolvedId, testVoiceId);
      expect(byId.canonicalAlias, isNull);
      final byAlias = resolveRoomLinkDisplay(
        link: const MatrixRoomLink(target: '#news:example.org'),
        client: client,
        hierarchy: hierarchy,
      );
      expect(byAlias.name, 'お知らせ');
      expect(byAlias.kind, RoomLinkKind.text);
      expect(byAlias.joined, isFalse);
      expect(byAlias.resolvedId, testTextId);
      expect(byAlias.canonicalAlias, '#news:example.org');
      final space = resolveRoomLinkDisplay(
        link: const MatrixRoomLink(target: testChildSpaceId),
        client: client,
        hierarchy: hierarchy,
      );
      expect(space.kind, RoomLinkKind.space);
    });

    test('canonicalAlias はローカル Room を優先し、空・例外時は階層へフォールバックする', () {
      final localRoom = mockRoom(
        id: testTextId,
        name: 'ローカル',
        canonicalAlias: '#local:example.org',
      );
      final localClient = mockClient(byId: {testTextId: localRoom});
      final local = resolveRoomLinkDisplay(
        link: const MatrixRoomLink(target: testTextId),
        client: localClient,
        hierarchy: spaceHierarchy(),
      );
      expect(local.canonicalAlias, '#local:example.org');

      final emptyAliasRoom = mockRoom(id: testTextId, name: 'ローカル');
      final fallbackClient = mockClient(byId: {testTextId: emptyAliasRoom});
      final fallback = resolveRoomLinkDisplay(
        link: const MatrixRoomLink(target: testTextId),
        client: fallbackClient,
        hierarchy: spaceHierarchy(),
      );
      expect(fallback.canonicalAlias, '#news:example.org');

      final throwingRoom = mockRoom(id: testTextId, name: '例外');
      when(() => throwingRoom.canonicalAlias).thenThrow(StateError('alias'));
      final throwingClient = mockClient(byId: {testTextId: throwingRoom});
      final throwing = resolveRoomLinkDisplay(
        link: const MatrixRoomLink(target: testTextId),
        client: throwingClient,
        hierarchy: spaceHierarchy(),
      );
      expect(throwing.canonicalAlias, '#news:example.org');
    });

    test('未解決時は rawLabel を優先し、! 始まりや URL は target にフォールバックする', () {
      final client = mockClient();
      const link = MatrixRoomLink(target: testTextId);
      expect(
        resolveRoomLinkDisplay(
          link: link,
          client: client,
          rawLabel: '未知の部屋',
        ).name,
        '未知の部屋',
      );
      expect(
        resolveRoomLinkDisplay(
          link: link,
          client: client,
          rawLabel: '!not-a-label',
        ).name,
        testTextId,
      );
      expect(
        resolveRoomLinkDisplay(
          link: link,
          client: client,
          rawLabel: 'https://example.org',
        ).name,
        testTextId,
      );
      expect(
        resolveRoomLinkDisplay(
          link: link,
          client: client,
          rawLabel: '   ',
        ).name,
        testTextId,
      );
    });
  });

  group('RoomLinkInlineSyntax', () {
    test('formatted_body のラベルとリンク先トークンを独自要素に変換する', () {
      final links = parseEventRoomLinks(
        formattedBody:
            '<a href="https://matrix.to/#/!AbCdEfGhIjKlMnOpQrStUvWxYz0123456789_-abcde?via=example.org">'
            '作っておいた</a>',
      );
      final html = renderMarkdown('作っておいた を確認', links);
      expect(html, contains('<x-room-link'));
      expect(
        html,
        contains('target="!AbCdEfGhIjKlMnOpQrStUvWxYz0123456789_-abcde"'),
      );
      expect(html, contains('via="example.org"'));
      expect(html, contains('label="作っておいた"'));
      final targetHtml = renderMarkdown(
        testTextId,
        parseEventRoomLinks(
          formattedBody: '<a href="https://matrix.to/#/$testTextId">別ラベル</a>',
        ),
      );
      expect(targetHtml, contains('target="$testTextId"'));
      expect(targetHtml, contains('label="$testTextId"'));
    });

    test('直接 URL の末尾句読点を巻き込まず、プレーンテキストの #alias:server も変換する', () {
      final html = renderMarkdown(
        '(https://matrix.to/#/$testTextId). #general:example.orgを見て',
        EventRoomLinkSet.empty,
      );
      expect(html, contains('target="$testTextId"'));
      expect(html, contains('</x-room-link>). '));
      expect(html, contains('target="#general:example.org"'));
    });

    test('コード・通常ハッシュタグ・他サイト URL・イベントリンクは誤変換しない', () {
      const eventUrl = 'https://matrix.to/#/$testTextId/\$event:example.org';
      final html = renderMarkdown(
        '`https://matrix.to/#/$testTextId` '
        '`#general:example.org`\n'
        '```\nhttps://matrix.to/#/$testTextId\n#general:example.org\n```\n'
        '#tag https://example.com#foo:bar '
        'https://matrix.to/#/@alice:example.org $eventUrl',
        EventRoomLinkSet.empty,
      );
      expect(html, isNot(contains('x-room-link')));
      expect(html, contains('#tag'));
      expect(html, contains('https://example.com#foo:bar'));
      expect(html, contains(eventUrl));
    });

    test('ExtensionSet.gitHubFlavored 併用時に非 matrix.to URL が <a> として残る', () {
      final document = md.Document(
        inlineSyntaxes: [RoomLinkInlineSyntax(EventRoomLinkSet.empty)],
        extensionSet: md.ExtensionSet.gitHubFlavored,
      );
      final html = md.HtmlRenderer().render(
        document.parse(
          'https://example.com https://ja.wikipedia.org/wiki/日本 '
          'https://example.com#foo:bar',
        ),
      );
      expect(
        html,
        contains('<a href="https://example.com">https://example.com</a>'),
      );
      expect(
        html,
        contains(
          '<a href="https://ja.wikipedia.org/wiki/%E6%97%A5%E6%9C%AC">'
          'https://ja.wikipedia.org/wiki/日本</a>',
        ),
      );
      expect(
        html,
        contains(
          '<a href="https://example.com#foo:bar">'
          'https://example.com#foo:bar</a>',
        ),
      );
      expect(html, isNot(contains('x-room-link')));
    });

    test('通常の Markdown リンク [label](matrix.to URL) を壊さない', () {
      final html = renderMarkdown(
        '[開発](https://matrix.to/#/$testTextId?via=example.org)',
        EventRoomLinkSet.empty,
      );
      expect(
        html,
        contains(
          '<a href="https://matrix.to/#/$testTextId?via=example.org">開発</a>',
        ),
      );
      expect(html, isNot(contains('x-room-link')));
    });
  });

  group('MarkdownText ルームリンク描画', () {
    testWidgets('参加済みテキストルームをピル表示し semantics ボタンとしてタップ操作できる', (tester) async {
      final semantics = tester.ensureSemantics();
      final room = mockRoom(id: testTextId, name: '一般');
      final client = mockClient(byId: {testTextId: room});
      final container = await pumpMarkdown(
        tester,
        client: client,
        data: 'https://matrix.to/#/$testTextId を確認',
        room: room,
      );
      final pill = tester.widget<RoomLinkPill>(find.byType(RoomLinkPill));
      expect(pill.target, testTextId);
      expect(find.text('#一般'), findsOneWidget);
      final node = tester.getSemantics(find.byType(RoomLinkPill));
      expect(node.label, '#一般');
      expect(node.flagsCollection.isButton, isTrue);
      expect(node.getSemanticsData().hasAction(SemanticsAction.tap), isTrue);
      expect(find.bySemanticsLabel('#一般'), findsOneWidget);
      tester.semantics.tap(find.semantics.byLabel('#一般'));
      await tester.pumpAndSettle();
      final nav = container.read(navProvider);
      expect(nav.roomId, testTextId);
      expect(nav.mainView, MainView.chat);
      semantics.dispose();
    });

    testWidgets('未参加のスペース階層から名前と種別（ボイス・スペース）を解決する', (tester) async {
      final client = mockClient();
      await pumpMarkdown(
        tester,
        client: client,
        spaceId: testSpaceId,
        hierarchy: spaceHierarchy(),
        data:
            '#news:example.org と '
            'https://matrix.to/#/$testVoiceId と '
            'https://matrix.to/#/$testChildSpaceId',
      );
      expect(find.byType(RoomLinkPill), findsNWidgets(3));
      expect(find.text('#お知らせ'), findsOneWidget);
      expect(find.text('雑談通話'), findsOneWidget);
      expect(find.text('サブスペース'), findsOneWidget);
      expect(find.byIcon(Icons.volume_up_outlined), findsOneWidget);
      expect(find.byIcon(Icons.workspaces_outline), findsOneWidget);
    });

    testWidgets('未知ルームは formatted_body のラベルを優先し、!roomId フォールバック時は # を付けない', (
      tester,
    ) async {
      const labeledId = '!labeled:example.org';
      const rawUrlId = '!raw-url:example.org';
      const rawLabelId = '!raw-label:example.org';
      final links = parseEventRoomLinks(
        formattedBody:
            '<a href="https://matrix.to/#/$labeledId">未知の部屋</a> '
            '<a href="https://matrix.to/#/$rawLabelId">$rawLabelId</a>',
      );
      await pumpMarkdown(
        tester,
        client: mockClient(),
        data: '未知の部屋 https://matrix.to/#/$rawUrlId $rawLabelId',
        roomLinks: links,
      );
      final pills = tester
          .widgetList<RoomLinkPill>(find.byType(RoomLinkPill))
          .map((p) => p.target)
          .toList();
      expect(pills, [labeledId, rawUrlId, rawLabelId]);
      expect(find.text('#未知の部屋'), findsOneWidget);
      expect(find.text(rawUrlId), findsOneWidget);
      expect(find.text('#$rawUrlId'), findsNothing);
      expect(find.text(rawLabelId), findsOneWidget);
      expect(find.text('#$rawLabelId'), findsNothing);
    });

    testWidgets('狭い画面幅でも unbounded 横制約でもピルが overflow・例外を出さない', (tester) async {
      tester.view.physicalSize = const Size(160, 600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final longName = 'とても長いルーム名' * 20;
      final room = mockRoom(id: testTextId, name: longName);
      final client = mockClient(byId: {testTextId: room});
      final container = await pumpMarkdown(
        tester,
        client: client,
        data: 'https://matrix.to/#/$testTextId',
        room: room,
      );
      expect(tester.takeException(), isNull);
      final text = tester.widget<Text>(
        find.descendant(
          of: find.byType(RoomLinkPill),
          matching: find.text('#$longName'),
        ),
      );
      expect(text.maxLines, 1);
      expect(text.overflow, TextOverflow.ellipsis);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: buildAppTheme(AppBuiltinThemes.green.dark),
            home: const Scaffold(
              body: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Text.rich(
                  TextSpan(
                    children: [
                      WidgetSpan(
                        alignment: PlaceholderAlignment.middle,
                        child: RoomLinkPill(target: testTextId),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      expect(tester.takeException(), isNull);
    });

    testWidgets('MentionInlineSyntax と併用しても両方のピルを描画する', (tester) async {
      final mentions = parseEventMentions(
        mentionedUserIds: const ['@bob:example.org'],
      );
      final room = mockRoom(id: testTextId, name: '一般');
      final client = mockClient(byId: {testTextId: room});
      await pumpMarkdown(
        tester,
        client: client,
        data: '@bob:example.org https://matrix.to/#/$testTextId',
        mentions: mentions,
      );
      expect(find.byType(MentionPill), findsOneWidget);
      expect(find.byType(RoomLinkPill), findsOneWidget);
      expect(find.text('#一般'), findsOneWidget);
    });

    testWidgets('コードスパン・#tag・他サイト URL・イベントリンクはピル化しない', (tester) async {
      final room = mockRoom(id: testTextId, name: '一般');
      final client = mockClient(byId: {testTextId: room});
      await pumpMarkdown(
        tester,
        client: client,
        data:
            '`https://matrix.to/#/$testTextId` '
            '`#general:example.org` #tag '
            'https://example.com#foo:bar '
            'https://matrix.to/#/$testTextId/\$event:example.org',
        room: room,
      );
      expect(find.byType(RoomLinkPill), findsNothing);
    });
  });

  group('openRoomLink タップ遷移', () {
    testWidgets('参加済みテキスト・ボイスルームとスペースを種別に応じて開く', (tester) async {
      final space = mockRoom(
        id: testSpaceId,
        name: '開発チーム',
        isSpace: true,
        spaceChildren: [spaceChild(testTextId), spaceChild(testVoiceId)],
      );
      final textRoom = mockRoom(id: testTextId, name: '一般');
      final voiceRoom = mockRoom(id: testVoiceId, name: '通話', voice: true);
      final otherSpace = mockRoom(
        id: testOtherSpaceId,
        name: '別スペース',
        isSpace: true,
      );
      final client = mockClient(
        byId: {
          testSpaceId: space,
          testTextId: textRoom,
          testVoiceId: voiceRoom,
          testOtherSpaceId: otherSpace,
        },
        rooms: [space, textRoom, voiceRoom, otherSpace],
      );
      final container = await pumpMarkdown(
        tester,
        client: client,
        spaceId: testSpaceId,
        data:
            'https://matrix.to/#/$testTextId '
            'https://matrix.to/#/$testVoiceId '
            'https://matrix.to/#/$testOtherSpaceId',
      );
      await tester.tap(find.text('#一般'));
      await tester.pumpAndSettle();
      expect(container.read(navProvider).spaceId, testSpaceId);
      expect(container.read(navProvider).roomId, testTextId);
      expect(container.read(navProvider).mainView, MainView.chat);
      await tester.tap(find.text('通話'));
      await tester.pumpAndSettle();
      expect(container.read(navProvider).spaceId, testSpaceId);
      expect(container.read(navProvider).roomId, testVoiceId);
      expect(container.read(navProvider).mainView, MainView.voice);
      await tester.tap(find.text('別スペース'));
      await tester.pumpAndSettle();
      expect(container.read(navProvider).spaceId, testOtherSpaceId);
      expect(container.read(navProvider).roomId, isNull);
    });

    testWidgets('現在スペース外のルームは参加済み親スペースを探して開く', (tester) async {
      final currentSpace = mockRoom(
        id: testSpaceId,
        name: '現在のスペース',
        isSpace: true,
      );
      final parentSpace = mockRoom(
        id: testOtherSpaceId,
        name: '親スペース',
        isSpace: true,
        spaceChildren: [spaceChild(testTextId)],
      );
      final room = mockRoom(id: testTextId, name: '一般');
      final client = mockClient(
        byId: {
          testSpaceId: currentSpace,
          testOtherSpaceId: parentSpace,
          testTextId: room,
        },
        rooms: [currentSpace, parentSpace, room],
      );
      final container = await pumpMarkdown(
        tester,
        client: client,
        spaceId: testSpaceId,
        data: 'https://matrix.to/#/$testTextId',
        room: room,
      );
      await tester.tap(find.byType(RoomLinkPill));
      await tester.pumpAndSettle();
      final nav = container.read(navProvider);
      expect(nav.spaceId, testOtherSpaceId);
      expect(nav.roomId, testTextId);
      expect(nav.mainView, MainView.chat);
    });

    testWidgets('招待中ルームは参加せず openRoom で招待画面へ遷移する', (tester) async {
      final invited = mockRoom(
        id: testTextId,
        name: '招待ルーム',
        membership: Membership.invite,
      );
      final client = mockClient(byId: {testTextId: invited}, rooms: [invited]);
      when(() => client.joinRoom(any(), via: any(named: 'via'))).thenAnswer(
        (inv) async => RoomId(inv.positionalArguments.first as String),
      );
      final container = await pumpMarkdown(
        tester,
        client: client,
        data: 'https://matrix.to/#/$testTextId',
        room: invited,
      );
      await tester.tap(find.byType(RoomLinkPill));
      await tester.pumpAndSettle();
      final nav = container.read(navProvider);
      expect(nav.roomId, testTextId);
      verifyNever(() => client.joinRoom(any(), via: any(named: 'via')));
    });

    testWidgets('未参加ルームは確認ダイアログでキャンセルすると参加しない', (tester) async {
      final client = mockClient();
      when(() => client.joinRoom(any(), via: any(named: 'via'))).thenAnswer(
        (inv) async => RoomId(inv.positionalArguments.first as String),
      );
      final container = await pumpMarkdown(
        tester,
        client: client,
        spaceId: testSpaceId,
        hierarchy: spaceHierarchy(),
        data: 'https://matrix.to/#/$testTextId',
      );
      await tester.tap(find.byType(RoomLinkPill));
      await tester.pumpAndSettle();
      expect(find.text('ルームに参加しますか？'), findsOneWidget);
      expect(find.text('「お知らせ」に参加しますか？'), findsOneWidget);
      await tester.tap(find.text('キャンセル'));
      await tester.pumpAndSettle();
      verifyNever(() => client.joinRoom(any(), via: any(named: 'via')));
      final nav = container.read(navProvider);
      expect(nav.spaceId, testSpaceId);
      expect(nav.roomId, isNull);
    });

    testWidgets('未参加ルームは承認後に親スペースと本体へ via 付きで参加し階層を再取得して遷移する', (tester) async {
      final syncClient = Client('room-link-test', database: FakeDb());
      final space = mockRoom(
        id: testSpaceId,
        name: '開発チーム',
        isSpace: true,
        spaceChildren: [
          spaceChild(testChildSpaceId, via: const ['subvia.example.org']),
        ],
      );
      var joined = false;
      final joinedRoom = mockRoom(
        id: testTargetId,
        name: '新ルーム',
        voice: true,
        membership: Membership.join,
      );
      final client = mockClient();
      when(() => client.onSync).thenReturn(syncClient.onSync);
      when(() => client.getRoomById(any())).thenAnswer((invocation) {
        final id = (invocation.positionalArguments.first as RoomId).value;
        if (id == testSpaceId) return space;
        if (id == testTargetId && joined) return joinedRoom;
        return null;
      });
      final calls = <({String id, List<String>? via})>[];
      when(() => client.joinRoom(any(), via: any(named: 'via')))
          .thenAnswer((invocation) async {
            final id = invocation.positionalArguments.first as String;
            final via = invocation.namedArguments[#via] as List<String>?;
            calls.add((id: id, via: via));
            if (id == testTargetId) joined = true;
            return RoomId(id);
          });
      final hierarchy = {
        ...spaceHierarchy(
          children: [
            const SpaceChildRef(testChildSpaceId, via: ['subvia.example.org']),
          ],
        ),
        testChildSpaceId: const SpaceRoomInfo(
          id: testChildSpaceId,
          name: 'サブスペース',
          isSpace: true,
          joined: false,
          children: [
            SpaceChildRef(testTargetId, via: ['targetvia.example.org']),
          ],
        ),
        testTargetId: const SpaceRoomInfo(
          id: testTargetId,
          name: '新ルーム',
          isVoice: true,
          joined: false,
          canonicalAlias: '#new:example.org',
        ),
      };
      var hierarchyCalls = 0;
      final container = await pumpMarkdown(
        tester,
        client: client,
        spaceId: testSpaceId,
        loadHierarchy: (id) async {
          hierarchyCalls++;
          return hierarchy;
        },
        data: 'https://matrix.to/#/#new:example.org?via=linkvia.example.org',
      );
      expect(hierarchyCalls, 1);
      final records = <lg.LogRecord>[];
      final logSub = lg.Logger.root.onRecord.listen(records.add);
      addTearDown(logSub.cancel);
      await tester.tap(find.byType(RoomLinkPill));
      await tester.pumpAndSettle();
      expect(find.text('「新ルーム」に参加しますか？'), findsOneWidget);
      await tester.tap(find.text('参加'));
      await tester.pumpAndSettle();
      expect(calls.map((c) => c.id).toList(), [testChildSpaceId, testTargetId]);
      expect(calls.map((c) => c.via).toList(), [
        ['subvia.example.org'],
        ['linkvia.example.org', 'targetvia.example.org'],
      ]);
      expect(hierarchyCalls, greaterThanOrEqualTo(2));
      final targetInfo = records.where(
        (r) =>
            r.loggerName == 'spaces' &&
            r.message.contains('ルーム参加を開始します') &&
            r.message.contains('roomId=$testTargetId'),
      );
      expect(targetInfo, hasLength(1));
      expect(targetInfo.single.message, contains('viaSource=explicit'));
      expect(
        targetInfo.single.message,
        contains('canonicalAlias=#new:example.org'),
      );
      final nav = container.read(navProvider);
      expect(nav.spaceId, testSpaceId);
      expect(nav.roomId, testTargetId);
      expect(nav.mainView, MainView.voice);
    });

    testWidgets('ローカル Room の canonicalAlias をルームリンク参加ログへ記録する', (tester) async {
      final syncClient = Client('room-link-test', database: FakeDb());
      final localRoom = mockRoom(
        id: testTextId,
        name: 'ローカル',
        membership: Membership.leave,
        canonicalAlias: '#local:example.org',
      );
      final joinedRoom = mockRoom(
        id: testTextId,
        name: 'ローカル',
        canonicalAlias: '#local:example.org',
      );
      var joined = false;
      final client = mockClient();
      when(() => client.onSync).thenReturn(syncClient.onSync);
      when(() => client.getRoomById(any())).thenAnswer((invocation) {
        final id = (invocation.positionalArguments.first as RoomId).value;
        if (id == testTextId) return joined ? joinedRoom : localRoom;
        return null;
      });
      when(() => client.joinRoom(any(), via: any(named: 'via')))
          .thenAnswer((invocation) async {
            joined = true;
            return RoomId(invocation.positionalArguments.first as String);
          });
      final records = <lg.LogRecord>[];
      final logSub = lg.Logger.root.onRecord.listen(records.add);
      addTearDown(logSub.cancel);
      await pumpMarkdown(
        tester,
        client: client,
        data: 'https://matrix.to/#/$testTextId',
      );
      await tester.tap(find.byType(RoomLinkPill));
      await tester.pumpAndSettle();
      expect(find.text('ルームに参加しますか？'), findsOneWidget);
      await tester.tap(find.text('参加'));
      await tester.pumpAndSettle();
      final info = records.singleWhere(
        (r) => r.loggerName == 'spaces' && r.message.contains('ルーム参加を開始します'),
      );
      expect(info.message, contains('canonicalAlias=#local:example.org'));
    });

    testWidgets('リンクの via が空文字のみで階層 via のみなら viaSource=spaceChild を記録する', (
      tester,
    ) async {
      final space = mockRoom(
        id: testSpaceId,
        name: '開発チーム',
        isSpace: true,
        spaceChildren: [
          spaceChild(testTextId, via: const ['hier.example.org']),
        ],
      );
      var joined = false;
      final joinedRoom = mockRoom(id: testTextId, name: 'お知らせ');
      final syncClient = Client('room-link-test', database: FakeDb());
      final client = mockClient();
      when(() => client.onSync).thenReturn(syncClient.onSync);
      when(() => client.getRoomById(any())).thenAnswer((invocation) {
        final id = (invocation.positionalArguments.first as RoomId).value;
        if (id == testSpaceId) return space;
        if (id == testTextId && joined) return joinedRoom;
        return null;
      });
      List<String>? joinedVia;
      when(() => client.joinRoom(any(), via: any(named: 'via')))
          .thenAnswer((invocation) async {
            joined = true;
            joinedVia = invocation.namedArguments[#via] as List<String>?;
            return RoomId(invocation.positionalArguments.first as String);
          });
      final records = <lg.LogRecord>[];
      final logSub = lg.Logger.root.onRecord.listen(records.add);
      addTearDown(logSub.cancel);
      await pumpMarkdown(
        tester,
        client: client,
        spaceId: testSpaceId,
        hierarchy: spaceHierarchy(
          children: [
            const SpaceChildRef(testTextId, via: ['hier.example.org']),
          ],
        ),
        data: 'https://matrix.to/#/$testTextId?via=',
      );
      await tester.tap(find.byType(RoomLinkPill));
      await tester.pumpAndSettle();
      await tester.tap(find.text('参加'));
      await tester.pumpAndSettle();
      expect(joinedVia, ['hier.example.org']);
      final info = records.singleWhere(
        (r) => r.loggerName == 'spaces' && r.message.contains('ルーム参加を開始します'),
      );
      expect(info.message, contains('viaSource=spaceChild'));
    });

    testWidgets('Room v12 ID で via が両方無ければ via=null / viaSource=none で参加する', (
      tester,
    ) async {
      const v12Id = '!AbCdEfGhIjKlMnOpQrStUvWxYz0123456789_-abcde';
      var joined = false;
      final joinedRoom = mockRoom(id: v12Id, name: '新ルーム');
      final syncClient = Client('room-link-test', database: FakeDb());
      final client = mockClient();
      when(() => client.onSync).thenReturn(syncClient.onSync);
      when(() => client.getRoomById(any())).thenAnswer((invocation) {
        final id = (invocation.positionalArguments.first as RoomId).value;
        if (id == v12Id && joined) return joinedRoom;
        return null;
      });
      List<String>? joinedVia;
      when(() => client.joinRoom(any(), via: any(named: 'via')))
          .thenAnswer((invocation) async {
            joined = true;
            joinedVia = invocation.namedArguments[#via] as List<String>?;
            return RoomId(invocation.positionalArguments.first as String);
          });
      final records = <lg.LogRecord>[];
      final logSub = lg.Logger.root.onRecord.listen(records.add);
      addTearDown(logSub.cancel);
      final container = await pumpMarkdown(
        tester,
        client: client,
        data: 'https://matrix.to/#/$v12Id',
      );
      await tester.tap(find.byType(RoomLinkPill));
      await tester.pumpAndSettle();
      expect(find.text('ルームに参加しますか？'), findsOneWidget);
      await tester.tap(find.text('参加'));
      await tester.pumpAndSettle();
      expect(joinedVia, isNull);
      final info = records.singleWhere(
        (r) => r.loggerName == 'spaces' && r.message.contains('ルーム参加を開始します'),
      );
      expect(info.message, contains('roomId=$v12Id'));
      expect(info.message, contains('resolvedVia=null'));
      expect(info.message, contains('viaSource=none'));
      final nav = container.read(navProvider);
      expect(nav.roomId, v12Id);
      expect(nav.mainView, MainView.chat);
    });

    testWidgets('Markdown リンク [label](matrix.to) と自動リンク <matrix.to> もルーム遷移する', (
      tester,
    ) async {
      final room = mockRoom(id: testTextId, name: '一般');
      final client = mockClient(byId: {testTextId: room}, rooms: [room]);
      final c1 = await pumpMarkdown(
        tester,
        client: client,
        data: '[開発](https://matrix.to/#/$testTextId)',
        room: room,
      );
      expect(find.byType(RoomLinkPill), findsNothing);
      await tester.tap(find.text('開発', findRichText: true));
      await tester.pumpAndSettle();
      expect(c1.read(navProvider).roomId, testTextId);
      expect(c1.read(navProvider).mainView, MainView.chat);
      final c2 = await pumpMarkdown(
        tester,
        client: client,
        data: '<https://matrix.to/#/$testTextId>',
        room: room,
      );
      expect(tester.takeException(), isNull);
      expect(find.byType(RoomLinkPill), findsNothing);
      expect(find.text('<https://matrix.to/#/$testTextId>'), findsNothing);
      final linkText = find.text(
        'https://matrix.to/#/$testTextId',
        findRichText: true,
      );
      expect(linkText, findsOneWidget);
      await tester.tap(linkText);
      await tester.pumpAndSettle();
      expect(c2.read(navProvider).roomId, testTextId);
      expect(c2.read(navProvider).mainView, MainView.chat);
    });
  });
}
