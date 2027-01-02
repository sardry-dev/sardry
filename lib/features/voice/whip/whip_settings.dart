// WHIP の設定のモデルと永続化。
//
// ポートとプレビュー表示の可否は shared_preferences に保存し、ベアラートークンは
// OS のキーストア (SecureStore / flutter_secure_storage) にだけ保存する。
// トークンを平文の shared_preferences へ保存したり、旧形式から移行したりはしない。
// キーストアが使えない環境では、トークンをプロセス内のメモリにだけ保持する
// (起動のたびに新しいトークンになる)。

import 'dart:convert';
import 'dart:math' as math;

import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/logging.dart';
import '../../../core/secure_store.dart';
import 'whip_models.dart';

/// 現在の WHIP トークンをクラッシュログのサニタイザーへ渡すための保持値。
///
/// [WhipSettingsStore] がトークンを読み書きするたびに更新する。
String? _activeWhipToken;

/// クラッシュログから伏せる WHIP のシークレット一覧。
Iterable<String?> whipCrashLogSecrets() => <String?>[_activeWhipToken];

void _rememberWhipToken(String token) {
  _activeWhipToken = token;
}

/// WHIP の設定を保存する。
///
/// 読み書きに失敗しても例外は投げない (通話や UI を止めないためログだけ残す)。
/// 読み書きは直列化され、ポートとトークンの read-modify-write が競合しない。
class WhipSettingsStore {
  WhipSettingsStore({SecureStore? secureStore})
    : _secureStore = secureStore ?? SecureStore();

  final SecureStore _secureStore;

  static const _portKey = 'voice_whip.port.v1';
  static const _previewKey = 'voice_whip.preview.v1';
  static const _tokenKey = 'voice_whip.token.v1';

  /// キーストアが使えないときにセッション内だけ保持するトークン。
  String? _memoryToken;

  bool _warnedUnavailable = false;

  /// 設定の読み書きを直列化するキュー。
  Future<void> _queue = Future<void>.value();

  Future<T> _serialized<T>(Future<T> Function() action) {
    final result = _queue.then((_) => action());
    _queue = result.then<void>((_) {}, onError: (Object _, StackTrace _) {});
    return result;
  }

  void _warnTokenMemoryOnly() {
    if (_warnedUnavailable) return;
    _warnedUnavailable = true;
    log('voice').warning(
      'OS のキーストアを利用できないため、WHIP トークンはメモリにのみ保持します '
      '(アプリを再起動すると新しいトークンになります)',
    );
  }

  /// 保存された設定を読む。トークンがまだ無い場合は作って保存する。
  Future<WhipConfig> load() => _serialized(_loadUnlocked);

  Future<WhipConfig> _loadUnlocked() async {
    final port = await _loadPort();
    final token = await _loadOrCreateToken();
    return WhipConfig(port: port, token: token);
  }

  Future<int> _loadPort() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.get(_portKey);
      if (raw is int) return clampWhipPort(raw);
      if (raw is num) return clampWhipPort(raw.toInt());
      if (raw != null) {
        log('voice').fine('WHIP 設定の port の型が不正なため既定値を使います: ${raw.runtimeType}');
      }
      return kDefaultWhipPort;
    } on Object catch (e) {
      log('voice').warning('保存された WHIP 設定の読み込みに失敗しました', e);
      return kDefaultWhipPort;
    }
  }

  Future<String> _loadOrCreateToken() async {
    final cached = _memoryToken;
    if (cached != null && cached.isNotEmpty) {
      if (!_secureStore.isAvailable) _warnTokenMemoryOnly();
      _rememberWhipToken(cached);
      return cached;
    }
    if (!_secureStore.isAvailable) {
      _warnTokenMemoryOnly();
      final token = newWhipToken();
      _memoryToken = token;
      _rememberWhipToken(token);
      return token;
    }
    final read = await _secureStore.readChecked(_tokenKey);
    if (!read.ok) {
      // 一時的な読み込み失敗で新しいトークンを作って上書きしない。
      // このセッションはメモリ上のトークンで動かす。
      _warnTokenMemoryOnly();
      final token = newWhipToken();
      _memoryToken = token;
      _rememberWhipToken(token);
      return token;
    }
    final stored = read.value;
    if (stored != null && stored.isNotEmpty) {
      _rememberWhipToken(stored);
      return stored;
    }
    final token = newWhipToken();
    await _storeToken(token);
    return token;
  }

  Future<void> _storeToken(String token) async {
    _rememberWhipToken(token);
    if (!_secureStore.isAvailable) {
      _warnTokenMemoryOnly();
      _memoryToken = token;
      return;
    }
    final saved = await _secureStore.writeChecked(_tokenKey, token);
    if (!saved) {
      _warnTokenMemoryOnly();
      _memoryToken = token;
      return;
    }
    _memoryToken = null;
  }

  /// ポートを保存する。範囲外の値は丸める。
  Future<WhipConfig> savePort(int port) {
    final clamped = clampWhipPort(port);
    return _serialized(() async {
      final token = await _loadOrCreateToken();
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setInt(_portKey, clamped);
      } on Object catch (e) {
        log('voice').warning('WHIP 設定の保存に失敗しました', e);
      }
      return WhipConfig(port: clamped, token: token);
    });
  }

  /// ベアラートークンを作り直す (OBS 側でも貼り直しが必要)。
  Future<WhipConfig> regenerateToken() {
    return _serialized(() async {
      final port = await _loadPort();
      final token = newWhipToken();
      await _storeToken(token);
      return WhipConfig(port: port, token: token);
    });
  }

  /// 既存の保存済みトークンがある場合だけローテーションする (ログアウト用)。
  ///
  /// WHIP 非対応環境や未使用環境で不要なトークンを新規作成しないための口。
  Future<bool> rotateTokenIfStored() {
    return _serialized(() async {
      if (_memoryToken != null && _memoryToken!.isNotEmpty) {
        await _storeToken(newWhipToken());
        return true;
      }
      if (!_secureStore.isAvailable) return false;
      final read = await _secureStore.readChecked(_tokenKey);
      if (!read.ok || read.value == null || read.value!.isEmpty) return false;
      await _storeToken(newWhipToken());
      return true;
    });
  }

  /// プレビュー表示の設定を読む。まだ保存されていなければ既定値 (ON) を返す。
  Future<bool> loadPreviewEnabled() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getBool(_previewKey) ?? kDefaultWhipPreviewEnabled;
    } on Object catch (e) {
      log('voice').warning('保存された WHIP プレビュー設定の読み込みに失敗しました', e);
      return kDefaultWhipPreviewEnabled;
    }
  }

  /// プレビュー表示の設定を保存する。
  Future<bool> savePreviewEnabled(bool enabled) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_previewKey, enabled);
    } on Object catch (e) {
      log('voice').warning('WHIP プレビュー設定の保存に失敗しました', e);
    }
    return enabled;
  }
}

/// 32 バイトの乱数を base64url (パディングなし) にしたトークンを作る。
///
/// トークンそのものは返すが、ログへは決して出さない。
String newWhipToken() {
  final bytes = List<int>.generate(32, (_) => _random.nextInt(256));
  return base64Url.encode(bytes).replaceAll('=', '');
}

final math.Random _random = math.Random.secure();
