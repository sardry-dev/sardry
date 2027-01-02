part of 'composer.dart';

EmojiCatalog? _tryReadEmojiCatalog(ProviderContainer container, String roomId) {
  try {
    return container.read(emojiCatalogProvider(roomId));
  } catch (e, s) {
    log('chat').fine('絵文字カタログを取得できません', e, s);
    return null;
  }
}

Future<void> _sendCustomEmoteText({
  required Room room,
  required String text,
  required EmojiCatalog catalog,
  required ComposerTarget target,
  required EventId? threadRoot,
  required EventId? threadLast,
}) async {
  final resolver = ComposerMentionResolver(room);
  final formattedBody = buildComposerFormattedBody(
    text,
    getMention: resolver.resolve,
    catalog: catalog,
    formatForSend: true,
  );
  final extracted = extractComposerMentions(
    text,
    room,
    getMention: resolver.resolve,
  );
  final userIds = <String>{...extracted.userIds};
  final replyTo = target.replyTo;
  if (replyTo != null) userIds.add(replyTo.senderId);
  final content = <String, dynamic>{
    'msgtype': MessageTypes.Text,
    'body': text,
    'format': 'org.matrix.custom.html',
    'formatted_body': formattedBody,
    if (extracted.roomMention || userIds.isNotEmpty)
      'm.mentions': {
        if (extracted.roomMention) 'room': true,
        if (userIds.isNotEmpty) 'user_ids': userIds.toList(),
      },
  };
  await room.sendEvent(
    content,
    inReplyTo: replyTo,
    editEventId: target.editing?.eventId,
    threadRootEventId: threadRoot,
    threadLastEventId: threadLast,
  );
}

/// 送信・編集対象の制御。
extension _ComposerSend on _ComposerState {
  Event? _lastOwnMessage() {
    final me = widget.room.client.userID;
    final last = widget.room.lastEvent;
    if (last != null &&
        last.senderId == me &&
        last.type == EventTypes.Message &&
        last.messageType == MessageTypes.Text &&
        !last.redacted) {
      return last;
    }
    return null;
  }

  void _startEdit(Event e) {
    ref.read(composerTargetProvider(_key).notifier).edit(e);
  }

  void _cancelTarget() {
    final wasEditing = ref.read(composerTargetProvider(_key)).editing != null;
    ref.read(composerTargetProvider(_key).notifier).clear();
    if (wasEditing) _controller.clear();
  }

  /// メッセージを送信する。送信成功時は `true`、失敗・送信対象なしは `false`。
  Future<bool> _send() async {
    // 送信中にシェル差し替えで Composer が破棄されても送信・復元を続けられるよう、
    // await をまたいで widget / ref / context を使わず、事前に取得した参照だけを使う。
    final container = ProviderScope.containerOf(context, listen: false);
    final sendKey = _key;
    if (container.read(composerUiProvider(sendKey)).sending) return false;
    final uiNotifier = container.read(composerUiProvider(sendKey).notifier);
    final sendGeneration = uiNotifier.generation;
    final roomId = widget.room.id;
    final initialNavRoomId = container.read(navProvider).roomId;
    bool isSendContextActive() {
      if (uiNotifier.isDisposed || uiNotifier.generation != sendGeneration) {
        return false;
      }
      final currentNavRoomId = container.read(navProvider).roomId;
      if (initialNavRoomId != null) return currentNavRoomId == roomId;
      // navProvider にルームが設定されていないテストなどでは、同じ Composer が
      // 生きている場合だけ復元する。
      return currentNavRoomId == null && mounted && _key == sendKey;
    }

    final l10n = context.l10n;
    final room = widget.room;
    final controller = _controller;
    final rawText = controller.text;
    final text = rawText.trim();
    final target = container.read(composerTargetProvider(sendKey));
    if (text.isEmpty &&
        container.read(composerUiProvider(sendKey)).pending.isEmpty) {
      return false;
    }

    final threadRoot = widget.threadRootId == null
        ? null
        : EventId(widget.threadRootId!);
    EventId? threadLast;
    if (threadRoot != null) {
      threadLast = EventId(widget.threadLastEventId?.call() ?? threadRoot);
    }

    final files = uiNotifier.beginSend();
    controller.clear();
    container.read(composerTargetProvider(sendKey).notifier).clear();

    var sentFiles = 0;
    var textSent = false;
    try {
      var autoResizeUploadImages = false;
      var convertUploadImagesToWebp = false;
      var randomFileNameMode = RandomFileNameMode.none;
      UploadImageProcessor? processImage;
      if (files.isNotEmpty) {
        // 添付がある場合のみ設定と画像プロセッサーを解決する。テキストのみの
        // 送信は設定の読み込み完了を待たない。
        final generalSettingsState = container.read(generalSettingsProvider);
        final generalSettingsFuture = generalSettingsState.hasValue
            ? null
            : container.read(generalSettingsProvider.future);
        processImage = container.read(uploadImageProcessorProvider);
        final generalSettings = generalSettingsState.hasValue
            ? generalSettingsState.requireValue
            : await generalSettingsFuture!.catchError(
                (Object _) => const GeneralSettings(),
              );
        if (!isSendContextActive()) return false;
        autoResizeUploadImages = generalSettings.autoResizeUploadImages;
        convertUploadImagesToWebp = generalSettings.convertUploadImagesToWebp;
        randomFileNameMode = generalSettings.randomFileNameMode;
      }
      final usedRandomNames = <String>{};
      for (final f in files) {
        if (!isSendContextActive()) return false;
        var uploadBytes = f.bytes;
        var uploadName = f.name;
        if (autoResizeUploadImages || convertUploadImagesToWebp) {
          try {
            final prepared = await processImage!(
              f.bytes,
              name: f.name,
              maxDimension: autoResizeUploadImages
                  ? kDefaultMaxImageDimension
                  : null,
              convertJpegAndPngToWebp: convertUploadImagesToWebp,
            );
            uploadBytes = prepared.bytes;
            uploadName = prepared.name;
          } catch (e, s) {
            // 画像前処理は best-effort。失敗しても元バイト列・元ファイル名で
            // 送信を続ける。
            log('chat').warning('画像の前処理に失敗したため元の画像を送信します (${f.name})', e, s);
          }
        }
        if (!isSendContextActive()) return false;
        // 画像前処理（WebP 変換など）の後、実際にアップロードする名前だけを
        // ランダム化する。表示用の PendingFile.name は変更しない。
        if (shouldRandomizeFileName(
          mode: randomFileNameMode,
          name: uploadName,
          bytes: uploadBytes,
          override: f.randomizeFileNameOverride,
        )) {
          uploadName = generateRandomFileName(
            originalName: uploadName,
            usedNames: usedRandomNames,
          );
        }
        await room.sendFileEvent(
          MatrixFile.fromMimeType(bytes: uploadBytes, name: uploadName),
          threadRootEventId: threadRoot,
          threadLastEventId: threadLast,
        );
        sentFiles++;
      }
      if (text.isNotEmpty) {
        if (!isSendContextActive()) return false;
        final catalog =
            !text.startsWith('/') && customEmotePattern.hasMatch(text)
            ? _tryReadEmojiCatalog(container, roomId)
            : null;
        if (catalog != null && hasResolvableCustomEmote(text, catalog)) {
          await _sendCustomEmoteText(
            room: room,
            text: text,
            catalog: catalog,
            target: target,
            threadRoot: threadRoot,
            threadLast: threadLast,
          );
        } else {
          await room.sendTextEvent(
            text,
            inReplyTo: target.replyTo,
            editEventId: target.editing?.eventId,
            threadRootEventId: threadRoot,
            threadLastEventId: threadLast,
          );
        }
        textSent = true;
      }
    } catch (e, s) {
      log('chat').warning('送信に失敗しました', e, s);
      if (isSendContextActive()) {
        final remainingFiles = files.sublist(sentFiles);
        final hasNewInput = controller.text.isNotEmpty;
        final currentTarget = container.read(composerTargetProvider(sendKey));
        final shouldRestoreText =
            !textSent &&
            text.isNotEmpty &&
            !hasNewInput &&
            currentTarget.isEmpty;
        if (shouldRestoreText && !target.isEmpty) {
          final targetNotifier = container.read(
            composerTargetProvider(sendKey).notifier,
          );
          if (target.editing != null) {
            targetNotifier.edit(target.editing!);
          } else if (target.replyTo != null) {
            targetNotifier.reply(target.replyTo!);
          }
        }
        if (remainingFiles.isNotEmpty) {
          uiNotifier.prependPending(remainingFiles);
        }
        if (shouldRestoreText) {
          controller.value = TextEditingValue(
            text: rawText,
            selection: TextSelection.collapsed(offset: rawText.length),
          );
        }
      }
      rootMessengerKey.currentState?.showSnackBar(
        SnackBar(content: Text(l10n.chatSendFailedWithError('$e'))),
      );
      return false;
    } finally {
      if (isSendContextActive()) {
        // 送信中にシェルが差し替わって Composer が破棄されても、Provider 経由で
        // 送信状態を確実に終了させる。
        uiNotifier.finishSend();
        if (mounted && !_detailedOpen) _focus.requestFocus();
      }
    }
    return true;
  }
}
