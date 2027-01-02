// 詳細入力のプレビュー用に、送信時の matrix SDK `markdown()` を模倣して
// `formatted_body` を組み立てる。
//
// `PillSyntax` / `MentionSyntax` は SDK の実装と同じ規則で
// `matrix.to` アンカーを生成し、タイムライン側の `parseEventMentions` /
// `parseEventRoomLinks` がそのまま使えるようにする。

import 'dart:convert';

import 'package:markdown/markdown.dart' as md;
import 'package:matrix/matrix.dart';

import 'emoji_packs.dart';

const _htmlEscape = HtmlEscape();
const _htmlAttrEscape = HtmlEscape(HtmlEscapeMode.attribute);
final _htmlTagPattern = RegExp(r'<([^>]*)>');
final _mentionBoundaryBefore = RegExp(r'[\s.!?:;(]');
final _whitespace = RegExp(r'\s+');
final _codeBlockPattern = RegExp(r'```[\s\S]*?```|~~~[\s\S]*?~~~');
final _inlineCodePattern = RegExp(r'`[^`\n]*`');

/// matrix SDK `PillSyntax` と同等の inline syntax。
class ComposerPillSyntax extends md.InlineSyntax {
  ComposerPillSyntax()
    : super(
        r'([@#!][^\s:]*:(?:[^\s]+\.\w+|[\d\.]+|\[[a-fA-F0-9:]+\])(?::\d+)?)',
      );

  @override
  bool onMatch(md.InlineParser parser, Match match) {
    if (match.start > 0 &&
        !_mentionBoundaryBefore.hasMatch(match.input[match.start - 1])) {
      parser.addNode(md.Text(match[0]!));
      return true;
    }
    final identifier = match[1]!;
    final element = md.Element.text('a', _htmlEscape.convert(identifier));
    element.attributes['href'] = _htmlAttrEscape.convert(
      'https://matrix.to/#/$identifier',
    );
    parser.addNode(element);
    return true;
  }
}

/// matrix SDK `MentionSyntax` と同等の inline syntax。
class ComposerMentionSyntax extends md.InlineSyntax {
  ComposerMentionSyntax(this.getMention)
    : super(r'(@(?:\[[^\]:]+\]|\w+)(?:#\w+)?)');

  final String? Function(String)? getMention;

  @override
  bool onMatch(md.InlineParser parser, Match match) {
    final mention = getMention?.call(match[1]!);
    if ((match.start > 0 &&
            !_mentionBoundaryBefore.hasMatch(match.input[match.start - 1])) ||
        mention == null) {
      parser.addNode(md.Text(match[0]!));
      return true;
    }
    final element = md.Element.text('a', _htmlEscape.convert(match[1]!));
    element.attributes['href'] = _htmlAttrEscape.convert(
      'https://matrix.to/#/$mention',
    );
    parser.addNode(element);
    return true;
  }
}

/// matrix SDK `EmoteSyntax` と同等の inline syntax。
///
/// `:shortcode:` / `:pack~shortcode:` を [catalog] で解決できれば
/// `<img data-mx-emoticon>` に変換し、未知のものはそのまま残す。
class ComposerEmoteSyntax extends md.InlineSyntax {
  ComposerEmoteSyntax(this.catalog)
    : super(customEmotePattern.pattern, startCharacter: 0x3a);

  final EmojiCatalog catalog;

  @override
  bool onMatch(md.InlineParser parser, Match match) {
    final raw = match[0]!;
    final pack = match[1];
    final shortcode = match[2]!;
    final image = catalog.resolve(shortcode, pack: pack);
    if (image == null) {
      parser.addNode(md.Text(raw));
      return true;
    }
    final element = md.Element.empty('img');
    element.attributes['data-mx-emoticon'] = '';
    element.attributes['src'] = _htmlAttrEscape.convert(image.mxc.toString());
    element.attributes['alt'] = _htmlAttrEscape.convert(':$shortcode:');
    element.attributes['title'] = _htmlAttrEscape.convert(':$shortcode:');
    element.attributes['height'] = '32';
    element.attributes['vertical-align'] = 'middle';
    parser.addNode(element);
    return true;
  }
}

/// コードブロック・インラインコード外に、[catalog] で解決できるカスタム
/// 絵文字が含まれるかを返す。
bool hasResolvableCustomEmote(String text, EmojiCatalog catalog) {
  if (catalog.isEmpty) return false;
  final plain = text
      .replaceAll(_codeBlockPattern, ' ')
      .replaceAll(_inlineCodePattern, ' ');
  for (final match in customEmotePattern.allMatches(plain)) {
    final pack = match[1];
    final shortcode = match[2]!;
    if (catalog.resolve(shortcode, pack: pack) != null) return true;
  }
  return false;
}

final _threeNewlines = RegExp(r'\n{3,}');
final _trailingBreaks = RegExp(r'(<br />)+$');
const _otherBlockTags = {
  'table',
  'pre',
  'ol',
  'ul',
  'h1',
  'h2',
  'h3',
  'h4',
  'h5',
  'h6',
  'blockquote',
  'div',
};

String _replaceNewlinesForSend(String text) => text.replaceAllMapped(
  _threeNewlines,
  (match) => match
      .group(0)!
      .replaceAll('\n', '<br/>')
      .replaceFirst('<br/><br/>', '\n\n'),
);

String _convertLinebreaksToBr(
  String text,
  String tagName, {
  bool exclude = false,
  String replaceWith = '<br/>',
}) {
  final parts = text.split('$tagName>');
  var convertLinebreaks = exclude;
  for (var i = 0; i < parts.length; i++) {
    if (convertLinebreaks) parts[i] = parts[i].replaceAll('\n', replaceWith);
    convertLinebreaks = !convertLinebreaks;
  }
  return parts.join('$tagName>');
}

String _formatMarkdownForSend(String input) {
  var ret = input;
  var stripPTags = '<p>'.allMatches(ret).length <= 1;
  if (stripPTags) {
    for (final tag in _otherBlockTags) {
      if (ret.contains('</$tag>')) {
        stripPTags = false;
        break;
      }
    }
  }
  ret = ret.trim().replaceAll(_trailingBreaks, '');
  ret = _convertLinebreaksToBr(ret, 'p');
  ret = _convertLinebreaksToBr(ret, 'pre', exclude: true, replaceWith: '');
  if (stripPTags) {
    ret = ret.replaceAll('<p>', '').replaceAll('</p>', '');
  }
  return ret;
}

/// 送信時の SDK `markdown()` と同様に HTML タグをエスケープし、
/// メンション／ルームリンクのアンカーを含む `formatted_body` を組み立てる。
///
/// [formatForSend] が true のときは SDK の `markdown()` と同じ後処理
/// （3 連続以上改行・単一段落の `<p>` 除去・`<pre>` 外改行の `<br/>` 変換・
/// 末尾 `<br />` 除去）を適用する。
String buildComposerFormattedBody(
  String text, {
  String? Function(String)? getMention,
  EmojiCatalog? catalog,
  bool formatForSend = false,
}) {
  var source = text.replaceAllMapped(
    _htmlTagPattern,
    (match) => '&lt;${match.group(1)}&gt;',
  );
  if (formatForSend) source = _replaceNewlinesForSend(source);
  final html = md.markdownToHtml(
    source,
    extensionSet: md.ExtensionSet.gitHubFlavored,
    inlineSyntaxes: [
      md.StrikethroughSyntax(),
      if (catalog != null) ComposerEmoteSyntax(catalog),
      ComposerPillSyntax(),
      ComposerMentionSyntax(getMention),
    ],
  );
  return formatForSend ? _formatMarkdownForSend(html) : html;
}

/// `room.getParticipants()` を必要になったときだけ 1 回走査する解決器。
class ComposerMentionResolver {
  ComposerMentionResolver(this.room);

  final Room room;
  Map<String, String>? _fragments;

  String? resolve(String mention) {
    final fragments = _fragments ??= _buildFragments();
    return fragments[mention];
  }

  Map<String, String> _buildFragments() {
    final fragments = <String, String>{};
    for (final user in room.getParticipants()) {
      for (final fragment in user.mentionFragments) {
        fragments.putIfAbsent(fragment, () => user.id);
      }
    }
    return fragments;
  }
}

/// SDK `sendTextEvent` の `m.mentions` 抽出と同じ規則で、本文中の生の
/// メンション候補（MXID・`@room`・表示名フラグメント）を解決する。
///
/// コードスパン／コードブロック内の `@` はプレビューでピルにならないため除外する。
/// [getMention] を指定すると、MXID でない表示名フラグメントも解決できる。
({Set<String> userIds, bool roomMention}) extractComposerMentions(
  String text,
  Room room, {
  String? Function(String)? getMention,
}) {
  final plain = text
      .replaceAll(_codeBlockPattern, ' ')
      .replaceAll(_inlineCodePattern, ' ');
  final potentialMentions =
      plain
          .split('@')
          .map(
            (part) => part.startsWith('[')
                ? '@${part.split(']').first}]'
                : '@${part.split(_whitespace).first}',
          )
          .toList()
        ..removeAt(0);
  final roomMention = potentialMentions.remove('@room');
  final userIds = <String>{};
  for (final token in potentialMentions) {
    if (token.isValidMatrixIdStrict(strictDomainCheck: true)) {
      userIds.add(token);
    } else if (getMention != null) {
      final resolved = getMention(token);
      if (resolved != null) userIds.add(resolved);
    }
  }
  userIds.remove(room.client.userID);
  return (userIds: userIds, roomMention: roomMention);
}
