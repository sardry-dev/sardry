import Cocoa
import FlutterMacOS

@main
class AppDelegate: FlutterAppDelegate {
  private static let lifecycleChannelName = "com.tomadoi.app.sardry/lifecycle"

  /// Dart 側と接続する終了連携チャネル。Dart のハンドラ登録前に終了要求が来ても
  /// 安全に「ハンドラ無し」として扱えるよう、チャネル自体は起動時に作っておく。
  private var lifecycleChannel: FlutterMethodChannel?
  /// `beginShutdown` を Dart へ送信済みか（二重送信を防ぐ）。
  private var shutdownRequested = false
  /// Dart が終了処理を開始した（`setQuitting` を受けた）か。
  private var dartQuitting = false
  /// `.terminateLater` を返して `reply(toApplicationShouldTerminate:)` 待ちか。
  private var terminationPending = false
  /// `reply(toApplicationShouldTerminate:)` を呼び終えたか。
  private var terminationFinished = false
  /// Dart が応答しない場合に強制終了するフォールバック。
  private var terminationWorkItem: DispatchWorkItem?

  override func applicationDidFinishLaunching(_ notification: Notification) {
    // FlutterAppDelegate は applicationDidFinishLaunching を実装していないため
    // super は呼ばない（呼ぶと unrecognized selector でクラッシュする）。

    guard
      let controller = mainFlutterWindow?.contentViewController as? FlutterViewController
    else {
      NSLog("Sardry: FlutterViewController が見つからないため終了連携を無効にします")
      return
    }

    let channel = FlutterMethodChannel(
      name: AppDelegate.lifecycleChannelName,
      binaryMessenger: controller.engine.binaryMessenger)
    channel.setMethodCallHandler { [weak self] call, result in
      switch call.method {
      case "setQuitting":
        // Dart 側で終了処理が始まった。以後の終了要求は reply まで待つ。
        self?.dartQuitting = true
        result(nil)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
    lifecycleChannel = channel
  }

  override func applicationShouldTerminateAfterLastWindowClosed(
    _ sender: NSApplication
  ) -> Bool {
    return true
  }

  override func applicationShouldTerminate(
    _ sender: NSApplication
  ) -> NSApplication.TerminateReply {
    if terminationFinished { return .terminateNow }
    guard let channel = lifecycleChannel else { return .terminateNow }

    // Dart 側の終了処理（通話退出・PTT/通知停止・DB クローズ）が終わるまでは
    // .terminateNow を返さない。トレイの「終了」後に ⌘Q を押しても、
    // クリーンアップを飛ばして強制終了しないようにする。
    if !terminationPending {
      terminationPending = true
      scheduleTerminationTimeout()
    }

    if !dartQuitting && !shutdownRequested {
      shutdownRequested = true
      channel.invokeMethod("beginShutdown", arguments: nil) { [weak self] result in
        // 正常時は Dart のハンドラが null を返し、その後 Dart が exit(0) する。
        // ハンドラが無い場合や例外時だけ非 nil が返るので、待たずに終了する。
        if result != nil { self?.finishTermination() }
      }
    }
    return .terminateLater
  }

  override func applicationShouldHandleReopen(
    _ sender: NSApplication, hasVisibleWindows flag: Bool
  ) -> Bool {
    // 終了待ちの間に Dock から再活性化されても、終了処理を妨げない。
    if dartQuitting || shutdownRequested || terminationPending { return false }
    NSApp.activate(ignoringOtherApps: true)
    for window in sender.windows { window.makeKeyAndOrderFront(nil) }
    return true
  }

  override func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool {
    return true
  }

  /// `.terminateLater` の待機中に Dart が固まっても終了できるよう、
  /// 12 秒後に reply する。Timer の default run loop mode ではなく main queue を使う。
  private func scheduleTerminationTimeout() {
    let work = DispatchWorkItem { [weak self] in self?.finishTermination() }
    terminationWorkItem = work
    DispatchQueue.main.asyncAfter(deadline: .now() + 12, execute: work)
  }

  private func finishTermination() {
    guard !terminationFinished else { return }
    terminationFinished = true
    terminationWorkItem?.cancel()
    terminationWorkItem = nil
    if terminationPending {
      NSApp.reply(toApplicationShouldTerminate: true)
    }
  }
}
