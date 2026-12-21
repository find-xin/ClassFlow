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
    private fun prefs(context: Context) = EncryptedSharedPreferences.create(context, "classflow_chatgpt_private",
        MasterKey.Builder(context).setKeyScheme(MasterKey.KeyScheme.AES256_GCM).build(),
        EncryptedSharedPreferences.PrefKeyEncryptionScheme.AES256_SIV,
        EncryptedSharedPreferences.PrefValueEncryptionScheme.AES256_GCM)
    fun load(context: Context): Pair<String, String> = prefs(context).let {
        it.getString("tunnel", "")!! to it.getString("key", "")!!
    }
    fun save(context: Context, tunnel: String, key: String) {
        require(Regex("tunnel_(?:[a-z0-9]{4}_)?[a-z0-9]{32}").matches(tunnel)) { "Tunnel ID 格式无效" }
        require(key.isNotBlank()) { "请输入专用运行密钥" }
        check(prefs(context).edit().putString("tunnel", tunnel).putString("key", key).commit()) { "安全保存失败" }
    }
    fun hasSavedKey(context: Context): Boolean = load(context).second.isNotBlank()
    fun isAutoStartEnabled(context: Context): Boolean = prefs(context).getBoolean("auto_start", false)
    fun setAutoStartEnabled(context: Context, enabled: Boolean) {
        check(prefs(context).edit().putBoolean("auto_start", enabled).commit()) { "保存自动连接设置失败" }
    }
    fun clearKey(context: Context) {
        check(prefs(context).edit().putString("key", "").commit()) { "移除密钥失败" }
    }
}
