package com.tomadoi.app.sardry.background

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.util.Log

/** 巡回アラームを受けて次回アラーム登録と WorkManager 投入だけを行う。 */
class BackgroundFetchReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent?) {
        val store = BackgroundFetchStore(context)
        if (!store.canSchedule()) {
            BackgroundFetchAlarmScheduler.cancelAlarm(context)
            return
        }
        // 巡回チェーンが途絶えないよう、先に次回アラームを登録する。
        BackgroundFetchAlarmScheduler.scheduleNext(context)
        BackgroundFetchAlarmScheduler.enqueueExpeditedSync(context)
        Log.i(TAG, "background fetch alarm received; enqueued expedited sync")
    }

    companion object {
        private const val TAG = "SardryBgFetch"
    }
}
