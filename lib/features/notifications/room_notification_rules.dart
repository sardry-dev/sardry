// ルーム・スペース単位の通知設定の純粋ロジック（push rules の非破壊パース・パス評価）。

import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:matrix/matrix.dart';

import '../../l10n/generated/app_localizations.dart';
import 'room_notification_provider.dart';

part 'room_notification_rules.freezed.dart';

/// スペース・カテゴリ自身の roomAccountData に保存する通知設定のイベント型。
const kSpaceNotificationAccountDataType =
    'com.tomadoi.app.sardry.space_notification';

/// ルーム単位の通知レベル。
enum RoomNotificationLevel {
  /// すべての新着を未読・通知の対象にする（既定）。
  all,

  /// メンション（ハイライト）時のみ未読・通知の対象にする。
  mentionsOnly,

  /// 未読・通知をすべて抑止する。
  muted;

  String label(AppLocalizations l10n) => switch (this) {
    RoomNotificationLevel.all => l10n.roomNotificationAll,
    RoomNotificationLevel.mentionsOnly => l10n.roomNotificationMentionsOnly,
    RoomNotificationLevel.muted => l10n.roomNotificationMuted,
  };

  String shortLabel(AppLocalizations l10n) => switch (this) {
    RoomNotificationLevel.all => l10n.roomNotificationAllShort,
    RoomNotificationLevel.mentionsOnly => l10n.roomNotificationMentionsShort,
    RoomNotificationLevel.muted => l10n.roomNotificationMuted,
  };

  String description(AppLocalizations l10n) => switch (this) {
    RoomNotificationLevel.all => l10n.roomNotificationAllDesc,
    RoomNotificationLevel.mentionsOnly => l10n.roomNotificationMentionsOnlyDesc,
    RoomNotificationLevel.muted => l10n.roomNotificationMutedDesc,
  };
}

/// ルームに実際に適用される通知状態（個別設定とスペースミュートを合成した結果）。
@freezed
class EffectiveRoomNotification with _$EffectiveRoomNotification {
  const EffectiveRoomNotification({
    this.roomLevel = RoomNotificationLevel.all,
    this.mutedBySpace = false,
    this.mutedSpaceName,
  });

  /// ルーム自身の個別設定。
  final RoomNotificationLevel roomLevel;

  /// 親スペース・カテゴリのミュートにより抑止されているか。
  final bool mutedBySpace;

  /// 抑止しているスペース・カテゴリの表示名。
  final String? mutedSpaceName;

  /// 実際に適用される通知レベル。
  RoomNotificationLevel get effectiveLevel =>
      mutedBySpace ? RoomNotificationLevel.muted : roomLevel;

  /// 実効的にミュートされているか。
  bool get isMuted => effectiveLevel == RoomNotificationLevel.muted;
}

/// アクションが実質空（dont_notify / coalesce のみ）か。元のリストは変更しない。
bool _isSuppressingActions(List<dynamic> actions) =>
    actions.every((a) => a == 'dont_notify' || a == 'coalesce');

/// グローバル push rules からルームの通知レベルを読む。
RoomNotificationLevel readRoomPushRuleLevel(PushRuleSet? rules, String roomId) {
  if (rules == null) return RoomNotificationLevel.all;
  final overrides = rules.override;
  if (overrides != null) {
    for (final rule in overrides) {
      if (rule.enabled &&
          rule.ruleId == roomId &&
          _isSuppressingActions(rule.actions)) {
        return RoomNotificationLevel.muted;
      }
    }
  }
  final rooms = rules.room;
  if (rooms != null) {
    for (final rule in rooms) {
      if (rule.enabled &&
          rule.ruleId == roomId &&
          _isSuppressingActions(rule.actions)) {
        return RoomNotificationLevel.mentionsOnly;
      }
    }
  }
  return RoomNotificationLevel.all;
}

/// スペースの roomAccountData の内容からミュート状態を読む。
bool readSpaceMutedFromContent(Map<String, Object?>? content) =>
    content?['muted'] == true;

/// スペース（または子スペース）がミュートされているか。
bool readSpaceMuted(Room space, {Map<String, bool> overrides = const {}}) {
  final override = overrides[space.id];
  if (override != null) return override;
  return readSpaceMutedFromContent(
    space.roomAccountData[kSpaceNotificationAccountDataType]?.content,
  );
}

/// ルームの通知レベルを読む（楽観的オーバーライドを優先）。
RoomNotificationLevel readRoomLevel(
  Client client,
  String roomId, {
  Map<String, RoomNotificationLevel> overrides = const {},
}) {
  final override = overrides[roomId];
  if (override != null) return override;
  return readRoomPushRuleLevel(client.globalPushRules, roomId);
}

bool _isJoinedSpace(Room room) =>
    room.isSpace && room.membership == Membership.join;

List<String> _childRoomIds(Room space) => [
  for (final child in space.spaceChildren)
    if (child.roomId != null && child.roomId!.isNotEmpty) child.roomId!,
];

/// 参加済みのトップレベルスペース一覧（循環参照でもルートが消えないようにする）。
Iterable<Room> _joinedRootSpaces(Client client) {
  final spaces = client.rooms.where(_isJoinedSpace).toList()
    ..sort((a, b) => a.id.compareTo(b.id));
  final byId = {for (final space in spaces) space.id: space};
  final parents = <String, Set<String>>{};
  for (final space in spaces) {
    for (final childId in _childRoomIds(space)) {
      if (childId == space.id || !byId.containsKey(childId)) continue;
      parents.putIfAbsent(childId, () => <String>{}).add(space.id);
    }
  }
  final roots = <Room>[];
  final reached = <String>{};
  void markReachable(Room start) {
    final stack = <Room>[start];
    while (stack.isNotEmpty) {
      final current = stack.removeLast();
      if (!reached.add(current.id)) continue;
      for (final childId in _childRoomIds(current)) {
        if (childId == current.id) continue;
        final child = byId[childId];
        if (child != null) stack.add(child);
      }
    }
  }

  for (final space in spaces) {
    if ((parents[space.id]?.isEmpty ?? true)) {
      roots.add(space);
      markReachable(space);
    }
  }
  // 相互参照などの循環コンポーネントは親を持たないスペースが 0 件になる。
  // 決定的な順序（ID 順）で先頭をルートとして扱い、配下の評価を保証する。
  for (final space in spaces) {
    if (reached.contains(space.id)) continue;
    roots.add(space);
    markReachable(space);
  }
  return roots;
}

/// [space] から最大 [maxDepth] 階層以内に [roomId] が含まれるか。
bool _isSpaceAncestorOfRoom(
  Client client,
  Room space,
  String roomId, {
  int maxDepth = 2,
}) {
  final visited = <String>{space.id};
  bool visit(Room current, int depth) {
    final children = _childRoomIds(current);
    if (children.contains(roomId)) return true;
    if (depth >= maxDepth) return false;
    for (final childId in children) {
      if (childId == current.id || !visited.add(childId)) continue;
      final child = client.getRoomById(RoomId(childId));
      if (child == null || !_isJoinedSpace(child)) continue;
      if (visit(child, depth + 1)) return true;
    }
    return false;
  }

  return visit(space, 1);
}

/// [spaceId] が何らかの参加済みスペースの子（カテゴリ）か。
bool _hasJoinedParentSpace(Client client, String spaceId) {
  for (final space in client.rooms.where(_isJoinedSpace)) {
    if (space.id == spaceId) continue;
    if (_childRoomIds(space).contains(spaceId)) return true;
  }
  return false;
}

class _SpacePath {
  const _SpacePath(this.root, this.child);

  final Room root;
  final Room? child;
}

List<_SpacePath> _pathsToRoom(Client client, String roomId) {
  final paths = <_SpacePath>[];
  for (final root in _joinedRootSpaces(client)) {
    final visited = <String>{root.id};
    final direct = _childRoomIds(root);
    if (direct.contains(roomId)) {
      paths.add(_SpacePath(root, null));
    }
    for (final childId in direct) {
      if (childId == roomId) continue;
      if (!visited.add(childId)) continue;
      final child = client.getRoomById(RoomId(childId));
      if (child == null || !_isJoinedSpace(child)) continue;
      if (_childRoomIds(child).contains(roomId)) {
        paths.add(_SpacePath(root, child));
      }
    }
  }
  return paths;
}

/// ルームに適用する実効通知状態を解決する。
///
/// [contextSpaceId] / [contextCategoryId] が渡された場合は、その表示コンテキストの
/// スペース・カテゴリがミュートかどうかで判定する。未指定の場合は、参加済みの
/// すべてのスペース経路（最大 2 階層）がミュートされているときに抑止する。
EffectiveRoomNotification resolveRoomNotification(
  Client client,
  Room room, {
  RoomNotificationOverrides overrides = const RoomNotificationOverrides(),
  String? contextSpaceId,
  String? contextCategoryId,
}) {
  final roomLevel = readRoomLevel(
    client,
    room.id,
    overrides: overrides.roomLevels,
  );
  if (room.membership != Membership.join) {
    return EffectiveRoomNotification(roomLevel: roomLevel);
  }

  if (contextCategoryId != null || contextSpaceId != null) {
    final category = contextCategoryId == null
        ? null
        : client.getRoomById(RoomId(contextCategoryId));
    final space = contextSpaceId == null
        ? null
        : client.getRoomById(RoomId(contextSpaceId));
    final categoryValid =
        contextCategoryId == null ||
        (category != null &&
            _isJoinedSpace(category) &&
            _hasJoinedParentSpace(client, category.id) &&
            _isSpaceAncestorOfRoom(client, category, room.id, maxDepth: 1));
    final spaceValid =
        contextSpaceId == null ||
        (space != null &&
            _isJoinedSpace(space) &&
            _isSpaceAncestorOfRoom(client, space, room.id, maxDepth: 2));
    final relationValid =
        contextCategoryId == null ||
        contextSpaceId == null ||
        (category != null &&
            space != null &&
            _childRoomIds(space).contains(category.id));
    if (categoryValid && spaceValid && relationValid) {
      if (category != null &&
          readSpaceMuted(category, overrides: overrides.spaceMuted)) {
        return EffectiveRoomNotification(
          roomLevel: roomLevel,
          mutedBySpace: true,
          mutedSpaceName: category.getLocalizedDisplayname(),
        );
      }
      if (space != null &&
          readSpaceMuted(space, overrides: overrides.spaceMuted)) {
        return EffectiveRoomNotification(
          roomLevel: roomLevel,
          mutedBySpace: true,
          mutedSpaceName: space.getLocalizedDisplayname(),
        );
      }
      return EffectiveRoomNotification(roomLevel: roomLevel);
    }
    // 指定されたコンテキストが実際の祖先でない場合は経路評価へフォールバックする。
  }

  final paths = _pathsToRoom(client, room.id);
  if (paths.isEmpty) {
    return EffectiveRoomNotification(roomLevel: roomLevel);
  }
  String? mutedChildName;
  String? mutedRootName;
  for (final path in paths) {
    final rootMuted = readSpaceMuted(
      path.root,
      overrides: overrides.spaceMuted,
    );
    final child = path.child;
    final childMuted =
        child != null && readSpaceMuted(child, overrides: overrides.spaceMuted);
    if (!rootMuted && !childMuted) {
      return EffectiveRoomNotification(roomLevel: roomLevel);
    }
    if (childMuted) {
      mutedChildName ??= child.getLocalizedDisplayname();
    } else {
      mutedRootName ??= path.root.getLocalizedDisplayname();
    }
  }
  return EffectiveRoomNotification(
    roomLevel: roomLevel,
    mutedBySpace: true,
    mutedSpaceName: mutedChildName ?? mutedRootName,
  );
}

/// スペース（または子スペース）配下の参加済み非スペースルーム ID を集める。
Set<String> collectJoinedRoomIdsUnderSpace(
  Client client,
  String spaceId, {
  int maxDepth = 2,
}) {
  final result = <String>{};
  final visited = <String>{};
  void traverse(Room space, int depth) {
    if (!visited.add(space.id) || depth >= maxDepth) return;
    for (final childId in _childRoomIds(space)) {
      final room = client.getRoomById(RoomId(childId));
      if (room == null || room.membership != Membership.join) continue;
      if (room.isSpace) {
        traverse(room, depth + 1);
      } else {
        result.add(room.id);
      }
    }
  }

  final root = client.getRoomById(RoomId(spaceId));
  if (root != null) traverse(root, 0);
  return result;
}
