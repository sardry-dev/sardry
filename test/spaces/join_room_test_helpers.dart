// ルーム参加テスト用の共通ヘルパー。

import 'package:matrix/matrix.dart';
import 'package:mocktail/mocktail.dart';

class MockClient extends Mock implements Client {}

class MockRoom extends Mock implements Room {}

class FakeDb extends Fake implements DatabaseApi {}

class EmptyToString {
  @override
  String toString() => '';
}

class WhitespaceToString {
  @override
  String toString() => '   \n\t  ';
}

class ControlOnlyToString {
  @override
  String toString() => '\n\r\t\x00\x7f\u0085\u2028\u2029';
}

class ThrowingToString {
  @override
  String toString() => throw StateError('boom');
}

class LongToString {
  @override
  String toString() => 'x' * 5000;
}

/// 正規化されていない生の query を持つ URI（不正な `%` の検証用）。
class RawUri implements Uri {
  RawUri({required this.path, required this.query});

  @override
  final String path;

  @override
  final String query;

  @override
  bool get hasQuery => query.isNotEmpty;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

const testRoomId = '!room:example.org';

/// join として扱う同期イベント。
SyncUpdate joinedSync(String roomId) => SyncUpdate(
  nextBatch: 'x',
  rooms: RoomsUpdate(join: {roomId: JoinedRoomUpdate()}),
);
