// メッセージ本文の通常 URL リンク表示・外部ブラウザ起動のテスト。

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:markdown/markdown.dart' as md;
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sardry/app/theme.dart';
import 'package:sardry/core/client_manager.dart';
import 'package:sardry/core/logging.dart';
import 'package:sardry/features/chat/custom_emoji_view.dart';
import 'package:sardry/features/chat/emoji_packs.dart';
import 'package:sardry/features/chat/mention_view.dart';
import 'package:sardry/features/chat/message_body.dart';
import 'package:sardry/features/chat/room_link_view.dart';
import 'package:sardry/l10n/generated/app_localizations.dart';

import 'attachment_cache_test_helpers.dart';

class _MockClient extends Mock implements Client {}

List<md.Node> _parseGfm(String data, {EventRoomLinkSet? links}) {
  final document = md.Document(
    inlineSyntaxes: [RoomLinkInlineSyntax(links ?? EventRoomLinkSet.empty)],
    extensionSet: md.ExtensionSet.gitHubFlavored,
    encodeHtml: false,
  );
  return document.parse(data);
}

List<md.Node> _parseWithoutGfm(String data, {EventRoomLinkSet? links}) {
  final document = md.Document(
    inlineSyntaxes: [RoomLinkInlineSyntax(links ?? EventRoomLinkSet.empty)],
    encodeHtml: false,
  );
  return document.parse(data);
}

EventRoomLinkSet _linksWithLabel(String label, String target) =>
    parseEventRoomLinks(
      formattedBody: '<a href="https://matrix.to/#/$target">$label</a>',
    );

Iterable<md.Element> _elementsOf(Iterable<md.Node> nodes, String tag) sync* {
  for (final node in nodes) {
    if (node is! md.Element) continue;
    if (node.tag == tag) yield node;
    final children = node.children;
    if (children != null) yield* _elementsOf(children, tag);
  }
}

List<TextSpan> _textSpans(WidgetTester tester) {
  final spans = <TextSpan>[];
  void collect(InlineSpan span) {
    if (span is! TextSpan) return;
    spans.add(span);
    for (final child in span.children ?? const <InlineSpan>[]) {
      collect(child);
    }
  }

  for (final richText in tester.widgetList<RichText>(find.byType(RichText))) {
    collect(richText.text);
  }
  return spans;
}

TextSpan? _underlinedSpan(WidgetTester tester, String text) {
  for (final span in _textSpans(tester)) {
    if (span.text == text &&
        span.style?.decoration == TextDecoration.underline) {
      return span;
    }
  }
  return null;
}

Widget _wrap(Widget child) => MaterialApp(
  theme: buildAppTheme(AppBuiltinThemes.green.dark),
  locale: const Locale('ja'),
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  home: Scaffold(body: child),
);

EmojiCatalog _emojiCatalog() => EmojiCatalog([
  EmojiPack(
    id: 'pack',
    slug: 'my-pack',
    displayName: 'My Pack',
    images: [
      EmojiImage(
        shortcode: 'wave',
        mxc: Uri(scheme: 'mxc', host: 'example.org', path: '/wave'),
        packId: 'pack',
        packDisplayName: 'My Pack',
      ),
    ],
  ),
]);

void main() {
  setUpAll(() {
    registerFallbackValue(const RoomId('!fallback:example.org'));
    registerFallbackValue(const RoomAlias('#fallback:example.org'));
  });

  group('parseLaunchableExternalUri', () {
    test('http / https / mailto を許可する', () {
      expect(
        parseLaunchableExternalUri('http://example.com/path?q=1'),
        Uri.parse('http://example.com/path?q=1'),
      );
      expect(
        parseLaunchableExternalUri('https://ja.wikipedia.org/wiki/日本'),
        Uri.parse('https://ja.wikipedia.org/wiki/日本'),
      );
      expect(
        parseLaunchableExternalUri('mailto:alice@example.org'),
        Uri.parse('mailto:alice@example.org'),
      );
    });

    test('大文字スキーム・IPv6・IDN・ポートを許可する', () {
      for (final value in <String>[
        'HTTPS://EXAMPLE.COM/path',
        'MAILTO:alice@example.org',
        'http://[::1]/',
        'https://例え.jp/日本',
        'http://example.com:65535/',
      ]) {
        expect(
          parseLaunchableExternalUri(value),
          Uri.parse(value),
          reason: value,
        );
      }
    });

    test('既存の %XX を二重エンコードせず返す', () {
      const value = 'https://example.com/a%20b?q=%E6%97%A5';
      final uri = parseLaunchableExternalUri(value);
      expect(uri, isNotNull);
      expect(uri.toString(), value);
      expect(uri.toString(), isNot(contains('%25')));
    });

    test('危険スキーム・空ホスト・ドットのみのホストを拒否する', () {
      for (final value in <String?>[
        null,
        '',
        'javascript:alert(1)',
        'JAVASCRIPT:alert(1)',
        'JavaScript:alert(1)',
        'file:///etc/passwd',
        'FILE:///etc/passwd',
        'data:text/html,<script>alert(1)</script>',
        'ftp://example.com/file',
        'https://',
        'https://...',
        'http://.../path',
        'mailto:',
        'mailto:   ',
        'mailto:%20%20',
        'not a url',
      ]) {
        expect(parseLaunchableExternalUri(value), isNull, reason: '$value');
      }
    });

    test('空白・制御文字を含むホスト・文字を含まないホスト・範囲外ポートを拒否する', () {
      for (final value in <String>[
        'https://example.com ',
        'https://%20',
        'https://exa mple.com',
        'https://example.com\n',
        'https://example.com%20',
        'http://-',
        'http://example.com:0/',
        'http://example.com:65536/',
      ]) {
        expect(parseLaunchableExternalUri(value), isNull, reason: value);
      }
    });
  });

  group('GFM + RoomLinkInlineSyntax', () {
    test('ASCII URL・クエリ・フラグメント・括弧付き URL がリンクになる', () {
      final nodes = _parseGfm(
        'https://example.com/path '
        'https://example.com/search?q=1&lang=ja#top '
        '(https://example.com/paren) '
        'https://example.com/wiki/Foo_(bar)',
      );
      final anchors = _elementsOf(nodes, 'a').toList();
      expect(anchors.map((a) => a.attributes['href']).toList(), [
        'https://example.com/path',
        'https://example.com/search?q=1&lang=ja#top',
        'https://example.com/paren',
        'https://example.com/wiki/Foo_(bar)',
      ]);
      expect(anchors.map((a) => a.textContent).toList(), [
        'https://example.com/path',
        'https://example.com/search?q=1&lang=ja#top',
        'https://example.com/paren',
        'https://example.com/wiki/Foo_(bar)',
      ]);
    });

    test('日本語パスもリンクになり、既存の %XX は二重エンコードしない', () {
      final japanese = _parseGfm('https://ja.wikipedia.org/wiki/日本');
      final japaneseAnchor = _elementsOf(japanese, 'a').single;
      expect(japaneseAnchor.textContent, 'https://ja.wikipedia.org/wiki/日本');
      expect(
        japaneseAnchor.attributes['href'],
        Uri.parse('https://ja.wikipedia.org/wiki/日本').toString(),
      );

      const encodedUrl = 'https://example.com/a%20b?q=%E6%97%A5';
      final encoded = _parseGfm(encodedUrl);
      final encodedAnchor = _elementsOf(encoded, 'a').single;
      expect(encodedAnchor.attributes['href'], encodedUrl);
      expect(encodedAnchor.attributes['href'], isNot(contains('%25')));
    });

    test('matrix.to の非ルーム URL はリンクとして残る', () {
      const userUrl = 'https://matrix.to/#/@alice:example.org';
      const eventUrl =
          'https://matrix.to/#/!room:example.org/\$event:example.org';
      final nodes = _parseGfm('$userUrl $eventUrl');
      expect(_elementsOf(nodes, kRoomLinkTag), isEmpty);
      final anchors = _elementsOf(nodes, 'a').toList();
      expect(anchors.map((a) => a.attributes['href']).toList(), [
        userUrl,
        eventUrl,
      ]);
    });

    test('コードスパン・コードブロック内の URL はリンクにしない', () {
      final nodes = _parseGfm(
        '`https://example.com/inline`\n\n'
        '```\n'
        'https://example.com/block\n'
        '```',
      );
      expect(_elementsOf(nodes, 'a'), isEmpty);
    });

    test('大文字スキームの matrix.to ルームリンクもルーム要素になる', () {
      final nodes = _parseGfm('HTTPS://MATRIX.TO/#/!room:example.org');
      final roomLinks = _elementsOf(nodes, kRoomLinkTag).toList();
      expect(roomLinks, hasLength(1));
      expect(roomLinks.single.attributes['target'], '!room:example.org');
      expect(_elementsOf(nodes, 'a'), isEmpty);
    });

    test('混在スキームの matrix.to ルームリンクもルーム要素になる', () {
      final nodes = _parseGfm('hTtPs://MATRIX.TO/#/!room:example.org');
      final roomLinks = _elementsOf(nodes, kRoomLinkTag).toList();
      expect(roomLinks, hasLength(1));
      expect(roomLinks.single.attributes['target'], '!room:example.org');
      expect(_elementsOf(nodes, 'a'), isEmpty);
    });

    test('formatted label の一致は大文字小文字を区別する', () {
      final links = _linksWithLabel('Room', '!room:example.org');
      final lower = _parseGfm('room', links: links);
      expect(_elementsOf(lower, kRoomLinkTag), isEmpty);
      expect(_elementsOf(lower, 'a'), isEmpty);
      expect(lower.map((n) => n.textContent).join(), 'room');

      final exact = _parseGfm('Room', links: links);
      final roomLinks = _elementsOf(exact, kRoomLinkTag).toList();
      expect(roomLinks, hasLength(1));
      expect(roomLinks.single.attributes['target'], '!room:example.org');
    });

    test('URL 先頭に一致する formatted label でも外部 URL を分断しない', () {
      final links = _linksWithLabel('https://example.com', '!room:example.org');
      final nodes = _parseGfm('https://example.com/path', links: links);
      expect(_elementsOf(nodes, kRoomLinkTag), isEmpty);
      final anchors = _elementsOf(nodes, 'a').toList();
      expect(anchors, hasLength(1));
      expect(anchors.single.attributes['href'], 'https://example.com/path');
      expect(anchors.single.textContent, 'https://example.com/path');
    });

    test('ラベルが URL の Markdown リンクを分断しない', () {
      final nodes = _parseGfm('[https://example.com](https://other.com)');
      final anchors = _elementsOf(nodes, 'a').toList();
      expect(anchors, hasLength(1));
      expect(anchors.single.attributes['href'], 'https://other.com');
      expect(anchors.single.textContent, 'https://example.com');
      expect(
        _elementsOf(anchors.single.children ?? const <md.Node>[], 'a'),
        isEmpty,
      );
      expect(nodes.map((n) => n.textContent).join(), 'https://example.com');
    });

    test('URL 先頭に一致する matrix.to ラベルでも query を欠落させない', () {
      const url = 'https://matrix.to/#/!room:example.org';
      final links = _linksWithLabel(url, '!room:example.org');
      final nodes = _parseGfm('$url?via=example.org', links: links);
      final roomLinks = _elementsOf(nodes, kRoomLinkTag).toList();
      expect(roomLinks, hasLength(1));
      expect(roomLinks.single.attributes['target'], '!room:example.org');
      expect(roomLinks.single.attributes['via'], 'example.org');
      expect(_elementsOf(nodes, 'a'), isEmpty);
      expect(md.HtmlRenderer().render(nodes), contains('via="example.org"'));
    });

    test('URL 内の formatted label や alias は誤ってピル化しない', () {
      final links = _linksWithLabel('foo', '!foo:example.org');
      for (final input in [
        'https://localhost/foo',
        '詳細はhttps://example.com/foo',
      ]) {
        final nodes = _parseGfm(input, links: links);
        expect(_elementsOf(nodes, kRoomLinkTag), isEmpty, reason: input);
        final text = nodes.map((n) => n.textContent).join();
        expect(text, contains(input), reason: input);
      }

      for (final aliasLinks in [
        EventRoomLinkSet.empty,
        _linksWithLabel('#general:example.org', '#general:example.org'),
      ]) {
        final alias = _parseGfm(
          '見てhttps://example.com#general:example.org',
          links: aliasLinks,
        );
        expect(_elementsOf(alias, kRoomLinkTag), isEmpty);
        expect(
          alias.map((n) => n.textContent).join(),
          '見てhttps://example.com#general:example.org',
        );
      }
    });

    test('非 GFM 構成（RoomLinkInlineSyntax 単体）では ASCII URL 終端（pos == end）直後のラベルを URL スパン外としてピル化できる', () {
      final links = _linksWithLabel('確認', '!check:example.org');
      final nodes = _parseWithoutGfm('https://example.com/確認', links: links);
      final roomLinks = _elementsOf(nodes, kRoomLinkTag).toList();
      expect(roomLinks, hasLength(1));
      expect(roomLinks.single.attributes['target'], '!check:example.org');
    });

    test('日本語パスを含む URL は全体が 1 つのリンクになりパス内ラベルでピル化しない', () {
      final links = _linksWithLabel('確認', '!check:example.org');
      final nodes = _parseGfm('https://example.com/確認', links: links);
      expect(_elementsOf(nodes, kRoomLinkTag), isEmpty);
      final anchors = _elementsOf(nodes, 'a').toList();
      expect(anchors, hasLength(1));
      expect(anchors.single.textContent, 'https://example.com/確認');
      expect(
        anchors.single.attributes['href'],
        Uri.parse('https://example.com/確認').toString(),
      );
    });

    test('同一インスタンスで異なる入力をパースしても URL スパンキャッシュが更新される', () {
      final links = _linksWithLabel('foo', '!foo:example.org');
      final syntax = RoomLinkInlineSyntax(links);
      final document = md.Document(
        inlineSyntaxes: [syntax],
        extensionSet: md.ExtensionSet.gitHubFlavored,
        encodeHtml: false,
      );

      final first = document.parse('https://example.com/foo');
      expect(_elementsOf(first, kRoomLinkTag), isEmpty);
      expect(_elementsOf(first, 'a'), hasLength(1));

      final second = document.parse('xx foo');
      final secondPills = _elementsOf(second, kRoomLinkTag).toList();
      expect(secondPills, hasLength(1));
      expect(secondPills.single.attributes['target'], '!foo:example.org');

      final third = document.parse('https://example.com/foo');
      expect(_elementsOf(third, kRoomLinkTag), isEmpty);
      expect(_elementsOf(third, 'a'), hasLength(1));
    });

    test('複数 URL スパンがある入力でも二分探索で正しいスパン内を判定する', () {
      final links = _linksWithLabel('foo', '!foo:example.org');

      final between = _parseGfm(
        'https://example.com/a foo https://example.com/b',
        links: links,
      );
      final betweenPills = _elementsOf(between, kRoomLinkTag).toList();
      expect(betweenPills, hasLength(1));
      expect(betweenPills.single.attributes['target'], '!foo:example.org');

      final inside = _parseGfm(
        'https://example.com/a https://example.com/foo',
        links: links,
      );
      expect(_elementsOf(inside, kRoomLinkTag), isEmpty);
      expect(_elementsOf(inside, 'a'), hasLength(2));
    });

    test('長大な反復文字列でも URL スパン判定が破綻せず正しくパースできる', () {
      final aliasInput = '#a:a' * 2000;
      final aliasNodes = _parseGfm(aliasInput);
      expect(_elementsOf(aliasNodes, kRoomLinkTag), isEmpty);
      expect(aliasNodes.map((n) => n.textContent).join(), aliasInput);

      final separatedAliases = List.filled(2000, '#a:a').join(' ');
      final separatedNodes = _parseGfm(separatedAliases);
      expect(_elementsOf(separatedNodes, kRoomLinkTag), hasLength(2000));

      final repeated = 'a' * 4000;
      final repeatedLinks = _linksWithLabel('a', '!a:example.org');
      final repeatedNodes = _parseGfm(repeated, links: repeatedLinks);
      expect(_elementsOf(repeatedNodes, kRoomLinkTag), isEmpty);
      expect(repeatedNodes.map((n) => n.textContent).join(), repeated);

      final longUrl = 'https://example.com/${'foo' * 1000}';
      final urlLinks = _linksWithLabel('foo', '!foo:example.org');
      final urlNodes = _parseGfm(longUrl, links: urlLinks);
      expect(_elementsOf(urlNodes, kRoomLinkTag), isEmpty);
      final anchors = _elementsOf(urlNodes, 'a').toList();
      expect(anchors, hasLength(1));
      expect(anchors.single.attributes['href'], longUrl);
    });

    test('末尾句読点付き・大文字スキームの非 matrix.to URL も GFM でリンクになる', () {
      final punctuation = _parseGfm('https://example.com.');
      final punctuationAnchors = _elementsOf(punctuation, 'a').toList();
      expect(punctuationAnchors, hasLength(1));
      expect(
        punctuationAnchors.single.attributes['href'],
        'https://example.com',
      );
      expect(punctuationAnchors.single.textContent, 'https://example.com');
      expect(
        punctuation.map((n) => n.textContent).join(),
        'https://example.com.',
      );

      final upper = _parseGfm('HTTPS://EXAMPLE.COM/path');
      final upperAnchors = _elementsOf(upper, 'a').toList();
      expect(upperAnchors, hasLength(1));
      expect(
        upperAnchors.single.attributes['href'],
        'HTTPS://EXAMPLE.COM/path',
      );
      expect(upperAnchors.single.textContent, 'HTTPS://EXAMPLE.COM/path');
      expect(_elementsOf(upper, kRoomLinkTag), isEmpty);
    });
  });

  group('MarkdownText 外部 URL リンク', () {
    testWidgets('裸 URL・日本語パス・Markdown リンク・自動リンクが下線付きで描画される', (tester) async {
      await tester.pumpWidget(
        _wrap(
          const MarkdownText(
            'https://example.com/ascii\n'
            'https://ja.wikipedia.org/wiki/日本\n'
            '[label](https://example.com/markdown)\n'
            '<https://example.com/autolink>',
          ),
        ),
      );
      await tester.pump();

      for (final text in [
        'https://example.com/ascii',
        'https://ja.wikipedia.org/wiki/日本',
        'label',
        'https://example.com/autolink',
      ]) {
        expect(_underlinedSpan(tester, text), isNotNull, reason: text);
      }
    });

    testWidgets('SelectionArea 内でタップすると検証済み URI がランチャーに渡される', (tester) async {
      final launched = <Uri>[];
      Future<bool> launcher(Uri uri) async {
        launched.add(uri);
        return true;
      }

      await tester.pumpWidget(
        _wrap(
          MarkdownText(
            'https://example.com/path?q=1',
            externalUrlLauncher: launcher,
          ),
        ),
      );
      await tester.pump();
      await tester.tap(
        find.text('https://example.com/path?q=1', findRichText: true),
      );
      await tester.pumpAndSettle();
      expect(launched, [Uri.parse('https://example.com/path?q=1')]);

      await tester.pumpWidget(
        _wrap(
          MarkdownText(
            'https://ja.wikipedia.org/wiki/日本',
            externalUrlLauncher: launcher,
          ),
        ),
      );
      await tester.pump();
      await tester.tap(
        find.text('https://ja.wikipedia.org/wiki/日本', findRichText: true),
      );
      await tester.pumpAndSettle();
      expect(launched.last, Uri.parse('https://ja.wikipedia.org/wiki/日本'));
    });

    testWidgets('起動が false を返すとエラー SnackBar を表示する', (tester) async {
      final message = lookupAppLocalizations(const Locale('ja'))
          .chatOpenLinkFailed;
      await tester.pumpWidget(
        _wrap(
          MarkdownText(
            'https://example.com',
            externalUrlLauncher: (_) async => false,
          ),
        ),
      );
      await tester.pump();
      await tester.tap(find.text('https://example.com', findRichText: true));
      await tester.pumpAndSettle();
      expect(find.text(message), findsOneWidget);
    });

    testWidgets('起動が例外を投げるとエラー SnackBar を表示する', (tester) async {
      final message = lookupAppLocalizations(const Locale('ja'))
          .chatOpenLinkFailed;
      await tester.pumpWidget(
        _wrap(
          MarkdownText(
            'https://example.com',
            externalUrlLauncher: (_) async => throw Exception('launch failed'),
          ),
        ),
      );
      await tester.pump();
      await tester.tap(find.text('https://example.com', findRichText: true));
      await tester.pumpAndSettle();
      expect(find.text(message), findsOneWidget);
    });

    testWidgets('危険スキームのリンクをタップしてもランチャーを呼ばない', (tester) async {
      final launched = <Uri>[];
      await tester.pumpWidget(
        _wrap(
          MarkdownText(
            '[x](javascript:alert(1))',
            externalUrlLauncher: (uri) async {
              launched.add(uri);
              return true;
            },
          ),
        ),
      );
      await tester.pump();
      await tester.tap(find.text('x', findRichText: true));
      await tester.pumpAndSettle();
      expect(launched, isEmpty);
    });

    testWidgets('メールアドレスの自動リンクをタップすると mailto URI がランチャーに渡る', (tester) async {
      final launched = <Uri>[];
      await tester.pumpWidget(
        _wrap(
          MarkdownText(
            'alice@example.org',
            externalUrlLauncher: (uri) async {
              launched.add(uri);
              return true;
            },
          ),
        ),
      );
      await tester.pump();
      await tester.tap(find.text('alice@example.org', findRichText: true));
      await tester.pumpAndSettle();
      expect(launched, [Uri.parse('mailto:alice@example.org')]);
    });

    testWidgets('matrix.to のユーザーリンクをタップすると外部 URL として渡る', (tester) async {
      const userUrl = 'https://matrix.to/#/@alice:example.org';
      final launched = <Uri>[];
      await tester.pumpWidget(
        _wrap(
          MarkdownText(
            userUrl,
            externalUrlLauncher: (uri) async {
              launched.add(uri);
              return true;
            },
          ),
        ),
      );
      await tester.pump();
      await tester.tap(find.text(userUrl, findRichText: true));
      await tester.pumpAndSettle();
      expect(launched, [Uri.parse(userUrl)]);
    });

    testWidgets('起動中の同一外部 URL は連打しても 1 回だけランチャーを呼ぶ', (tester) async {
      var calls = 0;
      final completers = <Completer<bool>>[];
      Future<bool> launcher(Uri uri) {
        calls++;
        final completer = Completer<bool>();
        completers.add(completer);
        return completer.future;
      }

      await tester.pumpWidget(
        _wrap(
          MarkdownText(
            'https://example.com/concurrent',
            externalUrlLauncher: launcher,
          ),
        ),
      );
      await tester.pump();
      final link = find.text(
        'https://example.com/concurrent',
        findRichText: true,
      );
      await tester.tap(link);
      await tester.pump();
      await tester.tap(link);
      await tester.pump();
      expect(calls, 1);
      expect(completers, hasLength(1));

      completers.single.complete(true);
      await tester.pump();

      await tester.tap(link);
      await tester.pump();
      expect(calls, 2);
      completers.last.complete(true);
      await tester.pump();
    });

    testWidgets('異なる外部 URL の並列起動は妨げない', (tester) async {
      final started = <Uri>[];
      final completers = <Completer<bool>>[];
      Future<bool> launcher(Uri uri) {
        started.add(uri);
        final completer = Completer<bool>();
        completers.add(completer);
        return completer.future;
      }

      await tester.pumpWidget(
        _wrap(
          MarkdownText(
            'https://example.com/one https://example.com/two',
            externalUrlLauncher: launcher,
          ),
        ),
      );
      await tester.pump();
      await tester.tapOnText(
        find.textRange.ofSubstring('https://example.com/one'),
      );
      await tester.pump();
      await tester.tapOnText(
        find.textRange.ofSubstring('https://example.com/two'),
      );
      await tester.pump();
      expect(started, [
        Uri.parse('https://example.com/one'),
        Uri.parse('https://example.com/two'),
      ]);
      for (final completer in completers) {
        completer.complete(true);
      }
      await tester.pump();
    });

    testWidgets('起動中にウィジェットをアンマウントしても例外や SnackBar を出さない', (tester) async {
      final completer = Completer<bool>();
      await tester.pumpWidget(
        _wrap(
          MarkdownText(
            'https://example.com/unmount',
            externalUrlLauncher: (_) => completer.future,
          ),
        ),
      );
      await tester.pump();
      await tester.tap(
        find.text('https://example.com/unmount', findRichText: true),
      );
      await tester.pump();
      await tester.pumpWidget(const SizedBox());
      completer.complete(false);
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(find.byType(SnackBar), findsNothing);
    });

    testWidgets('起動失敗ログに URL のパス・クエリ・フラグメント・メールアドレスを残さない', (tester) async {
      final messages = <String>[];
      final subscription = log('chat').onRecord
          .listen((record) => messages.add(record.message));
      addTearDown(subscription.cancel);

      late BuildContext context;
      await tester.pumpWidget(
        _wrap(
          Builder(
            builder: (ctx) {
              context = ctx;
              return const SizedBox();
            },
          ),
        ),
      );

      const url =
          'https://example.com/private/path?token=secret#private-fragment';
      await openExternalUrl(context, url, launcher: (_) async => false);
      expect(messages, hasLength(1));
      final urlLog = messages.single;
      expect(urlLog, contains('scheme=https'));
      expect(urlLog, contains('host=example.com'));
      expect(urlLog, isNot(contains('/private/path')));
      expect(urlLog, isNot(contains('token=secret')));
      expect(urlLog, isNot(contains('private-fragment')));
      expect(urlLog, isNot(contains(url)));

      messages.clear();
      const userInfoUrl =
          'https://alice:secret@example.com/private/path?token=secret#frag';
      await openExternalUrl(
        context,
        userInfoUrl,
        launcher: (_) async => throw Exception('launch failed'),
      );
      expect(messages, hasLength(1));
      final userInfoLog = messages.single;
      expect(userInfoLog, contains('scheme=https'));
      expect(userInfoLog, contains('host=example.com'));
      expect(userInfoLog, isNot(contains('alice')));
      expect(userInfoLog, isNot(contains('secret')));
      expect(userInfoLog, isNot(contains('/private/path')));
      expect(userInfoLog, isNot(contains('token=secret')));
      expect(userInfoLog, isNot(contains('frag')));
      expect(userInfoLog, isNot(contains(userInfoUrl)));

      messages.clear();
      const mail = 'mailto:alice@example.org?subject=secret';
      await openExternalUrl(
        context,
        mail,
        launcher: (_) async => throw Exception('launch failed'),
      );
      expect(messages, hasLength(1));
      final mailLog = messages.single;
      expect(mailLog, contains('scheme=mailto'));
      expect(mailLog, isNot(contains('alice@example.org')));
      expect(mailLog, isNot(contains('secret')));
      expect(mailLog, isNot(contains(mail)));
    });

    testWidgets('ルームリンク・メンション・カスタム絵文字構文と併用しても URL がリンクになる', (tester) async {
      useFakeCustomEmojiCache();
      final client = _MockClient();
      when(() => client.getRoomById(any())).thenReturn(null);
      when(() => client.getRoomByAlias(any())).thenReturn(null);
      when(() => client.userID).thenReturn(const UserId('@me:example.org'));
      when(() => client.homeserver)
          .thenReturn(Uri.parse('https://example.org'));
      when(() => client.accessToken).thenReturn('token');
      when(() => client.authenticatedMediaSupported())
          .thenAnswer((_) async => false);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            clientProvider.overrideWithValue(client),
            syncTickProvider.overrideWithValue(const AsyncData(0)),
          ],
          child: _wrap(
            MarkdownText(
              '@room :wave: https://matrix.to/#/!room:example.org '
              'https://example.com#foo:bar',
              catalog: _emojiCatalog(),
              mentions: parseEventMentions(roomMention: true),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump();

      expect(find.byType(RoomLinkPill), findsOneWidget);
      expect(find.byType(MentionPill), findsOneWidget);
      expect(find.byType(CustomEmoteImage), findsOneWidget);
      expect(_underlinedSpan(tester, 'https://example.com#foo:bar'), isNotNull);
      await tester.pumpWidget(const SizedBox());
      await tester.pump();
    });
  });
}
