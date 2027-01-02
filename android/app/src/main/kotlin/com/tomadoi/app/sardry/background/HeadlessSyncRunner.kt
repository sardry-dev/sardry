package com.tomadoi.app.sardry.background

import android.content.Context
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.util.Log
import io.flutter.FlutterInjector
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.dart.DartExecutor
import io.flutter.plugin.common.MethodChannel
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.NonCancellable
import kotlinx.coroutines.withContext
import kotlinx.coroutines.withTimeoutOrNull

/**
 * コールドスタート時に headless FlutterEngine を起動して 1 回 sync する。
 */
internal class HeadlessSyncRunner {
    @Volatile
    private var activeAbort: (() -> Unit)? = null

    @Volatile
    private var abortRequested: Boolean = false

    /** 実行中の headless 巡回へ中断を通知する。 */
    fun requestAbort() {
        abortRequested = true
        activeAbort?.invoke()
    }

    /** 中断要求フラグを戻す。 */
    fun clearAbortRequest() {
        abortRequested = false
    }

    suspend fun run(
        appContext: Context,
        timeoutMs: Long,
        isCancelled: () -> Boolean,
    ): Map<String, Any?> {
        val start = SystemClock.elapsedRealtime()
        val overallDeadline = start + timeoutMs + TIMEOUT_MARGIN_MS
        var engine: FlutterEngine? = null
        var workerChannel: MethodChannel? = null
        val ready = CompletableDeferred<Unit>()
        try {
            if (abortRequested || isCancelled()) {
                return backgroundSyncResultMap(
                    "aborted",
                    0L,
                    "aborted before headless engine start",
                )
            }
            withContext(Dispatchers.Main) {
                val loader = FlutterInjector.instance().flutterLoader()
                if (!loader.initialized()) {
                    loader.startInitialization(appContext)
                }
                loader.ensureInitializationComplete(appContext, null)
                val newEngine = FlutterEngine(appContext)
                engine = newEngine
                val channel = MethodChannel(
                    newEngine.dartExecutor.binaryMessenger,
                    WORKER_CHANNEL_NAME,
                )
                workerChannel = channel
                channel.setMethodCallHandler { call, result ->
                    when (call.method) {
                        "ready" -> {
                            result.success(null)
                            if (!ready.isCompleted) ready.complete(Unit)
                        }
                        else -> result.notImplemented()
                    }
                }
                activeAbort = {
                    Handler(Looper.getMainLooper()).post {
                        try {
                            channel.invokeMethod("abort", null)
                        } catch (e: Exception) {
                            Log.w(TAG, "headless abort invoke failed", e)
                        }
                    }
                }
                if (abortRequested) activeAbort?.invoke()
                newEngine.dartExecutor.executeDartEntrypoint(
                    DartExecutor.DartEntrypoint(
                        loader.findAppBundlePath(),
                        ENTRYPOINT_LIBRARY,
                        ENTRYPOINT_FUNCTION,
                    ),
                )
            }
            if (abortRequested || isCancelled()) {
                postHeadlessAbort(workerChannel)
                return backgroundSyncResultMap(
                    "aborted",
                    SystemClock.elapsedRealtime() - start,
                    "aborted before ready",
                )
            }

            val readyBudget = minOf(
                READY_TIMEOUT_MS,
                (overallDeadline - SystemClock.elapsedRealtime()).coerceAtLeast(1L),
            )
            val readyOk = withTimeoutOrNull(readyBudget) { ready.await() } != null
            if (!readyOk) {
                return backgroundSyncResultMap(
                    "error",
                    SystemClock.elapsedRealtime() - start,
                    "headless engine did not become ready",
                )
            }
            if (abortRequested || isCancelled()) {
                postHeadlessAbort(workerChannel)
                return backgroundSyncResultMap(
                    "aborted",
                    SystemClock.elapsedRealtime() - start,
                    "worker cancelled",
                )
            }

            val store = BackgroundFetchStore(appContext)
            val payload = mapOf(
                "timeoutMs" to timeoutMs.toInt(),
                "reauthNotified" to store.reauthNotified,
            )
            val channel = workerChannel
            if (channel == null) {
                return backgroundSyncResultMap(
                    "error",
                    SystemClock.elapsedRealtime() - start,
                    "worker channel unavailable",
                )
            }
            val syncResult = CompletableDeferred<Map<String, Any?>>()
            withContext(Dispatchers.Main) {
                channel.invokeMethod(
                    "startSync",
                    payload,
                    object : MethodChannel.Result {
                        override fun success(result: Any?) {
                            if (!syncResult.isCompleted) {
                                syncResult.complete(
                                    normalizeBackgroundSyncResult(result),
                                )
                            }
                        }

                        override fun error(
                            errorCode: String,
                            errorMessage: String?,
                            errorDetails: Any?,
                        ) {
                            if (!syncResult.isCompleted) {
                                syncResult.complete(
                                    backgroundSyncResultMap(
                                        "error",
                                        SystemClock.elapsedRealtime() - start,
                                        "$errorCode: $errorMessage",
                                    ),
                                )
                            }
                        }

                        override fun notImplemented() {
                            if (!syncResult.isCompleted) {
                                syncResult.complete(
                                    backgroundSyncResultMap(
                                        "error",
                                        SystemClock.elapsedRealtime() - start,
                                        "notImplemented",
                                    ),
                                )
                            }
                        }
                    },
                )
            }
            val syncBudget = (
                overallDeadline - SystemClock.elapsedRealtime() - GRACE_TIMEOUT_MS
            ).coerceAtLeast(1L)
            val result = try {
                withTimeoutOrNull(syncBudget) { syncResult.await() }
            } catch (e: CancellationException) {
                postHeadlessAbort(channel)
                waitForAbortedResult(syncResult, overallDeadline)
                throw e
            }
            if (result == null) {
                postHeadlessAbort(channel)
                waitForAbortedResult(syncResult, overallDeadline)
                return backgroundSyncResultMap(
                    "error",
                    SystemClock.elapsedRealtime() - start,
                    "headless sync timed out",
                )
            }
            return result
        } finally {
            withContext(NonCancellable + Dispatchers.Main) {
                abortRequested = false
                activeAbort = null
                try {
                    workerChannel?.setMethodCallHandler(null)
                } catch (e: Exception) {
                    Log.w(TAG, "failed to clear worker channel handler", e)
                }
                try {
                    engine?.destroy()
                } catch (e: Exception) {
                    Log.w(TAG, "failed to destroy headless engine", e)
                }
            }
        }
    }

    /**
     * 中断・タイムアウト後に Dart 側の DB クローズ・エンジン破棄完了を
     * 短い猶予付きで待つ。待てなかった場合は finally で強制破棄する。
     */
    private suspend fun waitForAbortedResult(
        syncResult: CompletableDeferred<Map<String, Any?>>,
        overallDeadline: Long,
    ) {
        val grace = minOf(
            GRACE_TIMEOUT_MS,
            (overallDeadline - SystemClock.elapsedRealtime()).coerceAtLeast(0L),
        )
        if (grace <= 0L) return
        withContext(NonCancellable) {
            withTimeoutOrNull(grace) { syncResult.await() }
        }
    }

    private fun postHeadlessAbort(channel: MethodChannel?) {
        if (channel == null) return
        Handler(Looper.getMainLooper()).post {
            try {
                channel.invokeMethod("abort", null)
            } catch (e: Exception) {
                Log.w(TAG, "headless abort invoke failed", e)
            }
        }
    }

    companion object {
        private const val TAG = "SardryBgSync"
        private const val WORKER_CHANNEL_NAME =
            "com.tomadoi.app.sardry/background_sync_worker"
        private const val ENTRYPOINT_LIBRARY =
            "package:sardry/platform/background_sync_entrypoint.dart"
        private const val ENTRYPOINT_FUNCTION = "backgroundSyncMain"
        private const val TIMEOUT_MARGIN_MS = 10_000L
        private const val READY_TIMEOUT_MS = 15_000L
        private const val GRACE_TIMEOUT_MS = 3_000L
    }
}
