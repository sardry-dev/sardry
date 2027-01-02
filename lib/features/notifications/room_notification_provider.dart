// ルーム・スペース単位の通知設定の楽観的状態管理と同期。

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:matrix/matrix.dart';

import '../../core/client_manager.dart';
import 'room_notification_rules.dart';

part 'room_notification_provider.freezed.dart';

/// ルーム個別設定・スペースミュートの楽観的オーバーライド。
@freezed
class RoomNotificationOverrides with _$RoomNotificationOverrides {
  const RoomNotificationOverrides({
    this.roomLevels = const {},
    this.spaceMuted = const {},
    this.syncRevision = 0,
  });

  /// ルーム ID → 楽観的に反映中の通知レベル。
  final Map<String, RoomNotificationLevel> roomLevels;

  /// スペース・カテゴリ ID → 楽観的に反映中のミュート状態。
  final Map<String, bool> spaceMuted;

  /// /sync で上書き情報を処理するたびに増える世代。
  final int syncRevision;
}

String _roomKey(String roomId) => 'room:$roomId';
String _spaceKey(String spaceId) => 'space:$spaceId';

bool _isNotFound(MatrixException error) =>
    error.errcode == 'M_NOT_FOUND' || error.response?.statusCode == 404;

/// ルーム・スペースの通知設定を管理する Notifier。
class RoomNotificationNotifier extends Notifier<RoomNotificationOverrides> {
  StreamSubscription<SyncUpdate>? _syncSubscription;
  Future<void> _tail = Future<void>.value();
  int _sessionGeneration = 0;
  final Map<String, int> _writeGen = {};
  final Map<String, int> _inFlightCount = {};
  final Set<String> _syncedWhileInFlight = {};

  @override
  RoomNotificationOverrides build() {
    _sessionGeneration++;
    _writeGen.clear();
    _inFlightCount.clear();
    _syncedWhileInFlight.clear();
    final client = ref.watch(clientProvider);
    final subscription = _subscribeToSync(client);
    if (subscription != null) {
      _syncSubscription = subscription;
      ref.onDispose(() {
        if (identical(_syncSubscription, subscription)) {
          _syncSubscription = null;
        }
        unawaited(subscription.cancel());
      });
    }
    return const RoomNotificationOverrides();
  }

  StreamSubscription<SyncUpdate>? _subscribeToSync(Client client) {
    try {
      return client.onSync.stream.listen(
        _onSync,
        onError: (Object _, StackTrace _) {},
      );
    } catch (_) {
      // テスト用モックなどで onSync が提供されない場合でも UI を動かす。
      return null;
    }
  }

  /// ルームの通知レベルを変更する（楽観的更新・直列化・失敗時ロールバック）。
  Future<void> setRoomLevel(String roomId, RoomNotificationLevel next) {
    if (!ref.mounted) return Future<void>.value();
    final client = ref.read(clientProvider);
    final session = _sessionGeneration;
    final key = _roomKey(roomId);
    final gen = (_writeGen[key] ?? 0) + 1;
    _writeGen[key] = gen;
    _inFlightCount[key] = (_inFlightCount[key] ?? 0) + 1;
    _syncedWhileInFlight.remove(key);
    state = state.copyWith(roomLevels: {...state.roomLevels, roomId: next});
    return _enqueue(
      () => _applyRoomLevel(client, roomId, next, session, gen, key),
    );
  }

  /// スペース・カテゴリのミュート状態を変更する。
  Future<void> setSpaceMuted(String spaceId, bool muted) {
    if (!ref.mounted) return Future<void>.value();
    final client = ref.read(clientProvider);
    final session = _sessionGeneration;
    final key = _spaceKey(spaceId);
    final gen = (_writeGen[key] ?? 0) + 1;
    _writeGen[key] = gen;
    _inFlightCount[key] = (_inFlightCount[key] ?? 0) + 1;
    _syncedWhileInFlight.remove(key);
    state = state.copyWith(spaceMuted: {...state.spaceMuted, spaceId: muted});
    return _enqueue(
      () => _applySpaceMuted(client, spaceId, muted, session, gen, key),
    );
  }

  /// ログアウト時に楽観的状態と保留中の書き込みを破棄する。
  void resetForLogout() {
    _sessionGeneration++;
    _writeGen.clear();
    _inFlightCount.clear();
    _syncedWhileInFlight.clear();
    // 旧セッションの in-flight 書き込みが次アカウントの書き込みを待たせないようにする。
    _tail = Future<void>.value();
    if (ref.mounted) state = const RoomNotificationOverrides();
  }

  Future<void> _enqueue(Future<void> Function() action) {
    final result = _tail.then((_) => action());
    _tail = result.catchError((Object _, StackTrace _) {});
    return result;
  }

  bool _isStale(int session, int gen, String key) =>
      session != _sessionGeneration || _writeGen[key] != gen;

  Future<void> _applyRoomLevel(
    Client client,
    String roomId,
    RoomNotificationLevel level,
    int session,
    int gen,
    String key,
  ) async {
    if (_isStale(session, gen, key)) {
      _decrementInFlight(key, session);
      return;
    }
    try {
      switch (level) {
        case RoomNotificationLevel.all:
          await _deletePushRuleIfExists(client, PushRuleKind.override, roomId);
          if (_isStale(session, gen, key)) return;
          await _deletePushRuleIfExists(client, PushRuleKind.room, roomId);
        case RoomNotificationLevel.mentionsOnly:
          await _deletePushRuleIfExists(client, PushRuleKind.override, roomId);
          if (_isStale(session, gen, key)) return;
          await client.setPushRule(PushRuleKind.room, roomId, const []);
        case RoomNotificationLevel.muted:
          await _deletePushRuleIfExists(client, PushRuleKind.room, roomId);
          if (_isStale(session, gen, key)) return;
          await client.setPushRule(
            PushRuleKind.override,
            roomId,
            const [],
            conditions: [
              PushCondition(
                kind: PushRuleConditions.eventMatch.name,
                key: 'room_id',
                pattern: roomId,
              ),
            ],
          );
      }
    } catch (_) {
      _rollbackRoomLevel(roomId, session, gen, key);
      rethrow;
    } finally {
      _decrementInFlight(key, session);
    }
    _removeRoomLevelIfSynced(client, roomId, level, session, gen, key);
  }

  Future<void> _applySpaceMuted(
    Client client,
    String spaceId,
    bool muted,
    int session,
    int gen,
    String key,
  ) async {
    if (_isStale(session, gen, key)) {
      _decrementInFlight(key, session);
      return;
    }
    try {
      final userId = client.userID;
      if (userId == null) {
        throw StateError('ログインしていないためスペースのミュート設定を保存できません');
      }
      await client.setAccountDataPerRoom(
        userId,
        RoomId(spaceId),
        kSpaceNotificationAccountDataType,
        {'muted': muted},
      );
    } catch (_) {
      _rollbackSpaceMuted(spaceId, session, gen, key);
      rethrow;
    } finally {
      _decrementInFlight(key, session);
    }
    _removeSpaceMutedIfSynced(client, spaceId, muted, session, gen, key);
  }

  Future<void> _deletePushRuleIfExists(
    Client client,
    PushRuleKind kind,
    String ruleId,
  ) async {
    try {
      await client.deletePushRule(kind, ruleId);
    } on MatrixException catch (error) {
      if (_isNotFound(error)) return;
      rethrow;
    }
  }

  void _decrementInFlight(String key, int session) {
    if (session != _sessionGeneration) return;
    final current = _inFlightCount[key];
    if (current == null) return;
    if (current <= 1) {
      _inFlightCount.remove(key);
    } else {
      _inFlightCount[key] = current - 1;
    }
  }

  void _rollbackRoomLevel(String roomId, int session, int gen, String key) {
    if (_isStale(session, gen, key)) return;
    if (!ref.mounted || !state.roomLevels.containsKey(roomId)) return;
    final next = Map<String, RoomNotificationLevel>.of(state.roomLevels)
      ..remove(roomId);
    state = state.copyWith(roomLevels: next);
  }

  void _rollbackSpaceMuted(String spaceId, int session, int gen, String key) {
    if (_isStale(session, gen, key)) return;
    if (!ref.mounted || !state.spaceMuted.containsKey(spaceId)) return;
    final next = Map<String, bool>.of(state.spaceMuted)..remove(spaceId);
    state = state.copyWith(spaceMuted: next);
  }

  void _removeRoomLevelIfSynced(
    Client client,
    String roomId,
    RoomNotificationLevel level,
    int session,
    int gen,
    String key,
  ) {
    if (_isStale(session, gen, key)) return;
    if ((_inFlightCount[key] ?? 0) != 0) return;
    _syncedWhileInFlight.remove(key);
    if (!ref.mounted || !state.roomLevels.containsKey(roomId)) return;
    if (readRoomPushRuleLevel(client.globalPushRules, roomId) != level) {
      return;
    }
    final next = Map<String, RoomNotificationLevel>.of(state.roomLevels)
      ..remove(roomId);
    state = state.copyWith(roomLevels: next);
  }

  void _removeSpaceMutedIfSynced(
    Client client,
    String spaceId,
    bool muted,
    int session,
    int gen,
    String key,
  ) {
    if (_isStale(session, gen, key)) return;
    if ((_inFlightCount[key] ?? 0) != 0) return;
    _syncedWhileInFlight.remove(key);
    if (!ref.mounted || !state.spaceMuted.containsKey(spaceId)) return;
    final space = client.getRoomById(RoomId(spaceId));
    final serverMuted =
        space != null &&
        readSpaceMutedFromContent(
          space.roomAccountData[kSpaceNotificationAccountDataType]?.content,
        );
    if (serverMuted != muted) return;
    final next = Map<String, bool>.of(state.spaceMuted)..remove(spaceId);
    state = state.copyWith(spaceMuted: next);
  }

  void _onSync(SyncUpdate update) {
    if (!ref.mounted) return;
    var next = state;
    if (update.accountData?.any((e) => e.type == EventTypes.PushRules) ==
        true) {
      final nextRoomLevels = Map<String, RoomNotificationLevel>.of(
        next.roomLevels,
      );
      for (final roomId in next.roomLevels.keys.toList()) {
        final key = _roomKey(roomId);
        if ((_inFlightCount[key] ?? 0) > 0) {
          _syncedWhileInFlight.add(key);
        } else {
          nextRoomLevels.remove(roomId);
        }
      }
      next = next.copyWith(
        roomLevels: nextRoomLevels,
        syncRevision: next.syncRevision + 1,
      );
    }
    final join = update.rooms?.join;
    if (join != null) {
      var touched = false;
      final nextSpaceMuted = Map<String, bool>.of(next.spaceMuted);
      for (final entry in join.entries) {
        final accountData = entry.value.accountData;
        if (accountData == null) continue;
        final hasSpaceNotification = accountData.any(
          (e) => e.type == kSpaceNotificationAccountDataType,
        );
        if (!hasSpaceNotification) continue;
        touched = true;
        final spaceId = entry.key;
        final key = _spaceKey(spaceId);
        if ((_inFlightCount[key] ?? 0) > 0) {
          _syncedWhileInFlight.add(key);
        } else {
          nextSpaceMuted.remove(spaceId);
        }
      }
      if (touched) {
        next = next.copyWith(
          spaceMuted: nextSpaceMuted,
          syncRevision: next.syncRevision + 1,
        );
      }
    }
    if (!identical(next, state)) state = next;
  }
}

final roomNotificationProvider =
    NotifierProvider<RoomNotificationNotifier, RoomNotificationOverrides>(
      RoomNotificationNotifier.new,
    );
