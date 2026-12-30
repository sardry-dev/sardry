// mxc:// の画像を表示する（認証付きメディア MSC3916 に対応）。

import 'dart:async';
import 'dart:ui' as ui;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';

import '../../core/client_manager.dart';
import '../../core/image_disk_cache.dart';

const _maxThumbCacheEntries = 500;
final _thumbCache = <String, Future<Uri>>{};
final _inFlightEvictions = <Object, Future<void>>{};

/// サムネイル URI キャッシュをクリアする（ログアウト時やテスト用）。
void clearMxcThumbCache() {
  _thumbCache.clear();
  _inFlightEvictions.clear();
}

String _mediaCacheKey(
  Client client,
  Uri mxc, {
  required bool useOriginal,
  required int size,
  required ThumbnailMethod method,
  required bool animated,
}) => useOriginal
    ? '${client.homeserver ?? ''}|$mxc#original'
    : '${client.homeserver ?? ''}|$mxc@$size#${method.name}'
          '${animated ? '|animated' : ''}';

Future<Uri> _mediaUri(
  Client client,
  Uri mxc,
  int size, {
  ThumbnailMethod method = ThumbnailMethod.crop,
  bool animated = false,
  bool useOriginal = false,
  Future<Uri> Function(Client, Uri, int)? resolver,
}) {
  final key = _mediaCacheKey(
    client,
    mxc,
    useOriginal: useOriginal,
    size: size,
    method: method,
    animated: animated,
  );
  final existing = _thumbCache[key];
  if (existing != null) return existing;

  late final Future<Uri> wrapped;
  final raw = resolver != null
      ? resolver(client, mxc, size)
      : useOriginal
      ? mxc.getDownloadUri(client)
      : mxc.getThumbnailUri(
          client,
          width: size,
          height: size,
          method: method,
          animated: animated,
        );
  wrapped = raw.then(
    (uri) {
      if (uri.toString().isEmpty && identical(_thumbCache[key], wrapped)) {
        _thumbCache.remove(key);
      }
      return uri;
    },
    onError: (Object error, StackTrace stackTrace) {
      if (identical(_thumbCache[key], wrapped)) {
        _thumbCache.remove(key);
      }
      Error.throwWithStackTrace(error, stackTrace);
    },
  );

  _thumbCache[key] = wrapped;
  while (_thumbCache.length > _maxThumbCacheEntries) {
    _thumbCache.remove(_thumbCache.keys.first);
  }
  return wrapped;
}

Future<void> _dedupedEvict({
  required String url,
  required String? cacheKey,
  required BaseCacheManager? cacheManager,
  required Duration? minFrameDuration,
  required int? evictDecodePx,
  required Future<void> Function(String url, {String? cacheKey}) evict,
}) {
  // 同じ cacheKey でもマネージャや minFrameDuration、デコード解像度が違えば
  // 別の eviction として扱う。
  final k = (cacheManager, cacheKey ?? url, minFrameDuration, evictDecodePx);
  final inFlight = _inFlightEvictions[k];
  if (inFlight != null) return inFlight;
  final future = evict(url, cacheKey: cacheKey)
      .timeout(const Duration(seconds: 2))
      .whenComplete(() {
        _inFlightEvictions.remove(k);
      });
  _inFlightEvictions[k] = future;
  return future;
}

typedef MxcImageBuilder = Widget Function(
  BuildContext context,
  String imageUrl,
  String cacheKey,
  Map<String, String> headers,
  Widget fallback,
  VoidCallback onError,
);

/// [ResizeImagePolicy.fit] の計算で対象辺が 0px になる極端なアスペクト比
/// （例: 100x1）でも最低 1px でデコードする [ResizeImage]。
class _SafeFitResizeImage extends ResizeImage {
  const _SafeFitResizeImage(
    CachedNetworkImageProvider super.imageProvider, {
    required super.width,
    required super.height,
  }) : super(policy: ResizeImagePolicy.fit);

  @override
  ImageStreamCompleter loadImage(
    ResizeImageKey key,
    ImageDecoderCallback decode,
  ) {
    Future<ui.Codec> decodeResize(
      ui.ImmutableBuffer buffer, {
      ui.TargetImageSizeCallback? getTargetSize,
    }) {
      assert(
        getTargetSize == null,
        'ResizeImage cannot be composed with another ImageProvider that applies '
        'getTargetSize.',
      );
      return decode(
        buffer,
        getTargetSize: (int intrinsicWidth, int intrinsicHeight) {
          final double aspectRatio = intrinsicWidth / intrinsicHeight;
          final int maxWidth = width ?? intrinsicWidth;
          final int maxHeight = height ?? intrinsicHeight;
          var targetWidth = intrinsicWidth;
          var targetHeight = intrinsicHeight;
          if (targetWidth > maxWidth) {
            targetWidth = maxWidth;
            targetHeight = targetWidth ~/ aspectRatio;
          }
          if (targetHeight > maxHeight) {
            targetHeight = maxHeight;
            targetWidth = (targetHeight * aspectRatio).floor();
          }
          if (targetWidth < 1) targetWidth = 1;
          if (targetHeight < 1) targetHeight = 1;
          return ui.TargetImageSize(width: targetWidth, height: targetHeight);
        },
      );
    }

    final base = imageProvider as CachedNetworkImageProvider;
    final completer = base.loadImage(base, decodeResize);
    completer.addEphemeralErrorListener((
      Object exception,
      StackTrace? stackTrace,
    ) {
      scheduleMicrotask(() {
        PaintingBinding.instance.imageCache.evict(key);
      });
    });
    return completer;
  }
}

class MxcImage extends ConsumerStatefulWidget {
  const MxcImage({
    super.key,
    required this.uri,
    required this.size,
    this.fit = BoxFit.cover,
    this.thumbnailMethod = ThumbnailMethod.crop,
    this.animated = false,
    this.useOriginal = false,
    this.cacheManager,
    this.placeholder,
    @visibleForTesting this.resolveUri,
    @visibleForTesting this.retryDelay,
    @visibleForTesting this.imageBuilder,
    @visibleForTesting this.evictCache,
  });

  final Uri uri;

  /// 取得するサムネイルの一辺（論理ピクセル）。
  final double size;
  final BoxFit fit;

  /// サムネイルの縮小方法。カスタム絵文字は [ThumbnailMethod.scale] を使う。
  final ThumbnailMethod thumbnailMethod;

  /// true ならアニメーションを維持するサムネイルを要求する（MSC2705）。
  final bool animated;

  /// true ならサムネイルではなく元画像をダウンロードして表示する。
  ///
  /// アニメーション GIF / WebP などサムネイルでアニメーションが失われる
  /// メディア（カスタム絵文字など）に使う。
  final bool useOriginal;

  /// 画像のディスクキャッシュに使うマネージャ。未指定なら
  /// [ImageDiskCache.instance] の専用キャッシュを使う。
  final BaseCacheManager? cacheManager;

  final Widget? placeholder;
  final Future<Uri> Function(Client, Uri, int)? resolveUri;
  final Duration Function(int attempt)? retryDelay;
  final MxcImageBuilder? imageBuilder;
  final Future<void> Function(String url, {String? cacheKey})? evictCache;

  static const maxRetries = 3;

  static Duration defaultRetryDelay(int attempt) => switch (attempt) {
    0 => const Duration(seconds: 2),
    1 => const Duration(seconds: 6),
    _ => const Duration(seconds: 18),
  };

  @override
  ConsumerState<MxcImage> createState() => _MxcImageState();
}

class _MxcImageState extends ConsumerState<MxcImage> {
  int _attempt = 0;
  int _reloadNonce = 0;
  Timer? _retryTimer;
  bool _hasClientIdentity = false;
  String? _lastToken;
  Uri? _lastHomeserver;
  String? _scheduledFor;
  Future<Uri>? _uriFuture;
  String? _uriFutureKey;
  int? _lastPx;

  @override
  void didUpdateWidget(covariant MxcImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    // useOriginal の URI とキャッシュキーは size / thumbnailMethod / animated に
    // 依存しないため、URI 再解決や nonce 更新による再読み込みは避ける
    // （デコード解像度 px の変化は build 側でリトライだけリセットする）。
    final thumbnailConfigChanged =
        !widget.useOriginal &&
        (oldWidget.size != widget.size ||
            oldWidget.thumbnailMethod != widget.thumbnailMethod ||
            oldWidget.animated != widget.animated);
    if (oldWidget.uri != widget.uri ||
        oldWidget.useOriginal != widget.useOriginal ||
        oldWidget.cacheManager != widget.cacheManager ||
        thumbnailConfigChanged) {
      _resetRetry(bumpNonce: true);
    }
  }

  @override
  void dispose() {
    _retryTimer?.cancel();
    super.dispose();
  }

  void _resetRetry({required bool bumpNonce}) {
    _retryTimer?.cancel();
    _retryTimer = null;
    _attempt = 0;
    _scheduledFor = null;
    _uriFuture = null;
    _uriFutureKey = null;
    if (bumpNonce) _reloadNonce++;
  }

  void _scheduleRetry({
    required String errorKey,
    String? evictUrl,
    String? evictCacheKey,
    int? evictDecodePx,
  }) {
    if (!mounted || _attempt >= MxcImage.maxRetries) return;
    if (_scheduledFor == errorKey) return;
    _scheduledFor = errorKey;
    final minFrameDuration = _minFrameDuration;
    final delay = (widget.retryDelay ?? MxcImage.defaultRetryDelay)(_attempt);
    _retryTimer?.cancel();
    _retryTimer = Timer(delay, () async {
      if (evictUrl != null && evictUrl.isNotEmpty) {
        try {
          final overrideEvict = widget.evictCache;
          final BaseCacheManager? cacheManager;
          final Future<void> Function(String url, {String? cacheKey}) evict;
          if (overrideEvict != null) {
            cacheManager = widget.cacheManager;
            evict = overrideEvict;
          } else {
            final effective =
                widget.cacheManager ?? ImageDiskCache.instance.manager;
            cacheManager = effective;
            if (evictDecodePx != null) {
              evict = (String url, {String? cacheKey}) async {
                await effective.removeFile(cacheKey ?? url);
                final baseProvider = CachedNetworkImageProvider(
                  url,
                  cacheKey: cacheKey,
                  cacheManager: effective,
                  minFrameDuration: minFrameDuration,
                );
                await _SafeFitResizeImage(
                  baseProvider,
                  width: evictDecodePx,
                  height: evictDecodePx,
                ).evict();
                await baseProvider.evict();
              };
            } else {
              evict = (String url, {String? cacheKey}) async {
                await CachedNetworkImage.evictFromCache(
                  url,
                  cacheKey: cacheKey,
                  cacheManager: effective,
                  minFrameDuration: minFrameDuration,
                );
              };
            }
          }
          await _dedupedEvict(
            url: evictUrl,
            cacheKey: evictCacheKey,
            cacheManager: cacheManager,
            minFrameDuration: minFrameDuration,
            evictDecodePx: evictDecodePx,
            evict: evict,
          );
        } on Object {
          // キャッシュ削除に失敗しても再試行自体は続行する。
        }
      }
      if (!mounted) return;
      setState(() {
        _attempt++;
        _reloadNonce++;
        _scheduledFor = null;
        _uriFuture = null;
        _uriFutureKey = null;
      });
    });
  }

  // cached_network_image 4.1.1 の MultiImageStreamCompleter は
  // frame.duration <= 10ms の極短フレームだけをこの値へ引き上げ、20〜50ms など
  // の通常フレームは元の遅延を維持する（ブラウザ互換）。そのため 100ms を
  // 維持しても通常フレームが減速されることはない。
  Duration? get _minFrameDuration => widget.useOriginal || widget.animated
      ? const Duration(milliseconds: 100)
      : null;

  Future<Uri> _ensureUriFuture(Client client, int px, String requestKey) {
    if (_uriFuture != null && _uriFutureKey == requestKey) {
      return _uriFuture!;
    }
    _uriFutureKey = requestKey;
    return _uriFuture = _mediaUri(
      client,
      widget.uri,
      px,
      method: widget.thumbnailMethod,
      animated: widget.animated,
      useOriginal: widget.useOriginal,
      resolver: widget.resolveUri,
    );
  }

  @override
  Widget build(BuildContext context) {
    final client = ref.watch(clientProvider);
    final token = client.accessToken;
    final homeserver = client.homeserver;
    if (_hasClientIdentity &&
        (_lastToken != token || _lastHomeserver != homeserver)) {
      // アクセストークンやホームサーバー更新時は即座に再試行する。
      _resetRetry(bumpNonce: true);
    }
    _hasClientIdentity = true;
    _lastToken = token;
    _lastHomeserver = homeserver;

    final dpr = MediaQuery.devicePixelRatioOf(context);
    final px = (widget.size * dpr).round().clamp(32, 800);
    if (_lastPx != null && _lastPx != px) {
      // デコード解像度が変わったら保留中のリトライを破棄する。nonce は
      // 進めないため、useOriginal では同じ URI のまま再解決も起きない。
      _resetRetry(bumpNonce: false);
    }
    _lastPx = px;
    final fallback = widget.placeholder ?? const SizedBox.shrink();
    final cacheKey = widget.useOriginal
        ? '${widget.uri}#original'
        : '${widget.uri}@$px#${widget.thumbnailMethod.name}'
              '${widget.animated ? '-animated' : ''}';
    final futureKey = '${homeserver ?? ''}|$cacheKey#$_reloadNonce';

    return FutureBuilder<Uri>(
      key: ValueKey(futureKey),
      future: _ensureUriFuture(client, px, futureKey),
      builder: (context, snap) {
        // URI やサイズ切替直後の waiting 中に前 Future の snap.data が残ると、
        // 古い HTTP URL が新しい cacheKey でキャッシュ汚染されるため待機中は fallback を返す。
        if (snap.connectionState != ConnectionState.done) {
          return fallback;
        }
        if (snap.hasError) {
          _scheduleRetry(errorKey: 'uri:$cacheKey#$_reloadNonce');
          return fallback;
        }
        final httpUri = snap.data;
        if (httpUri == null || httpUri.toString().isEmpty) {
          _scheduleRetry(errorKey: 'empty:$cacheKey#$_reloadNonce');
          return fallback;
        }
        final url = httpUri.toString();
        final headers = <String, String>{
          if (token != null) 'authorization': 'Bearer $token',
        };
        void onImageError() {
          _scheduleRetry(
            errorKey: 'img:$cacheKey@$px#$_reloadNonce',
            evictUrl: url,
            evictCacheKey: cacheKey,
            evictDecodePx: widget.useOriginal ? px : null,
          );
        }

        final builder = widget.imageBuilder;
        if (builder != null) {
          return KeyedSubtree(
            key: ValueKey('$cacheKey#$_reloadNonce'),
            child: builder(
              context,
              url,
              cacheKey,
              headers,
              fallback,
              onImageError,
            ),
          );
        }

        final effectiveCacheManager =
            widget.cacheManager ?? ImageDiskCache.instance.manager;
        if (widget.useOriginal) {
          final baseProvider = CachedNetworkImageProvider(
            url,
            cacheKey: cacheKey,
            cacheManager: effectiveCacheManager,
            headers: headers,
            minFrameDuration: _minFrameDuration,
          );
          final resizedProvider = _SafeFitResizeImage(
            baseProvider,
            width: px,
            height: px,
          );
          return Image(
            key: ValueKey('$cacheKey#$_reloadNonce'),
            image: resizedProvider,
            fit: widget.fit,
            frameBuilder: (context, child, frame, wasSynchronouslyLoaded) {
              if (frame == null) return fallback;
              return child;
            },
            errorBuilder: (context, error, stackTrace) {
              onImageError();
              return fallback;
            },
          );
        }

        return CachedNetworkImage(
          key: ValueKey('$cacheKey#$_reloadNonce'),
          imageUrl: url,
          cacheKey: cacheKey,
          cacheManager: effectiveCacheManager,
          httpHeaders: headers,
          fit: widget.fit,
          minFrameDuration: _minFrameDuration,
          fadeInDuration: const Duration(milliseconds: 120),
          placeholder: (_, _) => fallback,
          errorWidget: (_, _, _) {
            onImageError();
            return fallback;
          },
        );
      },
    );
  }
}
