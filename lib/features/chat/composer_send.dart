part of 'composer.dart';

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
    if (ref.read(composerUiProvider(_key)).sending) return false;
    final l10n = context.l10n;
    final sendKey = _key;
    final room = widget.room;
    final rawText = _controller.text;
    final text = rawText.trim();
    final target = ref.read(composerTargetProvider(sendKey));
    if (text.isEmpty && ref.read(composerUiProvider(sendKey)).pending.isEmpty) {
      return false;
    }

    final threadRoot = widget.threadRootId == null
        ? null
        : EventId(widget.threadRootId!);
    EventId? threadLast;
    if (threadRoot != null) {
      threadLast = EventId(widget.threadLastEventId?.call() ?? threadRoot);
    }

    final files = ref.read(composerUiProvider(sendKey).notifier).beginSend();
    _controller.clear();
    final targetNotifier = ref.read(composerTargetProvider(sendKey).notifier);
    targetNotifier.clear();
    // await をまたいで widget / ref を触らないよう、使用する参照は先に取得する。
    final uiNotifier = ref.read(composerUiProvider(sendKey).notifier);

    var sentFiles = 0;
    var textSent = false;
    try {
      var autoResizeUploadImages = false;
      var convertUploadImagesToWebp = false;
      UploadImageProcessor? processImage;
      if (files.isNotEmpty) {
        // 添付がある場合のみ設定と画像プロセッサーを解決する。テキストのみの
        // 送信は設定の読み込み完了を待たない。
        final generalSettingsState = ref.read(generalSettingsProvider);
        final generalSettingsFuture = generalSettingsState.hasValue
            ? null
            : ref.read(generalSettingsProvider.future);
        processImage = ref.read(uploadImageProcessorProvider);
        final generalSettings = generalSettingsState.hasValue
            ? generalSettingsState.requireValue
            : await generalSettingsFuture!.catchError(
                (Object _) => const GeneralSettings(),
              );
        if (!mounted) return false;
        autoResizeUploadImages = generalSettings.autoResizeUploadImages;
        convertUploadImagesToWebp = generalSettings.convertUploadImagesToWebp;
      }
      for (final f in files) {
        if (!mounted) return false;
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
        if (!mounted) return false;
        await room.sendFileEvent(
          MatrixFile.fromMimeType(bytes: uploadBytes, name: uploadName),
          threadRootEventId: threadRoot,
          threadLastEventId: threadLast,
        );
        sentFiles++;
      }
      if (text.isNotEmpty) {
        if (!mounted) return false;
        await room.sendTextEvent(
          text,
          inReplyTo: target.replyTo,
          editEventId: target.editing?.eventId,
          threadRootEventId: threadRoot,
          threadLastEventId: threadLast,
        );
        textSent = true;
      }
    } catch (e, s) {
      log('chat').warning('送信に失敗しました', e, s);
      if (mounted && _key == sendKey) {
        final remainingFiles = files.sublist(sentFiles);
        final hasNewInput = _controller.text.isNotEmpty;
        final currentTarget = ref.read(composerTargetProvider(sendKey));
        final shouldRestoreText =
            !textSent &&
            text.isNotEmpty &&
            !hasNewInput &&
            currentTarget.isEmpty;
        if (shouldRestoreText && !target.isEmpty) {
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
          _controller.value = TextEditingValue(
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
      if (mounted) {
        // 送信中に別ルームへ切り替わると旧 sendKey の autoDispose プロバイダーが
        // 破棄されている可能性があるため、ref.read で安全に取得し直す。
        ref.read(composerUiProvider(sendKey).notifier).finishSend();
        if (!_detailedOpen) _focus.requestFocus();
      }
    }
    return true;
  }
}
