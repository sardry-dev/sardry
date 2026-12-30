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
  List<String> via, {
  JoinViaSource nonEmptySource = JoinViaSource.spaceChild,
}) {
  final normalized = normalizeSpaceVia(via);
  if (normalized.isNotEmpty) {
    return (via: normalized, source: nonEmptySource);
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
final _matrixErrorCodePattern = RegExp(r'^m_[a-z0-9_]+$', caseSensitive: false);
final _nonSensitiveAuthPattern = RegExp(r'^(?:un)?authori[sz]e[ds]?$');
const _sensitiveKeySegments =
    ' token secret password passwd apikey credential key auth '
    'authorization authorisation ';
final _keySegmentPattern = RegExp(
  r'[^A-Za-z0-9]+|(?<=[a-z0-9])(?=[A-Z])|(?<=[A-Z])(?=[A-Z][a-z])',
);

List<String> _keySegments(String key) => [
  for (final segment in key.split(_keySegmentPattern))
    if (segment.isNotEmpty) segment.toLowerCase(),
];

bool _isSensitiveSegment(String segment) =>
    _sensitiveKeySegments.contains(' $segment ') ||
    _sensitiveKeySegments.contains(
      ' ${segment.endsWith('s') ? segment.substring(0, segment.length - 1) : segment} ',
    );

/// クエリキーやエラー raw のキーが機密情報を含むか判定する。
///
/// camelCase と非英数字の区切りでセグメント化し、token / secret /
/// password / auth / api_key / key 系のセグメントだけを除外する。
bool _isSensitiveKey(String key) {
  final trimmed = key.trim();
  if (trimmed.isEmpty) return false;
  if (_matrixErrorCodePattern.hasMatch(trimmed)) return false;
  final normalized = trimmed.toLowerCase().replaceAll(_keySeparators, '');
  if (normalized.isEmpty || _nonSensitiveAuthPattern.hasMatch(normalized)) {
    return false;
  }
  if (_keySegments(trimmed).any(_isSensitiveSegment)) return true;
  return normalized.endsWith('auth');
}

final _sensitiveKeyPattern = RegExp(
  r'''(?<![A-Za-z0-9_.-])("([^"\r\n]+)"|'([^'\r\n]+)'|([A-Za-z0-9_.-]+))(\s*[:=]\s*)''',
  caseSensitive: false,
);
final _sensitiveTextPattern = RegExp(
  r'''(?<![A-Za-z0-9_.-])("([^"\r\n]+)"|'([^'\r\n]+)'|([A-Za-z0-9_.-]+))(\s*[:=]\s*)("((?:\\.|[^"\\\r\n])*)"|'((?:\\.|[^'\\\r\n])*)'|((?:bearer\s+|basic\s+)?(?:\\.|[^\s&,;'"<>()\[\]{}\\])+))''',
  caseSensitive: false,
);
final _bearerPattern = RegExp(
  r'''\b(bearer)\s+[A-Za-z0-9._~+/=-]+''',
  caseSensitive: false,
);
final _alreadyMaskedBearerPattern = RegExp(
  r'^bearer\s+\*+$',
  caseSensitive: false,
);
Match? _nextSensitiveMatch(String text, int start, int limit) {
  var cursor = start;
  while (cursor < limit) {
    final iterator = _sensitiveKeyPattern.allMatches(text, cursor).iterator;
    if (!iterator.moveNext()) return null;
    final match = iterator.current;
    if (match.start >= limit) return null;
    if (match.end <= limit) return match;
    cursor = match.start + 1;
  }
  return null;
}

String _redactSensitiveText(String value) {
  final masked = value.replaceAllMapped(
    _bearerPattern,
    (match) => '${match[1]} ***',
  );
  final output = StringBuffer();
  final frames = <({int end, String suffix, int resume})>[
    (end: masked.length, suffix: '', resume: masked.length),
  ];
  var index = 0;
  while (frames.isNotEmpty) {
    final frame = frames.last;
    if (index >= frame.end) {
      output.write(frame.suffix);
      index = frame.resume;
      frames.removeLast();
      continue;
    }
    final match = _nextSensitiveMatch(masked, index, frame.end);
    if (match == null) {
      output.write(masked.substring(index, frame.end));
      index = frame.end;
      continue;
    }
    final rawKey = match[1]!;
    final key = match[2] ?? match[3] ?? match[4] ?? '';
    final separator = match[5]!;
    final valueStart = match.end;
    output.write(masked.substring(index, match.start));
    final sensitive = _isSensitiveKey(key);
    final quotedStart =
        valueStart < frame.end &&
        (masked.codeUnitAt(valueStart) == 0x22 ||
            masked.codeUnitAt(valueStart) == 0x27);
    if (!sensitive && !quotedStart) {
      output.write(rawKey);
      output.write(separator);
      index = valueStart;
      continue;
    }
    final full = _sensitiveTextPattern.matchAsPrefix(masked, match.start);
    if (full == null || full.end > frame.end) {
      output.write(rawKey);
      output.write(separator);
      index = valueStart;
      continue;
    }
    final rawValue = full[6]!;
    final quoted = rawValue.startsWith('"') || rawValue.startsWith("'");
    if (!sensitive) {
      final quote = rawValue[0];
      output.write('$rawKey$separator$quote');
      frames.add((end: full.end - 1, suffix: quote, resume: full.end));
      index = valueStart + 1;
      continue;
    }
    final innerValue = quoted
        ? rawValue.substring(1, rawValue.length - 1)
        : rawValue;
    if (_alreadyMaskedBearerPattern.hasMatch(innerValue)) {
      output.write(full[0]!);
      index = full.end;
      continue;
    }
    if (quoted) {
      final quote = rawValue[0];
      output.write('$rawKey$separator$quote***$quote');
    } else {
      output.write('$rawKey$separator***');
    }
    index = full.end;
  }
  return output.toString();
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
      if (_isSensitiveKey(key)) continue;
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
      if (_isSensitiveKey(key)) continue;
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
    final type = sanitizeDiagnosticValue(error.runtimeType);
    String? message;
    try {
      message = sanitizeDiagnosticValue(error.toString());
    } catch (_) {
      message = null;
    }
    if (message == null || message.trim().isEmpty) {
      return 'type=$type';
    }
    return _truncate('type=$type message=$message', maxDiagnosticLineLength);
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
    if (_isSensitiveKey(entry.key)) continue;
    if (added >= maxDiagnosticRawEntries) break;
    added++;
    final key = sanitizeDiagnosticValue(entry.key);
    parts.add('$key=${_formatRawValue(entry.value)}');
  }
  return _truncate(parts.join(' '), maxDiagnosticLineLength);
}
