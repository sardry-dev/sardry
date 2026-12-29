// ルーム参加失敗の原因切り分け用の純粋関数とモデル。

import 'dart:convert';

import 'package:matrix/matrix.dart';

import 'space_tree.dart';

/// via の解決元。
enum JoinViaSource { spaceChild, roomIdDomain, explicit, none }

/// 診断ログの 1 フィールドあたりの最大文字数。
const int maxDiagnosticFieldLength = 256;

/// 診断ログに含める URI の最大文字数。
const int maxDiagnosticUriLength = 512;

/// 診断ログに含める via などのリスト要素数の上限。
const int maxDiagnosticListItems = 8;

/// [formatJoinErrorDetail] に含める raw 追加キー数の上限。
const int maxDiagnosticRawEntries = 16;

/// 診断ログ 1 行の最大文字数。
const int maxDiagnosticLineLength = 2048;

/// via と、その解決元を返す。
///
/// m.space.child の via を優先し、空なら `!localpart:server` 形式のルーム ID の
/// ドメイン部を 1 件だけ使う。Room v12 の `!hash` 形式やエイリアスでは
/// サーバーを推測できないので null（サーバーに任せる）。
({List<String>? via, JoinViaSource source}) resolveJoinViaDetail(
  String roomId,
  List<String> via,
) {
  final normalized = normalizeSpaceVia(via);
  if (normalized.isNotEmpty) {
    return (via: normalized, source: JoinViaSource.spaceChild);
  }
  final colon = roomId.indexOf(':');
  if (!roomId.startsWith('!') || colon < 0 || colon == roomId.length - 1) {
    return (via: null, source: JoinViaSource.none);
  }
  return (
    via: [roomId.substring(colon + 1)],
    source: JoinViaSource.roomIdDomain,
  );
}

final _keySeparators = RegExp(r'[^a-z0-9]');

String _normalizeKey(String key) =>
    key.toLowerCase().replaceAll(_keySeparators, '');

/// クエリキーやエラー raw のキーが機密情報を含むか判定する。
///
/// 大文字小文字や `-` / `_` の区切り揺れを正規化し、token / secret /
/// password / auth / api_key / key 系を除外する。`via` や `server_name`
/// など通常の Matrix パラメータは誤って落とさない。
bool _isSensitiveQueryKey(String key) {
  final normalized = _normalizeKey(key);
  if (normalized.isEmpty) return false;
  if (normalized.contains('token') ||
      normalized.contains('secret') ||
      normalized.contains('password') ||
      normalized.contains('passwd') ||
      normalized.contains('auth') ||
      normalized.contains('apikey') ||
      normalized.contains('credential')) {
    return true;
  }
  return normalized == 'key' ||
      normalized.startsWith('key') ||
      normalized.endsWith('key');
}

final _sensitiveTextPattern = RegExp(
  r'''\b(access[_-]?token|refresh[_-]?token|id[_-]?token|token|secret|password|passwd|authorization|auth|api[_-]?key|apikey|x[_-]?api[_-]?key|key)\s*([=:])\s*([^\s&,;'"<>]+)''',
  caseSensitive: false,
);

final _bearerPattern = RegExp(
  r'''\b(bearer)\s+[A-Za-z0-9._~+/=-]+''',
  caseSensitive: false,
);

String _redactSensitiveText(String value) {
  var redacted = value.replaceAllMapped(
    _sensitiveTextPattern,
    (match) => '${match[1]}${match[2]}***',
  );
  redacted = redacted.replaceAllMapped(
    _bearerPattern,
    (match) => '${match[1]} ***',
  );
  return redacted;
}

String _toSingleLine(String value) {
  final buffer = StringBuffer();
  for (final rune in value.runes) {
    final isControl =
        rune < 0x20 ||
        (rune >= 0x7f && rune <= 0x9f) ||
        rune == 0x2028 ||
        rune == 0x2029;
    buffer.writeCharCode(isControl ? 0x20 : rune);
  }
  return buffer.toString();
}

String _truncate(String value, int maxLength) {
  if (value.length <= maxLength) return value;
  if (maxLength <= 3) return value.substring(0, maxLength);
  const suffix = '...';
  final budget = maxLength - suffix.length;
  final buffer = StringBuffer();
  var length = 0;
  for (final rune in value.runes) {
    final char = String.fromCharCode(rune);
    if (length + char.length > budget) break;
    buffer.write(char);
    length += char.length;
  }
  buffer.write(suffix);
  return buffer.toString();
}

/// 診断ログに埋め込む値を 1 行に正規化し、機密パターンを伏せて切り詰める。
String sanitizeDiagnosticValue(
  Object? value, {
  int maxLength = maxDiagnosticFieldLength,
}) {
  if (value == null) return 'null';
  final text = value is Membership ? value.name : '$value';
  return _truncate(_redactSensitiveText(_toSingleLine(text)), maxLength);
}

String _safeDecodeQueryComponent(String raw) {
  try {
    return Uri.decodeQueryComponent(raw);
  } catch (_) {
    return raw;
  }
}

/// 診断ログ用に、URI からパスとクエリ文字列だけを残す。
///
/// userInfo と fragment は含めない。`access_token` などの機密クエリパラメータは
/// 大文字小文字や区切り揺れを問わず除外し、`via` などの複数同名パラメータは
/// 順序通り保持する。不正なパーセントエンコードでも例外を投げない。
String sanitizeDiagnosticUri(Uri uri) {
  final kept = <String>[];
  if (uri.hasQuery) {
    for (final part in uri.query.split('&')) {
      if (part.isEmpty) continue;
      final eq = part.indexOf('=');
      final rawKey = eq >= 0 ? part.substring(0, eq) : part;
      final key = _safeDecodeQueryComponent(rawKey);
      if (_isSensitiveQueryKey(key)) continue;
      kept.add(part);
    }
  }
  final path = uri.path;
  final raw = kept.isEmpty ? path : '$path?${kept.join('&')}';
  final sanitized = _redactSensitiveText(_toSingleLine(raw));
  return _truncate(sanitized, maxDiagnosticUriLength);
}

String _formatList(List<String>? values) {
  if (values == null) return 'null';
  final items = values
      .take(maxDiagnosticListItems)
      .map(sanitizeDiagnosticValue)
      .toList();
  if (values.length > maxDiagnosticListItems) items.add('...');
  return '[${items.join(',')}]';
}

/// 診断ログ用に via などの文字列リストを 1 行へ整形する。
String formatDiagnosticList(List<String>? values) => _formatList(values);

String _formatFieldValue(Object? value) {
  if (value == null) return 'null';
  if (value is Membership) return value.name;
  return sanitizeDiagnosticValue(value);
}

Object? _sanitizeNested(Object? value, {int depth = 0}) {
  if (depth >= 6) return '...';
  if (value is Map) {
    final result = <String, Object?>{};
    var count = 0;
    for (final entry in value.entries) {
      final key = '${entry.key}';
      if (_isSensitiveQueryKey(key)) continue;
      if (count >= maxDiagnosticRawEntries) break;
      count++;
      result[sanitizeDiagnosticValue(key, maxLength: 64)] = _sanitizeNested(
        entry.value,
        depth: depth + 1,
      );
    }
    return result;
  }
  if (value is List) {
    final result = <Object?>[];
    for (final item in value.take(maxDiagnosticListItems)) {
      result.add(_sanitizeNested(item, depth: depth + 1));
    }
    if (value.length > maxDiagnosticListItems) result.add('...');
    return result;
  }
  if (value is String) return sanitizeDiagnosticValue(value);
  if (value == null || value is num || value is bool) return value;
  return sanitizeDiagnosticValue(value);
}

String _formatRawValue(Object? value) {
  if (value == null) return 'null';
  if (value is String) return sanitizeDiagnosticValue(value);
  if (value is num || value is bool) return '$value';
  final sanitized = _sanitizeNested(value);
  try {
    return sanitizeDiagnosticValue(jsonEncode(sanitized));
  } catch (_) {
    return sanitizeDiagnosticValue(value);
  }
}

/// 1 回の参加試行のコンテキストを 1 行の key=value 形式に整形する。
String formatJoinAttemptLog({
  required String roomId,
  required bool roomIdHasDomain,
  Object? canonicalAlias,
  Object? localMembership,
  Object? homeserver,
  List<String>? rawVia,
  List<String>? resolvedVia,
  JoinViaSource? viaSource,
  String? parentSpaceId,
  bool? parentSpaceJoined,
  List<String>? parentRawVia,
  List<String>? parentResolvedVia,
  JoinViaSource? parentViaSource,
}) {
  final parts = <String>[
    'roomId=${sanitizeDiagnosticValue(roomId)}',
    'roomIdHasDomain=$roomIdHasDomain',
    'canonicalAlias=${_formatFieldValue(canonicalAlias)}',
    'localMembership=${_formatFieldValue(localMembership)}',
    'homeserver=${_formatFieldValue(homeserver)}',
    'rawVia=${_formatList(rawVia)}',
    'resolvedVia=${_formatList(resolvedVia)}',
    'viaSource=${viaSource?.name ?? 'null'}',
    if (parentSpaceId != null) ...[
      'parentSpaceId=${sanitizeDiagnosticValue(parentSpaceId)}',
      'parentSpaceJoined=${parentSpaceJoined ?? 'null'}',
      'parentRawVia=${_formatList(parentRawVia)}',
      'parentResolvedVia=${_formatList(parentResolvedVia)}',
      'parentViaSource=${parentViaSource?.name ?? 'null'}',
    ],
  ];
  return _truncate(parts.join(' '), maxDiagnosticLineLength);
}

/// モック化された Client でも安全に homeserver を読む。
Uri? safeClientHomeserver(Client client) {
  try {
    return client.homeserver;
  } catch (_) {
    return null;
  }
}

/// モック化された Client でも安全に userID を読む。
UserId? safeClientUserId(Client client) {
  try {
    return client.userID;
  } catch (_) {
    return null;
  }
}

/// モック化された Client でも安全にルームを引く。
Room? safeClientRoomById(Client client, RoomId id) {
  try {
    return client.getRoomById(id);
  } catch (_) {
    return null;
  }
}

/// モック化された Room でも安全に membership を読む。
Membership? safeRoomMembership(Room? room) {
  if (room == null) return null;
  try {
    return room.membership;
  } catch (_) {
    return null;
  }
}

/// モック化された Client でも安全にルームの membership を読む。
Membership? safeClientRoomMembership(Client client, RoomId id) =>
    safeRoomMembership(safeClientRoomById(client, id));

String? _safeHomeserverText(Client client) {
  final homeserver = safeClientHomeserver(client);
  if (homeserver != null) {
    try {
      return homeserver.toString();
    } catch (_) {
      // userID のドメインへフォールバックする。
    }
  }
  final userId = safeClientUserId(client);
  if (userId == null) return null;
  try {
    return userId.domain;
  } catch (_) {
    return null;
  }
}

/// Client の状態を読んで参加試行のコンテキストを 1 行に整形する。
String formatJoinAttemptLogForClient(
  Client client,
  String roomIdOrAlias, {
  List<String>? rawVia,
  List<String>? resolvedVia,
  JoinViaSource? viaSource,
  String? canonicalAlias,
  String? parentSpaceId,
  bool? parentSpaceJoined,
  List<String>? parentRawVia,
  List<String>? parentResolvedVia,
  JoinViaSource? parentViaSource,
}) {
  final knownRoomId = roomIdOrAlias.startsWith('!')
      ? RoomId(roomIdOrAlias)
      : null;
  final localRoom = knownRoomId == null
      ? null
      : safeClientRoomById(client, knownRoomId);
  final homeserver = _safeHomeserverText(client);
  final colon = roomIdOrAlias.indexOf(':');
  final hasDomain =
      roomIdOrAlias.startsWith('!') &&
      colon > 0 &&
      colon < roomIdOrAlias.length - 1;
  return formatJoinAttemptLog(
    roomId: roomIdOrAlias,
    roomIdHasDomain: hasDomain,
    canonicalAlias: canonicalAlias,
    localMembership: safeRoomMembership(localRoom)?.name,
    homeserver: homeserver,
    rawVia: rawVia,
    resolvedVia: resolvedVia,
    viaSource: viaSource,
    parentSpaceId: parentSpaceId,
    parentSpaceJoined: parentSpaceJoined,
    parentRawVia: parentRawVia,
    parentResolvedVia: parentResolvedVia,
    parentViaSource: parentViaSource,
  );
}

/// 参加 API の例外を診断用に 1 行の key=value 形式へ整形する。
String formatJoinErrorDetail(Object error) {
  if (error is! MatrixException) {
    return 'type=${sanitizeDiagnosticValue(error.runtimeType)}';
  }
  final response = error.response;
  final parts = <String>[
    'status=${response?.statusCode ?? 'null'}',
    'errcode=${sanitizeDiagnosticValue(error.errcode)}',
    'error=${sanitizeDiagnosticValue(error.errorMessage)}',
  ];
  final retryAfterMs = error.retryAfterMs;
  if (retryAfterMs != null) parts.add('retryAfterMs=$retryAfterMs');
  final requestUrl = response?.request?.url;
  if (requestUrl != null) {
    parts.add('request=${sanitizeDiagnosticUri(requestUrl)}');
  }
  const knownKeys = {'errcode', 'error', 'retry_after_ms'};
  var added = 0;
  for (final entry in error.raw.entries) {
    if (knownKeys.contains(entry.key)) continue;
    if (_isSensitiveQueryKey(entry.key)) continue;
    if (added >= maxDiagnosticRawEntries) break;
    added++;
    final key = sanitizeDiagnosticValue(entry.key);
    parts.add('$key=${_formatRawValue(entry.value)}');
  }
  return _truncate(parts.join(' '), maxDiagnosticLineLength);
}
