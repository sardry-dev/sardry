// 画面の選択状態（どのスペース・ルーム・スレッドを開いているか）。
//
// Discord 風シェルは常に 1 画面なので、ルーターではなくこの状態で表示を切り替える。

import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/logging.dart';
import 'theme.dart';

part 'navigation.freezed.dart';

/// ボイス通話チャットサイドペインの幅を許容範囲（280〜520px）かつ
/// 利用可能な最大幅にクランプする。
double clampVoiceChatPaneWidth(double width, {double? maxAvailable}) {
  final rawMax = maxAvailable == null
      ? MvSize.voiceChatPaneMax
      : math.min(MvSize.voiceChatPaneMax, maxAvailable);
  final upper = math.max(MvSize.voiceChatPaneMin, rawMax);
  if (width.isNaN) {
    return MvSize.voiceChatPane.clamp(MvSize.voiceChatPaneMin, upper);
  }
  return width.clamp(MvSize.voiceChatPaneMin, upper).toDouble();
}

/// スレッドパネルの幅を許容範囲（280〜640px）かつ利用可能な最大幅にクランプする。
double clampThreadPaneWidth(double width, {double? maxAvailable}) {
  final rawMax = (maxAvailable == null || maxAvailable.isNaN)
      ? MvSize.threadPaneMax
      : math.min(MvSize.threadPaneMax, maxAvailable);
  final upper = math.max(MvSize.threadPaneMin, rawMax);
  if (width.isNaN) {
    return MvSize.threadPane.clamp(MvSize.threadPaneMin, upper).toDouble();
  }
  return width.clamp(MvSize.threadPaneMin, upper).toDouble();
}

enum RightPanel { members, thread }

/// メイン領域に何を出すか。
enum MainView {
  /// テキストチャット。
  chat,

  /// ボイスルームの参加者グリッド。
  voice,
}

/// 次回起動時に復元する「前回開いていた場所」。
///
/// [NavState] のうち表示に必要な最小限だけを持つ（スレッドや右パネルは復元しない）。
@freezed
class NavLocation with _$NavLocation {
  const NavLocation({this.spaceId, this.roomId, this.mainView = MainView.chat});

  /// 選択中のスペース。null はホーム（DM とスペース外のルーム）。
  final String? spaceId;
  final String? roomId;
  final MainView mainView;

  /// スペースもルームも選んでいない（復元する意味がない）状態か。
  bool get isEmpty => spaceId == null && roomId == null;

  Map<String, Object?> toJson() => {
    'spaceId': spaceId,
    'roomId': roomId,
    'mainView': mainView.name,
  };

  /// 型が想定と違う値は無視して既定値にフォールバックする。
  factory NavLocation.fromJson(Map<String, Object?> json) => NavLocation(
    spaceId: _readId(json['spaceId']),
    roomId: _readId(json['roomId']),
    mainView: _readMainView(json['mainView']),
  );

  static String? _readId(Object? value) {
    if (value is! String || value.isEmpty) return null;
    return value;
  }

  static MainView _readMainView(Object? value) {
    if (value is! String) return MainView.chat;
    for (final view in MainView.values) {
      if (view.name == value) return view;
    }
    return MainView.chat;
  }
}

@Freezed(makeCollectionsUnmodifiable: false)
class NavState with _$NavState {
  const NavState({
    this.spaceId,
    this.roomId,
    this.mainView = MainView.chat,
    this.threadRootId,
    this.rightPanel = RightPanel.members,
    this.showRightPanel = true,
    this.showVoiceChatPane = false,
    this.voiceChatPaneWidth = MvSize.voiceChatPane,
    this.threadPaneWidth = MvSize.threadPane,
    this.showThreadList = false,
    this.lastRoomBySpace = const {},
    this.lastViewBySpace = const {},
  });

  /// 選択中のスペース。null はホーム（DM とスペース外のルーム）。
  final String? spaceId;
  final String? roomId;
  final MainView mainView;
  final String? threadRootId;
  final RightPanel rightPanel;
  final bool showRightPanel;

  /// ボイス通話画面（デスクトップ）で右側にチャットサイドペインを表示しているか。
  final bool showVoiceChatPane;

  /// ボイス通話チャットサイドペインの幅（ドラッグで調整可能）。
  final double voiceChatPaneWidth;

  /// スレッドパネルの幅（ドラッグで調整可能）。
  final double threadPaneWidth;

  /// メイン領域にスレッド一覧を表示しているか。
  final bool showThreadList;

  /// スペースごとに最後に開いていたルーム（スペースを切り替えたときに復元する）。
  final Map<String, String> lastRoomBySpace;

  /// スペースごとに最後に開いていたメインビュー（ボイスルーム復帰時に復元する）。
  final Map<String, MainView> lastViewBySpace;

  static const homeKey = '__home__';

  /// 保存用の「前回開いていた場所」を取り出す。
  NavLocation get location =>
      NavLocation(spaceId: spaceId, roomId: roomId, mainView: mainView);

  /// メンバー一覧（右カラム）が実際に表示されるか。
  ///
  /// ボイス画面でチャットサイドペインが開いている間は、同じ右側を使うため
  /// ペインを優先してメンバー一覧は隠す。
  bool get isMembersPanelVisible =>
      showRightPanel &&
      rightPanel == RightPanel.members &&
      !(mainView == MainView.voice && showVoiceChatPane);

  /// ボイス画面のチャットサイドペインが実際に表示されるか。
  bool get isVoiceChatPaneVisible =>
      mainView == MainView.voice && showVoiceChatPane;

  /// 保存されていた場所から状態を作る。
  ///
  /// 現在のスペースの「最後に開いていたルーム / ビュー」もシードしておき、
  /// ほかのスペースへ移動して戻ったときにも同じルームが開くようにする。
  factory NavState.fromLocation(NavLocation location) {
    final key = location.spaceId ?? homeKey;
    final roomId = location.roomId;
    return NavState(
      spaceId: location.spaceId,
      roomId: roomId,
      mainView: location.mainView,
      lastRoomBySpace: roomId == null ? const {} : {key: roomId},
      lastViewBySpace: {key: location.mainView},
    );
  }
}

/// [NavLocation] を shared_preferences に保存する。
///
/// 書き込みは [Future] を直列化して、順序が入れ替わらないようにする。
class NavLocationStore {
  static const _key = 'nav_location.v1';

  Future<void> _tail = Future<void>.value();

  /// 保留中の書き込みが終わるまで待つ（テスト用）。
  @visibleForTesting
  Future<void> get idle => _tail;

  Future<NavLocation?> load() async {
    final String? raw;
    try {
      final prefs = await SharedPreferences.getInstance();
      raw = prefs.getString(_key);
    } catch (e, s) {
      log('navigation').warning('保存された画面位置を読み込めません', e, s);
      return null;
    }
    if (raw == null) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) {
        log('navigation').warning('保存された画面位置が JSON オブジェクトではないため無視します');
        return null;
      }
      return NavLocation.fromJson(decoded.cast<String, Object?>());
    } catch (e, s) {
      log('navigation').warning('保存された画面位置の JSON が壊れているため無視します', e, s);
      return null;
    }
  }

  Future<void> save(NavLocation location) => _enqueue(() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_key, jsonEncode(location.toJson()));
    } catch (e, s) {
      log('navigation').warning('画面位置を保存できません', e, s);
    }
  });

  Future<void> clear() => _enqueue(() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_key);
    } catch (e, s) {
      log('navigation').warning('保存した画面位置を消せません', e, s);
    }
  });

  Future<void> _enqueue(Future<void> Function() write) {
    final next = _tail.then((_) => write());
    // 1 回の失敗で後続の書き込みが止まらないようにする。
    _tail = next.catchError((Object e, StackTrace s) {
      log('navigation').warning('画面位置の保存待ち行列でエラーが発生しました', e, s);
    });
    return next;
  }
}

class NavController extends Notifier<NavState> {
  /// ログアウト直後の空状態を保存しないためのフラグ。
  /// 次のユーザー操作（スペース / ルームの選択）で再び有効になる。
  bool _saveEnabled = true;

  /// 起動後の復元が完了する前に、ユーザー操作などで画面が動いたか。
  bool _hasNavigated = false;

  @override
  NavState build() {
    // 画面位置が変わったら次回起動用に保存する（初回ビルドでは保存しない）。
    listenSelf((previous, next) {
      if (previous == null) return;
      final location = next.location;
      if (!_saveEnabled) {
        // ログアウトで初期化しただけの空状態は保存しない。
        if (location.isEmpty) return;
        _saveEnabled = true;
      }
      if (previous.location == location) return;
      // 画面位置が変わったら、起動時の復元では上書きしない。
      _hasNavigated = true;
      unawaited(ref.read(navLocationStoreProvider).save(location));
    });
    return const NavState();
  }

  /// 起動時に保存されていた画面位置を復元する。
  ///
  /// ユーザーが先に画面を動かしていた場合（通知からルームを開いた場合を含む）は
  /// 上書きしない。復元したときは true を返す。
  bool restore(NavLocation location) {
    if (_hasNavigated || location.isEmpty) return false;
    _hasNavigated = true;
    state = NavState.fromLocation(location);
    return true;
  }

  /// ログアウト / アカウント切り替え時に画面位置を初期化する。
  ///
  /// `invalidate` を使うと再ビルドで空の状態が保存キューに積まれ、
  /// 直後の [NavLocationStore.clear] を上書きするおそれがあるため、
  /// 状態だけを戻して空状態の保存を抑止する。
  void resetForLogout() {
    _saveEnabled = false;
    // 起動時の復元が遅れて完了しても、ログアウト後の画面を上書きしない。
    _hasNavigated = true;
    state = const NavState();
  }

  void selectSpace(String? spaceId) {
    final key = spaceId ?? NavState.homeKey;
    final last = state.lastRoomBySpace[key];
    final lastView = last == null
        ? MainView.chat
        : (state.lastViewBySpace[key] ?? MainView.chat);
    state = NavState(
      spaceId: spaceId,
      roomId: last,
      mainView: lastView,
      rightPanel: RightPanel.members,
      showRightPanel: state.showRightPanel,
      // チャットサイドペインはボイス画面専用なので、テキストチャットの
      // スペースへ移った時点で状態を捨てる（表示とボタンの食い違いを防ぐ）。
      showVoiceChatPane:
          lastView == MainView.voice && state.mainView == MainView.voice
          ? state.showVoiceChatPane
          : false,
      voiceChatPaneWidth: state.voiceChatPaneWidth,
      threadPaneWidth: state.threadPaneWidth,
      showThreadList: false,
      lastRoomBySpace: state.lastRoomBySpace,
      lastViewBySpace: state.lastViewBySpace,
    );
  }

  void openRoom(
    String roomId, {
    MainView view = MainView.chat,
    String? spaceId,
  }) {
    final space = spaceId ?? state.spaceId;
    final key = space ?? NavState.homeKey;
    state = state.copyWith(
      spaceId: space,
      roomId: roomId,
      mainView: view,
      threadRootId: null,
      rightPanel: RightPanel.members,
      // チャットサイドペインはボイス画面専用。テキストチャットからボイス画面へ
      // 入るときは閉じておき、テキストチャットのメンバー一覧の開閉状態を引き継ぐ。
      showVoiceChatPane:
          view == MainView.voice && state.mainView == MainView.voice
          ? state.showVoiceChatPane
          : false,
      showThreadList: false,
      lastRoomBySpace: {...state.lastRoomBySpace, key: roomId},
      lastViewBySpace: {...state.lastViewBySpace, key: view},
    );
  }

  void setMainView(MainView view) {
    final key = state.spaceId ?? NavState.homeKey;
    final clearThread = view == MainView.voice && !state.showVoiceChatPane;
    state = state.copyWith(
      mainView: view,
      threadRootId: clearThread ? null : state.threadRootId,
      rightPanel: view == MainView.voice && !state.showVoiceChatPane
          ? RightPanel.members
          : state.rightPanel,
      // テキストチャットへ移るとチャットサイドペインは閉じる。ボイス画面へ
      // 入るときも、チャットのメンバー一覧の開閉状態を引き継ぐため閉じる。
      showVoiceChatPane:
          view == MainView.voice && state.mainView == MainView.voice
          ? state.showVoiceChatPane
          : false,
      showThreadList: view == MainView.voice ? false : state.showThreadList,
      lastViewBySpace: state.roomId == null
          ? state.lastViewBySpace
          : {...state.lastViewBySpace, key: view},
    );
  }

  void toggleThreadList() =>
      state = state.copyWith(showThreadList: !state.showThreadList);

  void setThreadList(bool show) => state = state.copyWith(showThreadList: show);

  void openThread(String rootEventId) => state = state.copyWith(
    threadRootId: rootEventId,
    rightPanel: RightPanel.thread,
    // ボイス画面ではスレッドはチャットサイドペインに表示され、右カラムより
    // 優先される。右カラムの開閉設定自体は変更しない。
    showRightPanel: state.mainView == MainView.voice
        ? state.showRightPanel
        : true,
    showVoiceChatPane: state.mainView == MainView.voice
        ? true
        : state.showVoiceChatPane,
  );

  void closeThread() => state = state.copyWith(
    threadRootId: null,
    rightPanel: RightPanel.members,
  );

  void setRightPanel(RightPanel panel) {
    // スレッドのルートが無い状態でスレッドパネルを開こうとしても意味がないため、
    // メンバー一覧として扱う。
    final next = panel == RightPanel.thread && state.threadRootId == null
        ? RightPanel.members
        : panel;
    // ボイス画面でメンバー一覧（右カラム）を開くときは、排他のチャット
    // サイドペインを閉じる。
    final hideVoiceChat =
        next == RightPanel.members && state.mainView == MainView.voice;
    state = state.copyWith(
      rightPanel: next,
      showRightPanel: true,
      threadRootId: next == RightPanel.members ? null : state.threadRootId,
      showVoiceChatPane: hideVoiceChat ? false : state.showVoiceChatPane,
    );
  }

  void toggleRightPanel() {
    final nextShow = !state.showRightPanel;
    // ボイス画面で右カラムを開くときは、同じ右側を使うチャットサイドペインを
    // 閉じる（MembersToggle からは非表示のときだけ呼ばれる）。
    final hideVoiceChat = nextShow && state.mainView == MainView.voice;
    state = state.copyWith(
      showRightPanel: nextShow,
      showVoiceChatPane: hideVoiceChat ? false : state.showVoiceChatPane,
    );
  }

  void toggleVoiceChatPane() {
    final nextShow = !state.showVoiceChatPane;
    // showRightPanel は変更しない。ボイス画面ではペイン表示中だけメンバー一覧が
    // 隠れ、ペインを閉じれば元の開閉設定どおりに戻る。
    state = state.copyWith(
      showVoiceChatPane: nextShow,
      threadRootId: !nextShow ? null : state.threadRootId,
      rightPanel: !nextShow ? RightPanel.members : state.rightPanel,
    );
  }

  void setVoiceChatPane(bool show) {
    // showRightPanel は変更しない。ボイス画面ではペイン表示中だけメンバー一覧が
    // 隠れ、ペインを閉じれば元の開閉設定どおりに戻る。
    state = state.copyWith(
      showVoiceChatPane: show,
      threadRootId: !show ? null : state.threadRootId,
      rightPanel: !show ? RightPanel.members : state.rightPanel,
    );
  }

  void setVoiceChatPaneWidth(double width) => state = state.copyWith(
    voiceChatPaneWidth: clampVoiceChatPaneWidth(width),
  );

  void setThreadPaneWidth(double width) =>
      state = state.copyWith(threadPaneWidth: clampThreadPaneWidth(width));

  /// ルームから退出したときに、そのルームを指す履歴と現在の選択を整理する。
  ///
  /// 現在開いているルームなら選択を外してテキストチャットへ戻す。
  /// 別のルームを開いている場合は現在の画面を維持し、履歴だけを更新する。
  void onRoomLeft(String roomId) {
    final removedKeys = <String>{
      for (final entry in state.lastRoomBySpace.entries)
        if (entry.value == roomId) entry.key,
    };
    final lastRoomBySpace = {
      for (final entry in state.lastRoomBySpace.entries)
        if (!removedKeys.contains(entry.key)) entry.key: entry.value,
    };
    final lastViewBySpace = {
      for (final entry in state.lastViewBySpace.entries)
        if (!removedKeys.contains(entry.key)) entry.key: entry.value,
    };
    if (state.roomId == roomId) {
      state = state.copyWith(
        roomId: null,
        mainView: MainView.chat,
        threadRootId: null,
        rightPanel: RightPanel.members,
        showVoiceChatPane: false,
        showThreadList: false,
        lastRoomBySpace: lastRoomBySpace,
        lastViewBySpace: lastViewBySpace,
      );
    } else {
      state = state.copyWith(
        lastRoomBySpace: lastRoomBySpace,
        lastViewBySpace: lastViewBySpace,
      );
    }
  }

  /// ルームから退出した・ルームが消えたときに選択を外す。
  void clearRoom() => state = state.copyWith(
    roomId: null,
    threadRootId: null,
    rightPanel: RightPanel.members,
    // ボイス画面から離れるので、チャットサイドペインの状態も捨てる。
    showVoiceChatPane: false,
    showThreadList: false,
  );
}

/// 画面位置の保存先。NavController とログアウト処理で同じインスタンスを共有する。
final navLocationStoreProvider = Provider<NavLocationStore>(
  (ref) => NavLocationStore(),
);

final navProvider = NotifierProvider<NavController, NavState>(
  NavController.new,
);
