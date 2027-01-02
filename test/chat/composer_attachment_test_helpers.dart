// Composer 添付テスト用の共通モック・ヘルパー。

import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';
import 'package:mocktail/mocktail.dart';
// ignore: depend_on_referenced_packages
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:sardry/app/app.dart';
import 'package:sardry/app/theme.dart';
import 'package:sardry/features/chat/composer.dart';
import 'package:sardry/l10n/generated/app_localizations.dart';

final _fixtureBytesCache = <String, Uint8List>{};

/// アプリ側のテスト用フィクスチャを読み込む。
Uint8List fixtureBytes(String name) {
  final path = 'test/chat/fixtures/$name';
  final cached = _fixtureBytesCache[path] ??= File(path).readAsBytesSync();
  return Uint8List.fromList(cached);
}

/// Isolate を使う前処理が完了するまで実時間を進めながら pump する。
Future<void> waitForPump(
  WidgetTester tester,
  bool Function() condition, {
  String? reason,
}) async {
  final sw = Stopwatch()..start();
  while (sw.elapsed < const Duration(seconds: 10)) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 5)),
    );
    await tester.pump();
    if (condition()) return;
  }
  fail('timed out waiting for ${reason ?? 'condition'}');
}

class MockRoom extends Mock implements Room {}

class MockClient extends Mock implements Client {}

class MockEvent extends Mock implements Event {}

class MockUser extends Mock implements User {}

class FakeMatrixFile extends Fake implements MatrixFile {}

class FakeMatrixLocalizations extends Fake implements MatrixLocalizations {}

final class FakePlatformFile extends PlatformFile {
  FakePlatformFile({required this.name, this.bytes, this.readError});

  @override
  final String name;
  final Uint8List? bytes;
  final Object? readError;

  @override
  Uri get uri => Uri.file('/tmp/$name');

  @override
  Never get xFile => throw UnimplementedError();

  @override
  int? lengthSync() => bytes?.length;

  @override
  Future<int?> length() async => bytes?.length;

  @override
  Future<Uint8List> readAsBytes() async {
    if (readError != null) throw readError!;
    return bytes!;
  }

  @override
  Stream<Uint8List> readAsByteStream() async* {
    yield await readAsBytes();
  }
}

class FakeFilePicker extends Fake
    with MockPlatformInterfaceMixin
    implements FilePickerPlatform {
  List<PlatformFile> nextFiles = const [];
  Object? pickError;
  final List<FileType> pickedTypes = [];
  final List<String?> pickedDialogTitles = [];
  Completer<List<PlatformFile>>? pendingPick;

  int get pickCount => pickedTypes.length;

  @override
  Future<List<PlatformFile>> pickFiles({
    String? dialogTitle,
    String? initialDirectory,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
    Function(FilePickerStatus)? onFileLoading,
    int compressionQuality = 0,
    AndroidOptions androidOptions = const AndroidOptions(),
    DarwinOptions darwinOptions = const DarwinOptions(),
    WindowsOptions windowsOptions = const WindowsOptions(),
    LinuxOptions linuxOptions = const LinuxOptions(),
    WebOptions webOptions = const WebOptions(),
  }) async {
    pickedTypes.add(type);
    pickedDialogTitles.add(dialogTitle);
    final pending = pendingPick;
    if (pending != null) return pending.future;
    if (pickError != null) throw pickError!;
    return nextFiles;
  }
}

/// Composer テスト用のモック Room / Client と FakeFilePicker を管理する。
class ComposerTestHarness {
  ComposerTestHarness() {
    configureMockRoom(room, client);
    originalPicker = FilePickerPlatform.instance;
    FilePickerPlatform.instance = fakePicker;
  }

  final MockRoom room = MockRoom();
  final MockClient client = MockClient();
  final FakeFilePicker fakePicker = FakeFilePicker();
  late final FilePickerPlatform originalPicker;

  void restore() {
    FilePickerPlatform.instance = originalPicker;
  }
}

void registerComposerTestFallbacks() {
  registerFallbackValue(FakeMatrixFile());
  registerFallbackValue(FakeMatrixLocalizations());
}

void configureMockRoom(MockRoom room, MockClient client) {
  when(() => room.id).thenReturn(const RoomId('!room:example.org'));
  when(() => room.client).thenReturn(client);
  when(() => room.canSendDefaultMessages).thenReturn(true);
  when(() => room.encrypted).thenReturn(false);
  when(() => room.isDirectChat).thenReturn(false);
  when(() => room.isSpace).thenReturn(false);
  when(() => room.roomAccountData).thenReturn(const {});
  when(() => room.getLocalizedDisplayname()).thenReturn('general');
  when(() => room.getParticipants(any())).thenReturn([]);
  when(() => room.requestParticipants(any(), any()))
      .thenAnswer((_) async => []);
  when(
    () => room.canSendNotification(
      any(),
      notificationType: any(named: 'notificationType'),
    ),
  ).thenReturn(false);
  when(() => client.userID).thenReturn(const UserId('@me:example.org'));
  when(() => client.encryptionEnabled).thenReturn(true);
  when(() => client.rooms).thenReturn(const []);
}

MockRoom createMockRoom({
  required MockClient client,
  required String id,
  String displayName = 'general',
}) {
  final room = MockRoom();
  configureMockRoom(room, client);
  when(() => room.id).thenReturn(RoomId(id));
  when(() => room.getLocalizedDisplayname()).thenReturn(displayName);
  return room;
}

Widget buildComposerApp(
  ProviderContainer container,
  MockRoom room, {
  Key? composerKey,
  AppPalette? palette,
}) {
  return UncontrolledProviderScope(
    container: container,
    child: MaterialApp(
      theme: palette != null ? buildAppTheme(palette) : null,
      scaffoldMessengerKey: rootMessengerKey,
      locale: const Locale('ja'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: Composer(key: composerKey, room: room),
      ),
    ),
  );
}
