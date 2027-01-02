// OBS (WHIP) 入力の受信映像プレビュー。
//
// プレビューは flutter-webrtc のエンコード済みリレーと同じレシーバーが持つ
// リモート映像トラックを描画する。表示中のみネイティブ側でデコードを有効にし、
// ピッカーと共有タイルが同時にマウントされても参照カウントでまとめて扱う。
// ネイティブ描画が不要なテストでは [whipPreviewBuilderProvider] で差し替える。

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/l10n.dart';
import '../../../app/theme.dart';
import '../whip/whip_models.dart';
import '../whip/whip_providers.dart';
import '../whip/whip_session.dart';

/// テスト差し替え用: プレビュー本体のビルダー。
///
/// null のときは本番用の [RTCVideoRenderer] を使う。参照カウントの取得・解放は
/// このウィジェット側で行い、ビルダーは描画だけを担当する。
@visibleForTesting
final whipPreviewBuilderProvider =
    Provider<Widget Function(WhipPreviewSource source)?>((_) => null);

/// WHIP 受信トラックのプレビュー領域。
class WhipPreviewView extends ConsumerStatefulWidget {
  const WhipPreviewView({super.key});

  @override
  ConsumerState<WhipPreviewView> createState() => _WhipPreviewViewState();
}

class _WhipPreviewViewState extends ConsumerState<WhipPreviewView> {
  WhipRuntime? _runtime;
  bool _previewAcquired = false;

  /// 次に描画したいトラック。非同期の初期化完了後に現在の値と比べる。
  WhipPreviewSource? _desiredSource;

  RTCVideoRenderer? _renderer;
  bool _rendererFailed = false;
  int _attachGeneration = 0;

  @override
  void initState() {
    super.initState();
    _runtime = ref.read(whipRuntimeProvider.notifier);
    ref.listenManual(
      whipPreviewEnabledProvider,
      (_, _) => _syncFromProviders(),
    );
    ref.listenManual(whipRuntimeProvider, (_, _) => _syncFromProviders());
    ref.listenManual(
      whipPreviewBuilderProvider,
      (_, _) => _syncFromProviders(),
    );
    _syncFromProviders();
  }

  @override
  void dispose() {
    _attachGeneration++;
    if (_previewAcquired) {
      _previewAcquired = false;
      _runtime?.releasePreview(this);
    }
    final renderer = _renderer;
    _renderer = null;
    if (renderer != null) {
      unawaited(_disposeRenderer(renderer));
    }
    super.dispose();
  }

  void _syncFromProviders() {
    final setting = ref.read(whipPreviewEnabledProvider);
    final enabled = setting.value ?? kDefaultWhipPreviewEnabled;
    // 設定の読み込みが終わるまでデコードの取得・描画を始めない (既定値で
    // 先走って OFF 設定でも一瞬オーナー登録するのを防ぐ)。
    final settled = setting.hasValue;
    final source = ref.read(whipRuntimeProvider).previewSource;
    final builder = ref.read(whipPreviewBuilderProvider);
    _updatePreview(source, enabled, settled, builder);
  }

  @override
  Widget build(BuildContext context) {
    final setting = ref.watch(whipPreviewEnabledProvider);
    final enabled = setting.value ?? kDefaultWhipPreviewEnabled;
    final settled = setting.hasValue;
    final source = ref.watch(whipRuntimeProvider).previewSource;
    final builder = ref.watch(whipPreviewBuilderProvider);

    final inner = _buildBody(context, source, enabled, settled, builder);
    return DecoratedBox(
      decoration: BoxDecoration(color: context.appColors.background),
      child: Center(key: const Key('whipPreview.body'), child: inner),
    );
  }

  Widget _buildBody(
    BuildContext context,
    WhipPreviewSource? source,
    bool enabled,
    bool settled,
    Widget Function(WhipPreviewSource source)? builder,
  ) {
    final l10n = context.l10n;
    final colors = context.appColors;
    if (!enabled) {
      return _placeholder(
        context,
        Icons.visibility_off_outlined,
        l10n.voiceWhipPreviewOff,
      );
    }
    if (source == null) {
      return _placeholder(
        context,
        Icons.monitor_outlined,
        l10n.voiceWhipPreviewWaiting,
      );
    }
    if (builder != null) {
      if (!settled) return _spinner();
      return builder(source);
    }
    if (_rendererFailed) {
      return _placeholder(
        context,
        Icons.error_outline,
        l10n.voiceWhipPreviewFailed,
        color: colors.danger,
      );
    }
    final renderer = _renderer;
    if (renderer == null) {
      return _spinner();
    }
    return ValueListenableBuilder<RTCVideoValue>(
      valueListenable: renderer,
      builder: (context, value, _) => Stack(
        fit: StackFit.expand,
        children: [
          RTCVideoView(
            renderer,
            objectFit: RTCVideoViewObjectFit.RTCVideoViewObjectFitContain,
          ),
          // ストリームなし (trackId のみ) のアタッチでは srcObject が設定され
          // ないため、フレームが到着してサイズイベントが出ても renderVideo は
          // false のまま。報告されたフレームサイズでデコード済みかを判定する。
          if (value.width <= 0 || value.height <= 0)
            _overlay(context, l10n.voiceWhipPreviewStarting),
        ],
      ),
    );
  }

  void _updatePreview(
    WhipPreviewSource? source,
    bool enabled,
    bool settled,
    Widget Function(WhipPreviewSource source)? builder,
  ) {
    if (!enabled || source == null) {
      _releasePreview();
      if (_desiredSource != null) {
        _attachGeneration++;
        _desiredSource = null;
        _rendererFailed = false;
        unawaited(_stopRenderer());
      }
      return;
    }
    if (!settled) return;

    _acquirePreview();
    if (_desiredSource == source &&
        (builder != null || _renderer != null || _rendererFailed)) {
      return;
    }
    _desiredSource = source;
    if (builder != null) {
      _rendererFailed = false;
      if (_renderer != null) {
        unawaited(_stopRenderer());
      }
      return;
    }
    unawaited(_attachRenderer(source));
  }

  void _acquirePreview() {
    if (_previewAcquired) return;
    final runtime = ref.read(whipRuntimeProvider.notifier);
    _runtime = runtime;
    runtime.acquirePreview(this);
    _previewAcquired = true;
  }

  void _releasePreview() {
    if (!_previewAcquired) return;
    _previewAcquired = false;
    _runtime?.releasePreview(this);
  }

  Future<void> _attachRenderer(WhipPreviewSource source) async {
    final generation = ++_attachGeneration;
    _rendererFailed = false;
    if (_renderer != null) {
      await _stopRenderer();
      if (generation != _attachGeneration || !mounted) return;
    }

    final renderer = RTCVideoRenderer();
    _renderer = renderer;
    try {
      await renderer.initialize();
      if (generation != _attachGeneration || !mounted) {
        await _disposeRenderer(renderer);
        return;
      }
      await renderer.setSrcObject(
        stream: source.stream,
        trackId: source.trackId,
      );
      if (generation != _attachGeneration || !mounted) {
        await _disposeRenderer(renderer);
        return;
      }
      if (mounted) setState(() {});
    } on Object {
      if (generation != _attachGeneration || !mounted) {
        await _disposeRenderer(renderer);
        return;
      }
      _rendererFailed = true;
      if (mounted) setState(() {});
    }
  }

  Future<void> _stopRenderer() async {
    final renderer = _renderer;
    _renderer = null;
    if (renderer == null) return;
    await _disposeRenderer(renderer);
  }

  Future<void> _disposeRenderer(RTCVideoRenderer renderer) async {
    try {
      renderer.srcObject = null;
    } on Object {
      // すでに破棄済み・未初期化なら無視する。
    }
    try {
      await renderer.dispose();
    } on Object {
      // プレビューの停止失敗で共有自体を止めない。
    }
  }

  Widget _spinner() => const SizedBox(
    width: 28,
    height: 28,
    child: CircularProgressIndicator(strokeWidth: 2.5),
  );

  Widget _placeholder(
    BuildContext context,
    IconData icon,
    String text, {
    Color? color,
  }) {
    final resolved = color ?? context.appColors.textSoft;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 32, color: resolved),
        const SizedBox(height: 8),
        Text(
          text,
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 12, color: resolved),
        ),
      ],
    );
  }

  Widget _overlay(BuildContext context, String text) {
    final colors = context.appColors;
    return Container(
      color: colors.background.withValues(alpha: 0.72),
      alignment: Alignment.center,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(
            width: 26,
            height: 26,
            child: CircularProgressIndicator(strokeWidth: 2.5),
          ),
          const SizedBox(height: 10),
          Text(text, style: TextStyle(fontSize: 12, color: colors.textSoft)),
        ],
      ),
    );
  }
}
