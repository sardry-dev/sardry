// メッセージ本文（通常テキスト・Markdown・添付・暗号化・redacted 表示）。

import 'dart:async';

import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../app/l10n.dart';
import '../../app/theme.dart';
import '../../core/logging.dart';
import 'attachments.dart';
import 'custom_emoji_view.dart';
import 'emoji_only.dart';
import 'emoji_packs.dart';
import 'mention_view.dart';
import 'room_link_view.dart';

const _locale = MatrixDefaultLocalizations();

/// 外部ブラウザ等で URI を開く関数。テストで差し替えられる。
typedef ExternalUrlLauncher = Future<bool> Function(Uri uri);

Future<bool> _launchExternalApplication(Uri uri) =>
    launchUrl(uri, mode: LaunchMode.externalApplication);

final Set<String> _openingExternalUrls = <String>{};
final _hostWhitespaceOrControl = RegExp(
  r'[\s\u0000-\u001F\u007F-\u009F]',
  unicode: true,
);
final _hostLetterOrNumber = RegExp(r'[\p{L}\p{N}]', unicode: true);
final _ipv6HostPattern = RegExp(r'^[0-9A-Fa-f:.]+$');

bool _isValidExternalHost(String rawHost) {
  final String host;
  try {
    host = Uri.decodeComponent(rawHost);
  } on ArgumentError {
    return false;
  }
  if (host.isEmpty) return false;
  if (_hostWhitespaceOrControl.hasMatch(host)) return false;
  if (host.contains(':')) return _ipv6HostPattern.hasMatch(host);
  final stripped = host.replaceAll('.', '');
  if (stripped.isEmpty) return false;
  return _hostLetterOrNumber.hasMatch(stripped);
}

/// 外部アプリで開いてよい URL / mailto URI だけを返す。
Uri? parseLaunchableExternalUri(String? href) {
  if (href == null || href.isEmpty) return null;
  final uri = Uri.tryParse(href);
  if (uri == null) return null;
  final scheme = uri.scheme.toLowerCase();
  if (scheme == 'http' || scheme == 'https') {
    if (uri.hasPort && (uri.port < 1 || uri.port > 65535)) return null;
    if (!_isValidExternalHost(uri.host)) return null;
    return uri;
  }
  if (scheme == 'mailto') {
    if (uri.path.isEmpty) return null;
    final String decoded;
    try {
      decoded = Uri.decodeComponent(uri.path);
    } on ArgumentError {
      return null;
    }
    if (decoded.trim().isEmpty) return null;
    return uri;
  }
  return null;
}

String _describeUriForLog(Uri uri) {
  final scheme = uri.scheme.toLowerCase();
  if (scheme == 'http' || scheme == 'https') {
    return 'scheme=${uri.scheme} host=${uri.host}';
  }
  return 'scheme=${uri.scheme}';
}

/// 検証済みの外部 URL を開き、失敗時はログとスナックバーで通知する。
Future<void> openExternalUrl(
  BuildContext context,
  String? href, {
  ExternalUrlLauncher? launcher,
}) async {
  final uri = parseLaunchableExternalUri(href);
  if (uri == null) return;
  final key = uri.toString();
  if (!_openingExternalUrls.add(key)) return;
  try {
    final messenger = ScaffoldMessenger.maybeOf(context);
    final message = context.l10n.chatOpenLinkFailed;
    final launch = launcher ?? _launchExternalApplication;
    var opened = false;
    Object? error;
    StackTrace? stackTrace;
    try {
      opened = await launch(uri);
    } catch (e, s) {
      error = e;
      stackTrace = s;
    }
    if (opened) return;
    final description = _describeUriForLog(uri);
    if (error != null) {
      log('chat').warning('外部 URL を開けませんでした: $description', error, stackTrace);
    } else {
      log('chat').warning('外部 URL を開けませんでした: $description');
    }
    if (messenger != null && messenger.mounted) {
      messenger.showSnackBar(SnackBar(content: Text(message)));
    }
  } finally {
    _openingExternalUrls.remove(key);
  }
}

/// 本文（返信のフォールバックと編集の「* 」を取り除いたもの）。
String messageBodyOf(Event display) =>
    display.calcLocalizedBody(_locale, hideReply: true, hideEdit: true);

class MessageBody extends StatelessWidget {
  const MessageBody({
    super.key,
    required this.event,
    required this.display,
    this.catalog,
    this.senderEmotes,
    this.mentions,
    this.roomLinks,
  });
  final Event event;
  final Event display;
  final EmojiCatalog? catalog;
  final SenderEmoteSet? senderEmotes;
  final EventMentionSet? mentions;
  final EventRoomLinkSet? roomLinks;

  @override
  Widget build(BuildContext context) {
    if (event.redacted) {
      return ItalicText(
        context.l10n.chatMessageRedacted,
        icon: Icons.delete_outline,
      );
    }
    if (event.type == EventTypes.Encrypted || display.isUnableToDecrypt) {
      return ItalicText(
        context.l10n.chatMessageUndecryptable,
        icon: Icons.lock_clock_outlined,
      );
    }
    final resolvedMentions = mentions ?? parseMentionsOfEvent(display);
    final resolvedRoomLinks =
        roomLinks ?? parseEventRoomLinks(formattedBody: display.formattedText);
    final myUserId = event.room.client.userID;
    if (display.hasAttachment) {
      final caption =
          display.content.tryGet<String>('filename') != null &&
              display.content.tryGet<String>('filename') != display.body
          ? display.body
          : null;
      return Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (caption != null)
              MarkdownText(
                caption,
                catalog: catalog,
                senderEmotes: senderEmotes,
                mentions: resolvedMentions,
                roomLinks: resolvedRoomLinks,
                room: event.room,
                myUserId: myUserId,
              ),
            AttachmentView(event: display),
          ],
        ),
      );
    }
    final body = messageBodyOf(display);
    if (display.messageType == MessageTypes.Emote) {
      return MarkdownText(
        '*${display.senderFromMemoryOrFallback.calcDisplayname()}* $body',
        catalog: catalog,
        senderEmotes: senderEmotes,
        mentions: resolvedMentions,
        roomLinks: resolvedRoomLinks,
        room: event.room,
        myUserId: myUserId,
      );
    }
    if (display.messageType == MessageTypes.Notice) {
      return Opacity(
        opacity: 0.75,
        child: MarkdownText(
          body,
          catalog: catalog,
          senderEmotes: senderEmotes,
          mentions: resolvedMentions,
          roomLinks: resolvedRoomLinks,
          room: event.room,
          myUserId: myUserId,
        ),
      );
    }
    final resolvedCatalog = catalog ?? EmojiCatalog.empty;
    if (isJumboEmoji(
      body,
      catalog: resolvedCatalog,
      senderEmotes: senderEmotes,
    )) {
      return JumboEmoteText(
        body: body,
        catalog: resolvedCatalog,
        senderEmotes: senderEmotes,
      );
    }
    return MarkdownText(
      body,
      catalog: catalog,
      senderEmotes: senderEmotes,
      mentions: resolvedMentions,
      roomLinks: resolvedRoomLinks,
      room: event.room,
      myUserId: myUserId,
    );
  }
}

class MarkdownText extends StatelessWidget {
  const MarkdownText(
    this.data, {
    super.key,
    this.catalog,
    this.senderEmotes,
    this.mentions,
    this.roomLinks,
    this.room,
    this.myUserId,
    this.selectionFocusNode,
    @visibleForTesting this.externalUrlLauncher,
  });
  final String data;
  final EmojiCatalog? catalog;
  final SenderEmoteSet? senderEmotes;
  final EventMentionSet? mentions;
  final EventRoomLinkSet? roomLinks;
  final Room? room;
  final String? myUserId;

  /// 選択領域が使うフォーカスノード。省略時は [SelectionArea] が内部で作る。
  ///
  /// `canRequestFocus: false` のノードを渡すと、テキスト選択で周囲の入力欄から
  /// フォーカスを奪わないようにできる。
  final FocusNode? selectionFocusNode;
  final ExternalUrlLauncher? externalUrlLauncher;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final text = context.appText;

    final mono = MvFonts.monoStyle.copyWith(
      fontSize: 12.5,
      color: colors.accentCode,
    );
    final resolvedCatalog = catalog ?? EmojiCatalog.empty;
    final hasEmotes =
        !resolvedCatalog.isEmpty || (senderEmotes?.isNotEmpty ?? false);
    final resolvedMentions = mentions ?? EventMentionSet.empty;
    final hasMentions = resolvedMentions.isNotEmpty;
    final resolvedRoomLinks = roomLinks ?? EventRoomLinkSet.empty;
    return SelectionArea(
      focusNode: selectionFocusNode,
      child: MarkdownBody(
        key: ValueKey((
          resolvedCatalog,
          senderEmotes?.signature ?? '',
          resolvedMentions.signature,
          resolvedRoomLinks.signature,
          myUserId ?? '',
        )),
        data: data,
        softLineBreak: true,
        inlineSyntaxes: [
          if (hasEmotes)
            CustomEmoteSyntax(resolvedCatalog, senderEmotes: senderEmotes),
          if (hasMentions) MentionInlineSyntax(resolvedMentions),
          RoomLinkInlineSyntax(resolvedRoomLinks),
        ],
        builders: {
          if (hasEmotes)
            kCustomEmoteTag: CustomEmoteBuilder(catalog: resolvedCatalog),
          if (hasMentions)
            kMentionTag: MentionPillBuilder(room: room, myUserId: myUserId),
          kRoomLinkTag: RoomLinkPillBuilder(),
        },
        onTapLink: (text, href, title) {
          final link = parseMatrixToRoomLink(href);
          if (link != null) {
            final label = text.trim();
            unawaited(
              openRoomLink(
                context,
                link,
                displayName: label.isEmpty ? null : label,
              ),
            );
            return;
          }
          unawaited(
            openExternalUrl(context, href, launcher: externalUrlLauncher),
          );
        },
        styleSheet: MarkdownStyleSheet(
          p: text.message,
          a: text.message.copyWith(
            color: colors.info,
            decoration: TextDecoration.underline,
            decorationColor: colors.info,
          ),
          code: mono.copyWith(backgroundColor: colors.input),
          codeblockDecoration: BoxDecoration(
            color: colors.background,
            borderRadius: MvRadius.brMd,
          ),
          codeblockPadding: const EdgeInsets.all(10),
          blockquoteDecoration: BoxDecoration(
            border: Border(
              left: BorderSide(color: colors.borderStrong, width: 3),
            ),
          ),
          blockquotePadding: const EdgeInsets.only(left: 10),
          listBullet: text.message,
          h1: text.message.copyWith(fontSize: 20, fontWeight: FontWeight.w800),
          h2: text.message.copyWith(fontSize: 17, fontWeight: FontWeight.w800),
          h3: text.message.copyWith(fontSize: 15, fontWeight: FontWeight.w700),
          strong: TextStyle(
            fontWeight: FontWeight.w700,
            color: colors.textStrong,
          ),
          del: const TextStyle(decoration: TextDecoration.lineThrough),
        ),
      ),
    );
  }
}

class ItalicText extends StatelessWidget {
  const ItalicText(this.text, {super.key, required this.icon});
  final String text;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 14, color: colors.textDim),
        const SizedBox(width: 6),
        Flexible(
          child: Text(
            text,
            style: TextStyle(
              fontStyle: FontStyle.italic,
              color: colors.textDim,
              fontSize: 13,
            ),
          ),
        ),
      ],
    );
  }
}
