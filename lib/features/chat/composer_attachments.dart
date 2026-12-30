part of 'composer.dart';

/// ファイル選択・貼り付け・ドラッグ＆ドロップの添付パイプライン。
extension _ComposerAttachments on _ComposerState {
  // ---- 添付 ----

  Future<void> _onAttachPressed() async {
    if (_pickingAttachment || !widget.room.canSendDefaultMessages) return;
    final key = _key;
    if (_detailedOpen && ref.read(composerUiProvider(key)).sending) return;
    final generation = ++_attachmentGeneration;
    _pickingAttachment = true;
    try {
      if (!ref.read(isMobilePlatformProvider)) {
        await _pickFiles(key: key);
        return;
      }
      _focus.unfocus();
      FocusManager.instance.primaryFocus?.unfocus();
      final sheet = showAttachmentSourceSheet(context);
      _attachmentSheet = sheet;
      final source = await sheet.future;
      if (identical(_attachmentSheet, sheet)) _attachmentSheet = null;
      if (!mounted || _key != key || source == null) return;
      if (!widget.room.canSendDefaultMessages) return;
      if (_detailedOpen && ref.read(composerUiProvider(key)).sending) return;
      await _pickFiles(type: source.fileType, key: key);
    } finally {
      if (generation == _attachmentGeneration) {
        _pickingAttachment = false;
      }
    }
  }

  Future<void> _pickFiles({
    required String key,
    FileType type = FileType.any,
  }) async {
    if (!mounted || _key != key || !widget.room.canSendDefaultMessages) return;
    final l10n = context.l10n;
    final dialogTitle = switch (type) {
      FileType.image => l10n.chatChooseAttachPhoto,
      FileType.video => l10n.chatChooseAttachVideo,
      _ => l10n.chatChooseAttachFile,
    };
    try {
      final files = await FilePicker.pickFiles(
        dialogTitle: dialogTitle,
        type: type,
      );
      if (!mounted ||
          _key != key ||
          !widget.room.canSendDefaultMessages ||
          files.isEmpty) {
        return;
      }
      final rawFiles = <RawAttachment>[];
      for (final f in files) {
        try {
          final bytes = await f.readAsBytes();
          if (!mounted || _key != key || !widget.room.canSendDefaultMessages) {
            return;
          }
          rawFiles.add(RawAttachment(f.name, bytes));
        } catch (e, s) {
          log('chat').warning('選択したファイルを読めません: ${f.name}', e, s);
          if (!mounted || _key != key) return;
          rootMessengerKey.currentState?.showSnackBar(
            SnackBar(content: Text(l10n.chatFileReadFailed(f.name, '$e'))),
          );
        }
      }
      if (!mounted ||
          _key != key ||
          !widget.room.canSendDefaultMessages ||
          rawFiles.isEmpty) {
        return;
      }
      await _attachFiles(rawFiles, key: key);
    } catch (e, s) {
      log('chat').warning('ファイル選択に失敗しました', e, s);
      if (!mounted || _key != key) return;
      rootMessengerKey.currentState?.showSnackBar(
        SnackBar(content: Text(l10n.chatFilePickFailed('$e'))),
      );
    }
  }

  Future<void> _pasteImage() async {
    final key = _key;
    try {
      final image = await Pasteboard.image;
      if (image == null || image.isEmpty) return;
      if (!mounted || _key != key) return;
      await _attachFiles([
        RawAttachment(
          'pasted_${DateTime.now().millisecondsSinceEpoch}.png',
          image,
        ),
      ], key: key);
    } catch (e) {
      log('chat').fine('クリップボードの画像を読めません: $e');
    }
  }

  Future<void> _onDrop(DropDoneDetails details) async {
    final key = _key;
    final rawFiles = <RawAttachment>[];
    for (final f in details.files) {
      try {
        rawFiles.add(RawAttachment(f.name, await f.readAsBytes()));
      } catch (e) {
        log('chat').warning('ドロップしたファイルを読めません: ${f.name}', e);
      }
    }
    if (!mounted || _key != key) return;
    _ui.setDragging(false);
    await _attachFiles(rawFiles, key: key);
  }

  /// ファイル選択・貼り付け・ドロップの共通添付パイプライン。
  Future<void> _attachFiles(
    List<RawAttachment> files, {
    required String key,
  }) async {
    if (files.isEmpty ||
        !mounted ||
        _key != key ||
        !widget.room.canSendDefaultMessages) {
      return;
    }
    if (_detailedOpen && ref.read(composerUiProvider(_key)).sending) return;
    try {
      final prepared = await ref.read(attachmentPreprocessorProvider)(
        files,
        context: context,
        heicConverter: ref.read(heicConverterProvider),
      );
      if (!mounted || _key != key || !widget.room.canSendDefaultMessages) {
        return;
      }
      for (final file in prepared) {
        if (!mounted || _key != key || !widget.room.canSendDefaultMessages) {
          return;
        }
        if (_detailedOpen && ref.read(composerUiProvider(_key)).sending) return;
        await _attachPreparedFile(file, key: key);
      }
    } on Object catch (e, s) {
      log('chat').warning('添付ファイルの前処理に失敗しました', e, s);
      if (!mounted || _key != key || !widget.room.canSendDefaultMessages) {
        return;
      }
      rootMessengerKey.currentState?.showSnackBar(
        SnackBar(content: Text(context.l10n.chatAttachPrepareFailed('$e'))),
      );
    }
  }

  /// 前処理済みファイルを送信待ちへ追加する。
  ///
  /// 画像の切り抜きは添付後にプレビューまたは詳細入力画面からオンデマンドで行う。
  Future<void> _attachPreparedFile(
    PreparedAttachment file, {
    required String key,
  }) async {
    if (!mounted || _key != key || !widget.room.canSendDefaultMessages) return;
    if (_detailedOpen && ref.read(composerUiProvider(_key)).sending) return;
    _ui.addPending(PendingFile(file.name, file.bytes));
  }
}
