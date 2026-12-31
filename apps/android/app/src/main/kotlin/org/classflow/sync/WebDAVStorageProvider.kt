package org.classflow.sync

import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import java.io.ByteArrayOutputStream
import java.io.InputStream
import java.net.HttpURLConnection
import java.net.URL
import java.net.URLEncoder
import java.nio.charset.StandardCharsets
import java.util.Base64

/**
 * Native Android WebDAV Storage Provider.
 * Fully compatible with Jianguoyun (坚果云 https://dav.jianguoyun.com/dav/) and standard RFC 4918 WebDAV servers.
 * Implements device-isolated multi-device synchronization without mandatory official cloud accounts.
 */
class WebDAVStorageProvider(
    private val serverUrl: String,
    private val username: String,
    private val appPassword: String,
    private val rootDirectory: String = "ClassFlow"
) {
    companion object {
        private const val MAX_RESPONSE_BYTES = 32 * 1024 * 1024
    }

    private val normalizedServerUrl: String = serverUrl.trimEnd('/')
    private val normalizedRootDir: String = rootDirectory.trim('/')

    private fun readBytesBounded(stream: InputStream): ByteArray {
        val out = ByteArrayOutputStream()
        val buffer = ByteArray(8192)
        var total = 0
        while (true) {
            val read = stream.read(buffer)
            if (read < 0) break
            total += read
            if (total > MAX_RESPONSE_BYTES) {
                throw IllegalStateException("响应体积超过 32MB 上限")
            }
            out.write(buffer, 0, read)
        }
        return out.toByteArray()
    }

    private fun requireSecureEndpoint(): Result<Unit> {
        val lower = normalizedServerUrl.lowercase()
        if (lower.startsWith("https://")) return Result.success(Unit)
        if (lower.startsWith("http://")) {
            val host = runCatching { URL(normalizedServerUrl).host.lowercase() }.getOrDefault("")
            if (host == "localhost" || host == "127.0.0.1" || host == "::1" || host == "[::1]") return Result.success(Unit)
        }
        return Result.failure(IllegalArgumentException("WebDAV 地址必须使用 HTTPS（避免明文传输账号与密码）"))
    }

    private fun getBasicAuthHeader(): String {
        val credentials = "$username:$appPassword"
        return "Basic " + Base64.getEncoder().encodeToString(credentials.toByteArray(Charsets.UTF_8))
    }

    private fun encodePathSegment(segment: String): String =
        URLEncoder.encode(segment, StandardCharsets.UTF_8.name())
            .replace("+", "%20")
            .replace("%7E", "~")

    private fun resolveUrl(relativePath: String): URL {
        val segments = mutableListOf<String>()
        for (raw in listOf(normalizedRootDir, relativePath)) {
            for (seg in raw.split('/')) {
                if (seg.isEmpty()) continue
                if (seg == "." || seg == "..") {
                    throw IllegalArgumentException("非法路径片段")
                }
                segments.add(encodePathSegment(seg))
            }
        }
        val fullPath = if (segments.isEmpty()) {
            "$normalizedServerUrl/"
        } else {
            "$normalizedServerUrl/${segments.joinToString("/")}"
        }
        return URL(fullPath)
    }

    /**
     * Diagnoses connection to the WebDAV server by executing a depth-0 PROPFIND on the root.
     */
    suspend fun testConnection(): Result<Boolean> = withContext(Dispatchers.IO) {
        requireSecureEndpoint().onFailure { return@withContext Result.failure(it) }
        try {
            val url = resolveUrl("")
            val conn = url.openConnection() as HttpURLConnection
            val code = try {
                conn.instanceFollowRedirects = false
                conn.requestMethod = "PROPFIND"
                conn.setRequestProperty("Authorization", getBasicAuthHeader())
                conn.setRequestProperty("Depth", "0")
                conn.connectTimeout = 10000
                conn.readTimeout = 10000
                conn.responseCode
            } finally {
                conn.disconnect()
            }

            if (code in 200..299 || code == 404) {
                // If 404, directory might not exist yet, which is fine
                Result.success(true)
            } else if (code == 401) {
                Result.failure(Exception("认证失败 (401)：用户名或坚果云应用密码错误"))
            } else {
                Result.failure(Exception("连接失败，服务器返回 HTTP $code"))
            }
        } catch (e: Exception) {
            Result.failure(e)
        }
    }

    /**
     * Creates a directory (MKCOL) if it does not exist.
     */
    suspend fun createDirectory(relativePath: String): Result<Boolean> = withContext(Dispatchers.IO) {
        requireSecureEndpoint().onFailure { return@withContext Result.failure(it) }
        try {
            val url = resolveUrl(relativePath)
            val conn = url.openConnection() as HttpURLConnection
            val code = try {
                conn.instanceFollowRedirects = false
                conn.requestMethod = "MKCOL"
                conn.setRequestProperty("Authorization", getBasicAuthHeader())
                conn.connectTimeout = 10000
                conn.readTimeout = 10000
                conn.responseCode
            } finally {
                conn.disconnect()
            }

            if (code in 200..299 || code == 405 || code == 301) { // 405/301 typically mean it already exists
                Result.success(true)
            } else {
                Result.failure(Exception("创建目录失败 HTTP $code"))
            }
        } catch (e: Exception) {
            Result.failure(e)
        }
    }

    /** Ensures the root and every intermediate collection exist (MKCOL per segment). */
    private suspend fun ensureParentDirectories(relativePath: String): Result<Boolean> {
        val rootRes = createDirectory("")
        if (rootRes.isFailure) return rootRes
        val parentPath = relativePath.substringBeforeLast('/', "")
        if (parentPath.isNotEmpty()) {
            var current = ""
            for (segment in parentPath.split('/').filter { it.isNotEmpty() }) {
                current = if (current.isEmpty()) segment else "$current/$segment"
                val res = createDirectory(current)
                if (res.isFailure) return res
            }
        }
        return Result.success(true)
    }

    /**
     * Uploads file contents (PUT) to the WebDAV destination, retrying once after MKCOL
     * when a server reports a missing collection.
     */
    suspend fun uploadFile(relativePath: String, content: ByteArray): Result<Boolean> = withContext(Dispatchers.IO) {
        requireSecureEndpoint().onFailure { return@withContext Result.failure(it) }
        val ensured = ensureParentDirectories(relativePath)
        if (ensured.isFailure) {
            return@withContext Result.failure(ensured.exceptionOrNull() ?: Exception("创建目录失败"))
        }
        var attempt = 0
        while (true) {
            try {
                val url = resolveUrl(relativePath)
                val conn = url.openConnection() as HttpURLConnection
                val code = try {
                    conn.instanceFollowRedirects = false
                    conn.requestMethod = "PUT"
                    conn.setRequestProperty("Authorization", getBasicAuthHeader())
                    conn.setRequestProperty("Content-Type", "application/json; charset=utf-8")
                    conn.doOutput = true
                    conn.connectTimeout = 15000
                    conn.readTimeout = 15000

                    conn.outputStream.use { os ->
                        os.write(content)
                        os.flush()
                    }

                    conn.responseCode
                } finally {
                    conn.disconnect()
                }

                if (code in 200..299) {
                    return@withContext Result.success(true)
                }
                if (attempt == 0 && (code == 404 || code == 409)) {
                    ensureParentDirectories(relativePath)
                    attempt++
                    continue
                }
                return@withContext Result.failure(Exception("上传失败 HTTP $code"))
            } catch (e: Exception) {
                return@withContext Result.failure(e)
            }
        }
        @Suppress("UNREACHABLE_CODE")
        Result.failure(Exception("上传失败"))
    }

    /**
     * Downloads file content (GET) from the WebDAV destination.
     */
    suspend fun downloadFile(relativePath: String): Result<ByteArray> = withContext(Dispatchers.IO) {
        requireSecureEndpoint().onFailure { return@withContext Result.failure(it) }
        try {
            val url = resolveUrl(relativePath)
            val conn = url.openConnection() as HttpURLConnection
            try {
                conn.instanceFollowRedirects = false
                conn.requestMethod = "GET"
                conn.setRequestProperty("Authorization", getBasicAuthHeader())
                conn.connectTimeout = 15000
                conn.readTimeout = 15000

                val code = conn.responseCode
                if (code in 200..299) {
                    val bytes = conn.inputStream.use { readBytesBounded(it) }
                    Result.success(bytes)
                } else {
                    Result.failure(Exception("下载文件失败 HTTP $code"))
                }
            } finally {
                conn.disconnect()
            }
        } catch (e: Exception) {
            Result.failure(e)
        }
    }
}
