package io.github.hailingudhhd.countdown_days.wear.data

import android.content.Context
import io.github.hailingudhhd.countdown_days.wear.model.WearCacheSnapshot
import io.github.hailingudhhd.countdown_days.wear.sync.WearCanonicalJson
import org.json.JSONObject

interface WearKeyValueStore {
    fun getString(key: String): String?
    fun putString(key: String, value: String)
    fun remove(key: String)
}

class SharedPreferencesWearStore(context: Context) : WearKeyValueStore {
    private val prefs = context.applicationContext
        .getSharedPreferences("countdown_wear_cache", Context.MODE_PRIVATE)

    override fun getString(key: String): String? = prefs.getString(key, null)
    override fun putString(key: String, value: String) {
        prefs.edit().putString(key, value).commit()
    }
    override fun remove(key: String) {
        prefs.edit().remove(key).commit()
    }
}

class MemoryWearKeyValueStore : WearKeyValueStore {
    private val values = mutableMapOf<String, String>()
    override fun getString(key: String): String? = values[key]
    override fun putString(key: String, value: String) { values[key] = value }
    override fun remove(key: String) { values.remove(key) }
}

data class WearCacheLoadResult(
    val snapshot: WearCacheSnapshot,
    val recoveredFromBackup: Boolean,
    val corrupt: Boolean,
)

/**
 * Offline-first cache. Every save writes a checksummed primary slot and keeps
 * the previous valid primary as a backup slot; a torn write or damaged JSON is
 * reported as `corrupt` (or recovered from backup) instead of crashing.
 */
class WearCacheStore(private val store: WearKeyValueStore) {
    fun load(): WearCacheLoadResult {
        val primaryRaw = store.getString(PRIMARY_KEY)
        val primary = runCatching { decode(primaryRaw) }.getOrNull()
        if (primary != null) {
            return WearCacheLoadResult(primary, recoveredFromBackup = false, corrupt = false)
        }
        val backupRaw = store.getString(BACKUP_KEY)
        val backup = runCatching { decode(backupRaw) }.getOrNull()
        if (backup != null) {
            // Repair primary only after backup parsed and its digest verified.
            store.putString(PRIMARY_KEY, encode(backup))
            return WearCacheLoadResult(backup, recoveredFromBackup = true, corrupt = false)
        }
        val hadData = !primaryRaw.isNullOrEmpty() || !backupRaw.isNullOrEmpty()
        return WearCacheLoadResult(WearCacheSnapshot(), recoveredFromBackup = false, corrupt = hadData)
    }

    fun save(snapshot: WearCacheSnapshot) {
        val encoded = encode(snapshot)
        val previous = runCatching { decode(store.getString(PRIMARY_KEY)) }.getOrNull()
        if (previous != null) {
            store.putString(BACKUP_KEY, encode(previous))
        }
        store.putString(PRIMARY_KEY, encoded)
    }

    private fun encode(snapshot: WearCacheSnapshot): String {
        val snapshotJson = snapshot.toJson()
        val eventsDigest = WearCanonicalJson.sha256(snapshot.events.map { it.toJson() })
        return JSONObject()
            .put("cacheFormat", "countdown-wear-cache")
            .put("schemaVersion", 2)
            .put("eventsSha256", eventsDigest)
            .put("snapshot", snapshotJson)
            .toString()
    }

    private fun decode(raw: String?): WearCacheSnapshot {
        require(!raw.isNullOrEmpty()) { "cache slot is empty" }
        val wrapper = JSONObject(raw)
        require(wrapper.optString("cacheFormat") == "countdown-wear-cache") {
            "unexpected cache format"
        }
        require(wrapper.optInt("schemaVersion") == 2) { "unsupported cache schema" }
        val snapshotJson = wrapper.getJSONObject("snapshot")
        val snapshot = WearCacheSnapshot.fromJson(snapshotJson)
        val expected = wrapper.optString("eventsSha256")
        val actual = WearCanonicalJson.sha256(snapshot.events.map { it.toJson() })
        require(expected == actual) { "cache events digest mismatch" }
        return snapshot
    }

    companion object {
        private const val PRIMARY_KEY = "wear_cache_v2_primary"
        private const val BACKUP_KEY = "wear_cache_v2_backup"
    }
}
