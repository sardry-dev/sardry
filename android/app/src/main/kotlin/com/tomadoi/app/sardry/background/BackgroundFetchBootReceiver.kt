package com.tomadoi.app.sardry.background

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.UserManager
import android.util.Log

/** 再起動・アプリ更新後に巡回アラームを再登録する。 */
class BackgroundFetchBootReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent?) {
        val action = intent?.action ?: return
        if (action != Intent.ACTION_BOOT_COMPLETED &&
            action != Intent.ACTION_MY_PACKAGE_REPLACED
        ) {
            return
        }
        // Direct Boot（ロック解除前）では Keystore / DB が使えないため巡回しない。
        val userManager = context.getSystemService(Context.USER_SERVICE) as? UserManager
        if (userManager != null && !userManager.isUserUnlocked) return
        val store = BackgroundFetchStore(context)
        if (store.canSchedule()) {
            BackgroundFetchAlarmScheduler.scheduleNext(context)
            Log.i(TAG, "background fetch alarm rescheduled after $action")
        }
    }

    companion object {
        private const val TAG = "SardryBgFetch"
    }
}
