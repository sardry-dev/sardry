// 他端末からのミュート切替を含め、既出 OS 通知を消すべきルームを差分計算する。

import 'package:matrix/matrix.dart';

import '../features/notifications/room_notification_provider.dart';
import '../features/notifications/room_notification_rules.dart';

/// 参加済みの非スペースルームのうち、実効的にミュートされているルーム ID を返す。
Set<String> computeMutedJoinedRoomIds(
  Client client,
  RoomNotificationOverrides overrides,
) {
  final result = <String>{};
  for (final room in client.rooms) {
    if (room.membership != Membership.join || room.isSpace) continue;
    if (resolveRoomNotification(client, room, overrides: overrides).isMuted) {
      result.add(room.id);
    }
  }
  return result;
}

/// 前回のミュート集合と今回のミュート集合から、新たにミュートされたルーム ID を返す。
Set<String> newlyMutedRoomIds(
  Iterable<String> previous,
  Iterable<String> current,
) => current.toSet().difference(previous.toSet());
