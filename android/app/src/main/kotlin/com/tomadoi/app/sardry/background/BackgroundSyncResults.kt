package com.tomadoi.app.sardry.background

/** バックグラウンド同期結果の Map を組み立てる。 */
internal fun backgroundSyncResultMap(
    status: String,
    durationMs: Long,
    errorMessage: String? = null,
): MutableMap<String, Any?> = mutableMapOf(
    "status" to status,
    "durationMs" to durationMs.toInt(),
    "notifiedCount" to 0,
    "cancelledCount" to 0,
    "errorMessage" to errorMessage,
)

/** Dart から返った結果 Map を検証・正規化する。 */
internal fun normalizeBackgroundSyncResult(raw: Any?): MutableMap<String, Any?> {
    val map = mutableMapOf<String, Any?>()
    if (raw is Map<*, *>) {
        for ((key, value) in raw) {
            if (key is String) map[key] = value
        }
    }
    if (map["status"] !is String) map["status"] = "error"
    if (map["durationMs"] !is Number) map["durationMs"] = 0
    if (map["notifiedCount"] !is Number) map["notifiedCount"] = 0
    if (map["cancelledCount"] !is Number) map["cancelledCount"] = 0
    return map
}
