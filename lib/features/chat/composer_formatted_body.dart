// 詳細入力のプレビュー用に、送信時の matrix SDK `markdown()` を模倣して
// `formatted_body` を組み立てる。
//
// `PillSyntax` / `MentionSyntax` は SDK の実装と同じ規則で
// `matrix.to` アンカーを生成し、タイムライン側の `parseEventMentions` /
// `parseEventRoomLinks` がそのまま使えるようにする。

import 'dart:convert';

import 'package:markdown/markdown.dart' as md;
import 'package:matrix/matrix.dart';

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

/// 送信時の SDK `markdown()` と同様に HTML タグをエスケープし、
/// メンション／ルームリンクのアンカーを含む `formatted_body` を組み立てる。
String buildComposerFormattedBody(
  String text, {
  String? Function(String)? getMention,
}) {
  final escaped = text.replaceAllMapped(
    _htmlTagPattern,
    (match) => '&lt;${match.group(1)}&gt;',
  );
  return md.markdownToHtml(
    escaped,
    extensionSet: md.ExtensionSet.gitHubFlavored,
    inlineSyntaxes: [
      md.StrikethroughSyntax(),
      ComposerPillSyntax(),
      ComposerMentionSyntax(getMention),
    ],
  );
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
/// メンション候補（MXID・`@room`）を解決する。
///
/// コードスパン／コードブロック内の `@` はプレビューでピルにならないため除外する。
({Set<String> userIds, bool roomMention}) extractComposerMentions(
  String text,
  Room room,
) {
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
  final userIds = <String>{
    for (final token in potentialMentions)
      if (token.isValidMatrixIdStrict(strictDomainCheck: true)) token,
  }..remove(room.client.userID);
  return (userIds: userIds, roomMention: roomMention);
}
