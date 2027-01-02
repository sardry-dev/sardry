package com.tomadoi.app.sardry.background

import android.content.Context
import android.util.Log

/**
 * バックグラウンド自動取得の設定・状態を保持する Kotlin 専用 SharedPreferences。
 *
 * Dart の SharedPreferences とは共有せず、このファイルが唯一の保存先（SSOT）となる。
 * 壊れた値（型違い・範囲外）が保存されていても既定値へフォールバックする。
 */
class BackgroundFetchStore(context: Context) {
    private val prefs = context.applicationContext.getSharedPreferences(
        PREFS_NAME,
        Context.MODE_PRIVATE,
    )

    private fun getBoolean(key: String, default: Boolean): Boolean = try {
        prefs.getBoolean(key, default)
    } catch (e: Exception) {
        Log.w(TAG, "invalid boolean preference $key", e)
        default
    }

    private fun getInt(key: String, default: Int): Int = try {
        prefs.getInt(key, default)
    } catch (e: Exception) {
        Log.w(TAG, "invalid int preference $key", e)
        default
    }

    private fun getLong(key: String, default: Long): Long = try {
        prefs.getLong(key, default)
    } catch (e: Exception) {
        Log.w(TAG, "invalid long preference $key", e)
        default
    }

    var enabled: Boolean
        get() = getBoolean(KEY_ENABLED, false)
        set(value) {
            prefs.edit().putBoolean(KEY_ENABLED, value).apply()
        }

    var intervalMinutes: Int
        get() = getInt(KEY_INTERVAL_MINUTES, DEFAULT_INTERVAL_MINUTES)
            .coerceIn(MIN_INTERVAL_MINUTES, MAX_INTERVAL_MINUTES)
        set(value) {
            prefs.edit()
                .putInt(
                    KEY_INTERVAL_MINUTES,
                    value.coerceIn(MIN_INTERVAL_MINUTES, MAX_INTERVAL_MINUTES),
                )
                .apply()
        }

    var nextScheduledAtMs: Long
        get() = getLong(KEY_NEXT_SCHEDULED_AT_MS, 0L).coerceAtLeast(0L)
        set(value) {
            prefs.edit().putLong(KEY_NEXT_SCHEDULED_AT_MS, value.coerceAtLeast(0L)).apply()
        }

    var lastSyncAtMs: Long
        get() = getLong(KEY_LAST_SYNC_AT_MS, 0L).coerceAtLeast(0L)
        set(value) {
            prefs.edit().putLong(KEY_LAST_SYNC_AT_MS, value.coerceAtLeast(0L)).apply()
        }

    var consecutiveFailures: Int
        get() = getInt(KEY_CONSECUTIVE_FAILURES, 0).coerceAtLeast(0)
        set(value) {
            prefs.edit().putInt(KEY_CONSECUTIVE_FAILURES, value.coerceAtLeast(0)).apply()
        }

    var loggedIn: Boolean
        get() = getBoolean(KEY_LOGGED_IN, false)
        set(value) {
            prefs.edit().putBoolean(KEY_LOGGED_IN, value).apply()
        }

    var notificationsEnabled: Boolean
        get() = getBoolean(KEY_NOTIFICATIONS_ENABLED, true)
        set(value) {
            prefs.edit().putBoolean(KEY_NOTIFICATIONS_ENABLED, value).apply()
        }

    var reauthNotified: Boolean
        get() = getBoolean(KEY_REAUTH_NOTIFIED, false)
        set(value) {
            prefs.edit().putBoolean(KEY_REAUTH_NOTIFIED, value).apply()
        }

    /** アラーム・巡回を登録してよい状態か。 */
    fun canSchedule(): Boolean = enabled && loggedIn && notificationsEnabled

    /**
     * ログアウト・トークン失効時のセッション依存状態を消去する。
     * enabled と intervalMinutes はユーザー設定なので保持する。
     */
    fun clearSessionState() {
        prefs.edit()
            .putBoolean(KEY_LOGGED_IN, false)
            .putLong(KEY_NEXT_SCHEDULED_AT_MS, 0L)
            .putLong(KEY_LAST_SYNC_AT_MS, 0L)
            .putInt(KEY_CONSECUTIVE_FAILURES, 0)
            .putBoolean(KEY_REAUTH_NOTIFIED, false)
            .apply()
    }

    /** 巡回結果を保存する。 */
    fun recordSyncResult(status: String, nowMs: Long) {
        when (status) {
            "success" -> {
                prefs.edit()
                    .putLong(KEY_LAST_SYNC_AT_MS, nowMs.coerceAtLeast(0L))
                    .putInt(KEY_CONSECUTIVE_FAILURES, 0)
                    .apply()
            }
            "error" -> {
                val current = consecutiveFailures
                val next = if (current == Int.MAX_VALUE) current else current + 1
                prefs.edit()
                    .putInt(KEY_CONSECUTIVE_FAILURES, next)
                    .apply()
            }
            "logged_out" -> {
                prefs.edit()
                    .putBoolean(KEY_LOGGED_IN, false)
                    .putLong(KEY_NEXT_SCHEDULED_AT_MS, 0L)
                    .putLong(KEY_LAST_SYNC_AT_MS, 0L)
                    .putInt(KEY_CONSECUTIVE_FAILURES, 0)
                    .putBoolean(KEY_REAUTH_NOTIFIED, true)
                    .apply()
            }
        }
    }

    companion object {
        private const val TAG = "SardryBgFetch"
        const val PREFS_NAME = "sardry_background_fetch"
        const val MIN_INTERVAL_MINUTES = 10
        const val MAX_INTERVAL_MINUTES = 1440
        const val DEFAULT_INTERVAL_MINUTES = 30

        private const val KEY_ENABLED = "enabled"
        private const val KEY_INTERVAL_MINUTES = "interval_minutes"
        private const val KEY_NEXT_SCHEDULED_AT_MS = "next_scheduled_at_ms"
        private const val KEY_LAST_SYNC_AT_MS = "last_sync_at_ms"
        private const val KEY_CONSECUTIVE_FAILURES = "consecutive_failures"
        private const val KEY_LOGGED_IN = "logged_in"
        private const val KEY_NOTIFICATIONS_ENABLED = "notifications_enabled"
        private const val KEY_REAUTH_NOTIFIED = "reauth_notified"

        fun validateIntervalMinutes(minutes: Int): Boolean =
            minutes in MIN_INTERVAL_MINUTES..MAX_INTERVAL_MINUTES
    }
}
