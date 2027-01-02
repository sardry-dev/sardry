package com.tomadoi.app.sardry.background

import android.content.Context
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.util.Log
import io.flutter.plugin.common.MethodChannel
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.suspendCancellableCoroutine
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withContext
import kotlinx.coroutines.withTimeoutOrNull
import kotlin.coroutines.resume

/**
 * 同一プロセス内のバックグラウンド同期の排他と実行経路の切り替えを管理する。
 *
 * 1. 前面・通話中: スキップ
 * 2. メインエンジン生存中: MethodChannel で 1 回 sync を依頼
 * 3. コールドスタート: headless FlutterEngine を起動して 1 回 sync
 */
object BackgroundSyncCoordinator {
    private const val TAG = "SardryBgSync"
    private const val TIMEOUT_MARGIN_MS = 10_000L

    private val syncMutex = Mutex()
    private val headlessRunner = HeadlessSyncRunner()

    @Volatile
    var isForeground: Boolean = false

    @Volatile
    var isInCall: Boolean = false

    @Volatile
    private var mainChannel: MethodChannel? = null

    @Volatile
    private var mainChannelReady: Boolean = false

    @Volatile
    private var activeMainAbort: (() -> Unit)? = null

    fun attachMainChannel(channel: MethodChannel) {
        mainChannel = channel
        mainChannelReady = false
        headlessRunner.clearAbortRequest()
    }

    fun detachMainChannel(channel: MethodChannel) {
        if (mainChannel === channel) {
            mainChannel = null
            mainChannelReady = false
            val abort = activeMainAbort
            if (abort != null) {
                activeMainAbort = null
                abort()
                postMainAbort(channel)
            }
        }
    }

    /** メイン Dart の MethodChannel ハンドラ登録完了を記録する。 */
    fun markMainChannelReady() {
        if (mainChannel != null) mainChannelReady = true
    }

    /**
     * メイン Dart が DB を開く前に呼ぶ。実行中の headless 巡回へ中断を通知し、
     * DB クローズ＋エンジン破棄完了（またはタイムアウト）まで待つ。
     */
    suspend fun waitForIdleBeforeMainDbOpen(timeoutMs: Long): Boolean {
        headlessRunner.requestAbort()
        val timeout = timeoutMs.coerceAtLeast(0L)
        val idle = withTimeoutOrNull(timeout) {
            syncMutex.withLock { }
            true
        } ?: false
        if (idle) headlessRunner.clearAbortRequest()
        return idle
    }

    suspend fun executeWorkerSync(
        appContext: Context,
        timeoutMs: Long,
        isCancelled: () -> Boolean,
    ): Map<String, Any?> = syncMutex.withLock {
        val route: String
        val result: Map<String, Any?>
        val channel = mainChannel
        when {
            isForeground || isInCall -> {
                route = "skipped"
                result = backgroundSyncResultMap("skipped", 0L, "foreground or in call")
            }
            channel != null && !mainChannelReady -> {
                // メインエンジンは起動済みだが Dart のハンドラ準備前。
                // headless で DB を開くと競合するため、この巡回はスキップする。
                route = "skipped"
                result = backgroundSyncResultMap("skipped", 0L, "main engine not ready")
            }
            channel != null -> {
                route = "main"
                val reauthNotified = BackgroundFetchStore(appContext).reauthNotified
                result = runMainEngineSync(
                    channel,
                    timeoutMs,
                    reauthNotified,
                    isCancelled,
                )
            }
            else -> {
                route = "headless"
                result = headlessRunner.run(appContext, timeoutMs, isCancelled)
            }
        }
        val mutable = result.toMutableMap()
        mutable["route"] = route
        mutable
    }

    private suspend fun runMainEngineSync(
        channel: MethodChannel,
        timeoutMs: Long,
        reauthNotified: Boolean,
        isCancelled: () -> Boolean,
    ): Map<String, Any?> {
        val start = SystemClock.elapsedRealtime()
        if (isCancelled()) {
            return backgroundSyncResultMap("aborted", 0L, "worker cancelled")
        }
        return try {
            withTimeoutOrNull(timeoutMs + TIMEOUT_MARGIN_MS) {
                withContext(Dispatchers.Main) {
                    suspendCancellableCoroutine<Map<String, Any?>> { cont ->
                        fun complete(result: Map<String, Any?>) {
                            activeMainAbort = null
                            if (cont.isActive) cont.resume(result)
                        }
                        activeMainAbort = {
                            complete(
                                backgroundSyncResultMap(
                                    "aborted",
                                    SystemClock.elapsedRealtime() - start,
                                    "main activity destroyed",
                                ),
                            )
                        }
                        cont.invokeOnCancellation {
                            activeMainAbort = null
                            postMainAbort(channel)
                        }
                        try {
                            channel.invokeMethod(
                                "runBackgroundSync",
                                mapOf(
                                    "timeoutMs" to timeoutMs.toInt(),
                                    "reauthNotified" to reauthNotified,
                                ),
                                object : MethodChannel.Result {
                                    override fun success(result: Any?) {
                                        complete(
                                            normalizeBackgroundSyncResult(result),
                                        )
                                    }

                                    override fun error(
                                        errorCode: String,
                                        errorMessage: String?,
                                        errorDetails: Any?,
                                    ) {
                                        complete(
                                            backgroundSyncResultMap(
                                                "error",
                                                SystemClock.elapsedRealtime() - start,
                                                "$errorCode: $errorMessage",
                                            ),
                                        )
                                    }

                                    override fun notImplemented() {
                                        complete(
                                            backgroundSyncResultMap(
                                                "error",
                                                SystemClock.elapsedRealtime() - start,
                                                "notImplemented",
                                            ),
                                        )
                                    }
                                },
                            )
                        } catch (e: Exception) {
                            Log.w(TAG, "runBackgroundSync invoke failed", e)
                            complete(
                                backgroundSyncResultMap(
                                    "error",
                                    SystemClock.elapsedRealtime() - start,
                                    "invoke failed: ${e.message}",
                                ),
                            )
                        }
                    }
                }
            } ?: backgroundSyncResultMap(
                "error",
                SystemClock.elapsedRealtime() - start,
                "main engine sync timed out",
            )
        } catch (e: CancellationException) {
            postMainAbort(channel)
            throw e
        }
    }

    private fun postMainAbort(channel: MethodChannel) {
        Handler(Looper.getMainLooper()).post {
            try {
                channel.invokeMethod("abortBackgroundSync", null)
            } catch (e: Exception) {
                Log.w(TAG, "abortBackgroundSync invoke failed", e)
            }
        }
    }
}
