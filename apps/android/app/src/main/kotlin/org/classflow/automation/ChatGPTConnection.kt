package org.classflow.automation

import android.content.Context
import androidx.security.crypto.EncryptedSharedPreferences
import androidx.security.crypto.MasterKey
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.asStateFlow

object ChatGPTConnection {
    private val mutableStatus = MutableStateFlow("App 管理的连接已停止")
    val status = mutableStatus.asStateFlow()
    fun report(value: String) { mutableStatus.value = value }
    private val mutableRunning = MutableStateFlow(false)
    val running = mutableRunning.asStateFlow()
    fun reportRunning(value: Boolean) { mutableRunning.value = value }
    @Volatile
    private var cachedPrefs: android.content.SharedPreferences? = null

    private fun createPrefs(app: Context): android.content.SharedPreferences =
        EncryptedSharedPreferences.create(app, "classflow_chatgpt_private",
            MasterKey.Builder(app).setKeyScheme(MasterKey.KeyScheme.AES256_GCM).build(),
            EncryptedSharedPreferences.PrefKeyEncryptionScheme.AES256_SIV,
            EncryptedSharedPreferences.PrefValueEncryptionScheme.AES256_GCM)

    @Synchronized
    private fun resetSecureStore(context: Context) {
        val app = context.applicationContext
        cachedPrefs = null
        runCatching { app.deleteSharedPreferences("classflow_chatgpt_private") }
    }

    private fun isCryptoCorruption(error: Throwable): Boolean =
        generateSequence(error) { it.cause }.any {
            it is java.security.GeneralSecurityException || it is javax.crypto.AEADBadTagException
        }

    private fun prefs(context: Context): android.content.SharedPreferences {
        cachedPrefs?.let { return it }
        synchronized(this) {
            cachedPrefs?.let { return it }
            val app = context.applicationContext
            val created = try {
                createPrefs(app)
            } catch (first: Throwable) {
                if (!isCryptoCorruption(first)) throw first
                resetSecureStore(app)
                runCatching { createPrefs(app) }.getOrElse { throw first }
            }
            cachedPrefs = created
            return created
        }
    }
    @Volatile
    private var cachedDraft: Pair<String, String>? = null

    /** Keeps the unsaved ChatGPT form draft in memory for immediate onStop flush. */
    @Synchronized
    fun cacheDraft(tunnel: String, key: String) {
        cachedDraft = tunnel to key
    }

    fun loadDraft(context: Context): Pair<String, String>? {
        cachedDraft?.let { return it }
        return try {
            val raw = prefs(context).getString("connection_draft_json", null) ?: return null
            val obj = org.json.JSONObject(raw)
            val tunnelValue = obj.optString("tunnel", "")
            val keyValue = obj.optString("key", "")
            (tunnelValue to keyValue).also { cachedDraft = it }
        } catch (_: Throwable) {
            null
        }
    }

    @Synchronized
    fun persistCachedDraft(context: Context): Boolean {
        val draft = cachedDraft ?: return false
        return runCatching {
            prefs(context).edit().putString(
                "connection_draft_json",
                org.json.JSONObject().put("tunnel", draft.first).put("key", draft.second).toString()
            ).commit()
        }.getOrDefault(false)
    }

    @Synchronized
    fun saveDraft(context: Context, tunnel: String, key: String) {
        cachedDraft = tunnel to key
        persistCachedDraft(context)
    }

    @Synchronized
    fun clearDraft(context: Context) {
        cachedDraft = null
        runCatching { prefs(context).edit().remove("connection_draft_json").commit() }
    }

    fun load(context: Context): Pair<String, String> {
        return try {
            prefs(context).let { it.getString("tunnel", "")!! to it.getString("key", "")!! }
        } catch (first: Throwable) {
            if (!isCryptoCorruption(first)) throw first
            resetSecureStore(context)
            try {
                prefs(context).let { it.getString("tunnel", "")!! to it.getString("key", "")!! }
            } catch (_: Throwable) {
                throw first
            }
        }
    }
    fun save(context: Context, tunnel: String, key: String) {
        require(Regex("tunnel_(?:[a-z0-9]{4}_)?[a-z0-9]{32}").matches(tunnel)) { "Tunnel ID 格式无效" }
        require(key.isNotBlank()) { "请输入专用运行密钥" }
        val saved = runCatching {
            check(prefs(context).edit().putString("tunnel", tunnel).putString("key", key).commit()) { "安全保存失败" }
        }
        val err = saved.exceptionOrNull()
        if (err != null) {
            if (!isCryptoCorruption(err)) throw err
            // Corrupted encrypted store: recreate an empty Keystore-backed store and save again.
            resetSecureStore(context)
            check(prefs(context).edit().putString("tunnel", tunnel).putString("key", key).commit()) { "安全保存失败" }
        }
    }
    fun hasSavedKey(context: Context): Boolean = load(context).second.isNotBlank()
    fun isAutoStartEnabled(context: Context): Boolean {
        return try {
            prefs(context).getBoolean("auto_start", false)
        } catch (_: Throwable) {
            resetSecureStore(context)
            false
        }
    }
    fun setAutoStartEnabled(context: Context, enabled: Boolean) {
        val saved = runCatching {
            check(prefs(context).edit().putBoolean("auto_start", enabled).commit()) { "保存自动连接设置失败" }
        }
        if (saved.isFailure) {
            resetSecureStore(context)
            check(prefs(context).edit().putBoolean("auto_start", enabled).commit()) { "保存自动连接设置失败" }
        }
    }
    fun clearKey(context: Context) {
        val cleared = runCatching {
            check(prefs(context).edit().putString("key", "").commit()) { "移除密钥失败" }
        }
        if (cleared.isFailure) {
            resetSecureStore(context)
            check(prefs(context).edit().putString("key", "").commit()) { "移除密钥失败" }
        }
    }
}
