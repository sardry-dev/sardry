package com.tomadoi.app.sardry.background

import android.content.Context
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch

/** メインエンジンとバックグラウンド自動取得設定・状態をやり取りするハンドラ。 */
class BackgroundFetchPluginHandler(
    private val context: Context,
) : MethodChannel.MethodCallHandler {
    private val store = BackgroundFetchStore(context)

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "waitForBackgroundSyncIdle" -> {
                val timeoutMs = call.argument<Number>("timeoutMs")?.toLong() ?: 8000L
                CoroutineScope(Dispatchers.Main).launch {
                    val idle = BackgroundSyncCoordinator.waitForIdleBeforeMainDbOpen(timeoutMs)
                    result.success(idle)
                }
            }
            "mainSyncHandlersReady" -> {
                BackgroundSyncCoordinator.markMainChannelReady()
                result.success(null)
            }
            "getStatus" -> result.success(statusSnapshot())
            "setEnabled" -> {
                val enabled = call.argument<Boolean>("enabled") ?: false
                store.enabled = enabled
                if (enabled && store.canSchedule()) {
                    BackgroundFetchAlarmScheduler.scheduleNext(context)
                } else {
                    BackgroundFetchAlarmScheduler.cancelAll(context)
                }
                result.success(statusSnapshot())
            }
            "setIntervalMinutes" -> {
                val minutes = call.argument<Number>("minutes")?.toInt()
                if (minutes == null ||
                    !BackgroundFetchStore.validateIntervalMinutes(minutes)
                ) {
                    result.error(
                        "ArgumentError",
                        "intervalMinutes must be between " +
                            "${BackgroundFetchStore.MIN_INTERVAL_MINUTES} and " +
                            BackgroundFetchStore.MAX_INTERVAL_MINUTES,
                        null,
                    )
                    return
                }
                store.intervalMinutes = minutes
                if (store.enabled && store.canSchedule()) {
                    BackgroundFetchAlarmScheduler.scheduleNext(context)
                }
                result.success(statusSnapshot())
            }
            "syncAppState" -> {
                val loggedIn = call.argument<Boolean>("loggedIn")
                val notificationsEnabled = call.argument<Boolean>("notificationsEnabled")
                val inCall = call.argument<Boolean>("inCall")
                val isForeground = call.argument<Boolean>("isForeground")
                if (loggedIn != null) {
                    store.loggedIn = loggedIn
                    if (loggedIn) store.reauthNotified = false
                }
                if (notificationsEnabled != null) {
                    store.notificationsEnabled = notificationsEnabled
                }
                if (inCall != null) BackgroundSyncCoordinator.isInCall = inCall
                if (isForeground != null) {
                    BackgroundSyncCoordinator.isForeground = isForeground
                }
                when {
                    loggedIn == false -> {
                        BackgroundFetchAlarmScheduler.cancelAll(context)
                        store.clearSessionState()
                    }
                    notificationsEnabled == false -> {
                        BackgroundFetchAlarmScheduler.cancelAll(context)
                    }
                    (loggedIn == true || notificationsEnabled == true) &&
                        store.canSchedule() -> {
                        BackgroundFetchAlarmScheduler.scheduleNext(context)
                    }
                }
                result.success(null)
            }
            "onAppResumed" -> {
                BackgroundSyncCoordinator.isForeground = true
                BackgroundFetchAlarmScheduler.cancelPendingWork(context)
                if (store.canSchedule()) {
                    BackgroundFetchAlarmScheduler.scheduleNext(context)
                }
                result.success(null)
            }
            "onAppPaused" -> {
                val inCall = call.argument<Boolean>("inCall") ?: false
                BackgroundSyncCoordinator.isForeground = false
                BackgroundSyncCoordinator.isInCall = inCall
                if (store.canSchedule()) {
                    BackgroundFetchAlarmScheduler.scheduleNext(context)
                }
                result.success(null)
            }
            "clearForLogout" -> {
                BackgroundFetchAlarmScheduler.cancelAll(context)
                store.clearSessionState()
                result.success(null)
            }
            "openAutoStartSettings" -> result.success(
                BatteryOptimizationHelper.openAutoStartSettings(context),
            )
            "openNotificationSettings" -> result.success(
                BatteryOptimizationHelper.openNotificationSettings(context),
            )
            else -> result.notImplemented()
        }
    }

    private fun statusSnapshot(): Map<String, Any?> = mapOf(
        "enabled" to store.enabled,
        "intervalMinutes" to store.intervalMinutes,
        "nextScheduledAtMs" to store.nextScheduledAtMs,
        "lastSyncAtMs" to store.lastSyncAtMs,
        "consecutiveFailures" to store.consecutiveFailures,
        "loggedIn" to store.loggedIn,
        "notificationsEnabled" to store.notificationsEnabled,
        "notificationsPermissionGranted" to
            BatteryOptimizationHelper.isNotificationPermissionGranted(context),
    )
}
