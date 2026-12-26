package io.github.hailingudhhd.countdown_days

import org.json.JSONObject

internal data class CountdownAlarmPayload(
    val id: String,
    val title: String,
    val emoji: String,
    val triggerAtMillis: Long,
    val targetYear: Int,
    val targetMonth: Int,
    val targetDay: Int,
    val targetHour: Int,
    val targetMinute: Int,
    val targetSecond: Int,
    val allDay: Boolean,
    val repeatRule: String,
    val soundPath: String?,
    val soundName: String?,
    val lastFiredOccurrenceMillis: Long? = null,
) {
    val notificationId: Int
        get() = (id.hashCode() and 0x3fffffff).let { if (it == 0) 1 else it }

    val scheduleKey: String
        get() = listOf(
            targetYear,
            targetMonth,
            targetDay,
            targetHour,
            targetMinute,
            targetSecond,
            allDay,
            repeatRule,
        ).joinToString("|")

    fun toJson(): JSONObject = JSONObject().apply {
        put("id", id)
        put("title", title)
        put("emoji", emoji)
        put("triggerAtMillis", triggerAtMillis)
        put("targetYear", targetYear)
        put("targetMonth", targetMonth)
        put("targetDay", targetDay)
        put("targetHour", targetHour)
        put("targetMinute", targetMinute)
        put("targetSecond", targetSecond)
        put("allDay", allDay)
        put("repeatRule", repeatRule)
        put("soundPath", soundPath ?: JSONObject.NULL)
        put("soundName", soundName ?: JSONObject.NULL)
        put("lastFiredOccurrenceMillis", lastFiredOccurrenceMillis ?: JSONObject.NULL)
    }

    companion object {
        fun fromChannel(value: Any?): CountdownAlarmPayload? {
            val map = value as? Map<*, *> ?: return null
            val id = map["id"] as? String ?: return null
            val title = map["title"] as? String ?: return null
            val triggerAtMillis = (map["triggerAtMillis"] as? Number)?.toLong() ?: return null
            return CountdownAlarmPayload(
                id = id,
                title = title,
                emoji = map["emoji"] as? String ?: "📅",
                triggerAtMillis = triggerAtMillis,
                targetYear = (map["targetYear"] as? Number)?.toInt() ?: return null,
                targetMonth = (map["targetMonth"] as? Number)?.toInt() ?: return null,
                targetDay = (map["targetDay"] as? Number)?.toInt() ?: return null,
                targetHour = (map["targetHour"] as? Number)?.toInt() ?: 0,
                targetMinute = (map["targetMinute"] as? Number)?.toInt() ?: 0,
                targetSecond = (map["targetSecond"] as? Number)?.toInt() ?: 0,
                allDay = map["allDay"] as? Boolean ?: false,
                repeatRule = map["repeatRule"] as? String ?: "none",
                soundPath = (map["soundPath"] as? String)?.takeIf(String::isNotBlank),
                soundName = (map["soundName"] as? String)?.takeIf(String::isNotBlank),
            )
        }

        fun fromJson(json: JSONObject): CountdownAlarmPayload {
            return CountdownAlarmPayload(
                id = json.getString("id"),
                title = json.getString("title"),
                emoji = json.optString("emoji", "📅"),
                triggerAtMillis = json.getLong("triggerAtMillis"),
                targetYear = json.getInt("targetYear"),
                targetMonth = json.getInt("targetMonth"),
                targetDay = json.getInt("targetDay"),
                targetHour = json.optInt("targetHour"),
                targetMinute = json.optInt("targetMinute"),
                targetSecond = json.optInt("targetSecond"),
                allDay = json.optBoolean("allDay"),
                repeatRule = json.optString("repeatRule", "none"),
                soundPath = json.optNullableString("soundPath"),
                soundName = json.optNullableString("soundName"),
                lastFiredOccurrenceMillis = if (json.isNull("lastFiredOccurrenceMillis")) {
                    null
                } else {
                    json.optLong("lastFiredOccurrenceMillis")
                },
            )
        }

        private fun JSONObject.optNullableString(key: String): String? {
            if (!has(key) || isNull(key)) {
                return null
            }
            return optString(key).takeIf(String::isNotBlank)
        }
    }
}
