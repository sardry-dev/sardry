// 詳細入力のプレビュー用に、送信時の `formatted_body` を 1 回だけ組み立てて
// メンションとルームリンクをまとめて抽出する。

import 'package:matrix/matrix.dart';

import 'composer_formatted_body.dart';
import 'mention_view.dart';
import 'room_link_view.dart';

/// 入力中テキストからメンションとルームリンクをまとめて抽出する。
///
/// 送信時に SDK が生成する `formatted_body` と同じアンカーを組み立て、
/// タイムライン側の `parseEventMentions` / `parseEventRoomLinks` を共有する。
({EventMentionSet mentions, EventRoomLinkSet roomLinks}) parseComposerMarkdown(
  String text,
  Room room,
) {
  final lower = text.toLowerCase();
  final hasMatrixTo = lower.contains('matrix.to');
  if (!text.contains('@') &&
      !text.contains('#') &&
      !text.contains('!') &&
      !hasMatrixTo) {
    return (mentions: EventMentionSet.empty, roomLinks: EventRoomLinkSet.empty);
  }
  final resolver = ComposerMentionResolver(room);
  final formattedBody = buildComposerFormattedBody(
    text,
    getMention: resolver.resolve,
  );
  return (
    mentions: parseComposerMentionsFromFormattedBody(
      text: text,
      formattedBody: formattedBody,
      room: room,
    ),
    roomLinks: parseEventRoomLinks(formattedBody: formattedBody),
  );
}
