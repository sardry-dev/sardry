package com.tomadoi.app.sardry.background

import android.app.AlarmManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.os.SystemClock
import androidx.work.Constraints
import androidx.work.ExistingWorkPolicy
import androidx.work.NetworkType
import androidx.work.OneTimeWorkRequestBuilder
import androidx.work.OutOfQuotaPolicy
import androidx.work.WorkManager

/** 巡回アラームと WorkManager の登録・キャンセルを担当する。 */
object BackgroundFetchAlarmScheduler {
    const val UNIQUE_WORK_NAME = "background_sync"
    const val ALARM_REQUEST_CODE = 4201

    fun scheduleNext(
        context: Context,
        delayMinutes: Int = BackgroundFetchStore(context).intervalMinutes,
    ) {
        val appContext = context.applicationContext
        val store = BackgroundFetchStore(appContext)
        if (!store.canSchedule()) {
            cancelAll(appContext)
            return
        }
        val interval = delayMinutes.coerceIn(
            BackgroundFetchStore.MIN_INTERVAL_MINUTES,
            BackgroundFetchStore.MAX_INTERVAL_MINUTES,
        )
        val triggerAtElapsed = SystemClock.elapsedRealtime() + interval * 60_000L
        val nextWallClockMs = System.currentTimeMillis() + interval * 60_000L
        val alarmManager = appContext.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        alarmManager.setAndAllowWhileIdle(
            AlarmManager.ELAPSED_REALTIME_WAKEUP,
            triggerAtElapsed,
            pendingIntent(appContext, PendingIntent.FLAG_UPDATE_CURRENT),
        )
        store.nextScheduledAtMs = nextWallClockMs
    }

    fun cancelAlarm(context: Context) {
        val appContext = context.applicationContext
        val alarmManager = appContext.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        val pi = PendingIntent.getBroadcast(
            appContext,
            ALARM_REQUEST_CODE,
            alarmIntent(appContext),
            PendingIntent.FLAG_NO_CREATE or PendingIntent.FLAG_IMMUTABLE,
        )
        if (pi != null) {
            alarmManager.cancel(pi)
            pi.cancel()
        }
        BackgroundFetchStore(appContext).nextScheduledAtMs = 0L
    }

    fun cancelPendingWork(context: Context) {
        WorkManager.getInstance(context.applicationContext)
            .cancelUniqueWork(UNIQUE_WORK_NAME)
    }

    fun cancelAll(context: Context) {
        cancelAlarm(context)
        cancelPendingWork(context)
    }

    fun enqueueExpeditedSync(context: Context) {
        val appContext = context.applicationContext
        val constraints = Constraints.Builder()
            .setRequiredNetworkType(NetworkType.CONNECTED)
            .build()
        val request = OneTimeWorkRequestBuilder<BackgroundSyncWorker>()
            .setConstraints(constraints)
            .setExpedited(OutOfQuotaPolicy.RUN_AS_NON_EXPEDITED_WORK_REQUEST)
            .build()
        WorkManager.getInstance(appContext).enqueueUniqueWork(
            UNIQUE_WORK_NAME,
            ExistingWorkPolicy.KEEP,
            request,
        )
    }

    private fun alarmIntent(context: Context): Intent =
        Intent(context, BackgroundFetchReceiver::class.java)
            .setAction("${context.packageName}.action.BACKGROUND_FETCH_ALARM")

    private fun pendingIntent(context: Context, flags: Int): PendingIntent =
        PendingIntent.getBroadcast(
            context,
            ALARM_REQUEST_CODE,
            alarmIntent(context),
            flags or PendingIntent.FLAG_IMMUTABLE,
        )
}
