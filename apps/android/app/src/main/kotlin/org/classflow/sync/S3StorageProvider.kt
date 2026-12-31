package org.classflow.sync

import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import java.io.ByteArrayOutputStream
import java.io.InputStream
import java.net.HttpURLConnection
import java.net.URL
import java.net.URLDecoder
import java.net.URLEncoder
import java.nio.charset.StandardCharsets
import java.security.MessageDigest
import java.text.SimpleDateFormat
import java.util.*
import javax.crypto.Mac
import javax.crypto.spec.SecretKeySpec

/**
 * Android S3-compatible Storage Provider supporting AWS Signature Version 4 (SigV4).
 * Fully compatible with Qiniu Kodo S3, AWS S3, Cloudflare R2, MinIO, and Aliyun OSS S3 APIs.
 * Matches packages/core-engine/Sources/ClassFlowCore/Sync/S3StorageProvider.swift.
 */
class S3StorageProvider(
    private val endpoint: String,
    private val region: String = "cn-east-1",
    private val bucket: String,
    private val accessKey: String,
    private val secretKey: String,
    pathPrefix: String = "classflow-sync/"
) {
    companion object {
        private const val MAX_RESPONSE_BYTES = 32 * 1024 * 1024
        private const val MAX_LIST_PAGES = 100
        private const val MAX_ERROR_BYTES = 64 * 1024
    }

    private val normalizedEndpoint = run {
        var ep = endpoint.trim().trimEnd('/')
        if (ep.isNotEmpty() && !ep.startsWith("http://") && !ep.startsWith("https://")) {
            ep = "https://$ep"
        }
        ep
    }
    private val normalizedPrefix = run {
        var p = pathPrefix.trim().trimStart('/')
        if (p.isNotEmpty() && !p.endsWith("/")) {
            p = "$p/"
        }
        if (p.isEmpty()) "classflow-sync/" else p
    }

    private fun readBytesBounded(stream: InputStream, maxBytes: Int = MAX_RESPONSE_BYTES): ByteArray {
        val out = ByteArrayOutputStream()
        val buffer = ByteArray(8192)
        var total = 0
        while (true) {
            val read = stream.read(buffer)
            if (read < 0) break
            total += read
            if (total > maxBytes) {
                throw IllegalStateException("响应体积超过上限 (${maxBytes} 字节)")
            }
            out.write(buffer, 0, read)
        }
        return out.toByteArray()
    }

    private fun hostHeader(url: URL): String =
        if (url.port != -1 && url.port != url.defaultPort) "${url.host}:${url.port}" else url.host

    private fun requireSecureEndpoint(): Result<Unit> {
        val lower = normalizedEndpoint.lowercase()
        if (lower.startsWith("https://")) return Result.success(Unit)
        if (lower.startsWith("http://")) {
            val host = runCatching { URL(normalizedEndpoint).host.lowercase() }.getOrDefault("")
            if (host == "localhost" || host == "127.0.0.1" || host == "::1" || host == "[::1]") return Result.success(Unit)
        }
        return Result.failure(IllegalArgumentException("S3 Endpoint 必须使用 HTTPS（避免明文传输签名与密钥）"))
    }

    private fun sha256(bytes: ByteArray): ByteArray {
        return MessageDigest.getInstance("SHA-256").digest(bytes)
    }

    private fun sha256Hex(bytes: ByteArray): String {
        val digest = sha256(bytes)
        val sb = StringBuilder()
        for (b in digest) {
            sb.append(String.format("%02x", b))
        }
        return sb.toString()
    }

    private fun hmacSha256(key: ByteArray, data: ByteArray): ByteArray {
        val signingKey = SecretKeySpec(key, "HmacSHA256")
        val mac = Mac.getInstance("HmacSHA256")
        mac.init(signingKey)
        return mac.doFinal(data)
    }

    private fun hmacSha256Hex(key: ByteArray, data: ByteArray): String {
        val raw = hmacSha256(key, data)
        val sb = StringBuilder()
        for (b in raw) {
            sb.append(String.format("%02x", b))
        }
        return sb.toString()
    }

    private fun rfc3986Encode(value: String): String {
        return URLEncoder.encode(value, StandardCharsets.UTF_8.name())
            .replace("+", "%20")
            .replace("*", "%2A")
            .replace("%7E", "~")
    }

    private fun encodeKeyPath(key: String): String =
        key.split('/').joinToString("/") { rfc3986Encode(it) }

    private fun percentDecode(value: String): String {
        if ('%' !in value) return value
        val out = java.io.ByteArrayOutputStream()
        var i = 0
        while (i < value.length) {
            val c = value[i]
            if (c == '%' && i + 2 < value.length) {
                val hex = value.substring(i + 1, i + 3)
                val byte = hex.toIntOrNull(16)
                if (byte != null) {
                    out.write(byte)
                    i += 3
                    continue
                }
            }
            out.write(c.toString().toByteArray(StandardCharsets.UTF_8))
            i++
        }
        return String(out.toByteArray(), StandardCharsets.UTF_8)
    }

    private fun canonicalUriFromPath(rawPath: String): String {
        val path = if (rawPath.isNullOrEmpty()) "/" else rawPath
        return "/" + path.trimStart('/').split('/').joinToString("/") { part ->
            rfc3986Encode(percentDecode(part))
        }
    }

    internal fun decodeXmlEntities(value: String): String {
        // Single pass avoids double-decoding "&amp;lt;" into "<" and supports numeric entities.
        val entity = Regex("&(#x[0-9a-fA-F]+|#[0-9]+|amp|lt|gt|quot|apos);")
        return entity.replace(value) { match ->
            val token = match.groupValues[1]
            when (token) {
                "amp" -> "&"
                "lt" -> "<"
                "gt" -> ">"
                "quot" -> "\""
                "apos" -> "'"
                else -> {
                    val codePoint = when {
                        token.startsWith("#x") -> token.substring(2).toIntOrNull(16)
                        token.startsWith("#") -> token.substring(1).toIntOrNull(10)
                        else -> null
                    }
                    if (codePoint == null || !Character.isValidCodePoint(codePoint) ||
                        codePoint in 0xD800..0xDFFF
                    ) match.value else String(Character.toChars(codePoint))
                }
            }
        }
    }

    private data class SigV4Result(
        val authorizationHeader: String,
        val amzDate: String,
        val payloadHash: String
    )

    private fun signRequest(
        method: String,
        url: URL,
        headers: Map<String, String>,
        payload: ByteArray?,
        requestDate: Date = Date()
    ): SigV4Result {
        val dfTime = SimpleDateFormat("yyyyMMdd'T'HHmmss'Z'", Locale.US).apply {
            timeZone = TimeZone.getTimeZone("UTC")
        }
        val dfDate = SimpleDateFormat("yyyyMMdd", Locale.US).apply {
            timeZone = TimeZone.getTimeZone("UTC")
        }

        val amzDate = dfTime.format(requestDate)
        val dateStamp = dfDate.format(requestDate)

        val payloadBytes = payload ?: ByteArray(0)
        val payloadHash = sha256Hex(payloadBytes)

        val allHeaders = headers.toMutableMap()
        allHeaders["x-amz-date"] = amzDate
        allHeaders["x-amz-content-sha256"] = payloadHash
        if (!allHeaders.containsKey("host")) {
            allHeaders["host"] = hostHeader(url)
        }

        val sortedKeys = allHeaders.keys.map { it.lowercase() }.sorted()
        val canonicalHeaders = sortedKeys.joinToString("") { key ->
            val value = allHeaders.entries.first { it.key.lowercase() == key }.value.trim()
            "$key:$value\n"
        }
        val signedHeaders = sortedKeys.joinToString(";")

        val canonicalUri = canonicalUriFromPath(url.path)
        val canonicalQuery = if (url.query.isNullOrEmpty()) {
            ""
        } else {
            url.query.split("&")
                .filter { it.isNotEmpty() }
                .map { param ->
                    val eqIdx = param.indexOf('=')
                    val rawKey = if (eqIdx >= 0) param.substring(0, eqIdx) else param
                    val rawVal = if (eqIdx >= 0) param.substring(eqIdx + 1) else ""
                    val decodedKey = URLDecoder.decode(rawKey, StandardCharsets.UTF_8.name())
                    val decodedVal = URLDecoder.decode(rawVal, StandardCharsets.UTF_8.name())
                    rfc3986Encode(decodedKey) to rfc3986Encode(decodedVal)
                }
                .sortedBy { it.first }
                .joinToString("&") { "${it.first}=${it.second}" }
        }

        val canonicalRequest = """
            |$method
            |$canonicalUri
            |$canonicalQuery
            |$canonicalHeaders
            |$signedHeaders
            |$payloadHash
        """.trimMargin()

        val canonicalRequestHash = sha256Hex(canonicalRequest.toByteArray(StandardCharsets.UTF_8))
        val credentialScope = "$dateStamp/$region/s3/aws4_request"
        val stringToSign = """
            |AWS4-HMAC-SHA256
            |$amzDate
            |$credentialScope
            |$canonicalRequestHash
        """.trimMargin()

        val kSecret = ("AWS4$secretKey").toByteArray(StandardCharsets.UTF_8)
        val kDate = hmacSha256(kSecret, dateStamp.toByteArray(StandardCharsets.UTF_8))
        val kRegion = hmacSha256(kDate, region.toByteArray(StandardCharsets.UTF_8))
        val kService = hmacSha256(kRegion, "s3".toByteArray(StandardCharsets.UTF_8))
        val kSigning = hmacSha256(kService, "aws4_request".toByteArray(StandardCharsets.UTF_8))

        val signature = hmacSha256Hex(kSigning, stringToSign.toByteArray(StandardCharsets.UTF_8))
        val authHeader = "AWS4-HMAC-SHA256 Credential=$accessKey/$credentialScope, SignedHeaders=$signedHeaders, Signature=$signature"

        return SigV4Result(
            authorizationHeader = authHeader,
            amzDate = amzDate,
            payloadHash = payloadHash
        )
    }

    private fun resolveObjectUrl(relativePath: String): URL {
        val cleanKey = relativePath.trimStart('/')
        val fullKey = if (cleanKey.startsWith(normalizedPrefix)) cleanKey else "$normalizedPrefix$cleanKey"
        return URL("$normalizedEndpoint/$bucket/${encodeKeyPath(fullKey)}")
    }

    /**
     * Tests connectivity to the configured S3 / Qiniu Kodo endpoint.
     */
    suspend fun testConnection(): Result<Boolean> = withContext(Dispatchers.IO) {
        requireSecureEndpoint().onFailure { return@withContext Result.failure(it) }
        try {
            if (bucket.isBlank()) return@withContext Result.failure(Exception("存储桶 Bucket 不能为空"))
            if (accessKey.isBlank() || secretKey.isBlank()) return@withContext Result.failure(Exception("AK/SK 不能为空"))

            val listResult = listObjects("")
            if (listResult.isSuccess) {
                Result.success(true)
            } else {
                Result.failure(listResult.exceptionOrNull() ?: Exception("云存储连接失败"))
            }
        } catch (e: Exception) {
            Result.failure(e)
        }
    }

    /**
     * Reads object bytes from the S3 bucket.
     */
    suspend fun readObject(path: String): Result<ByteArray> = withContext(Dispatchers.IO) {
        requireSecureEndpoint().onFailure { return@withContext Result.failure(it) }
        try {
            val url = resolveObjectUrl(path)
            val host = hostHeader(url)
            val sig = signRequest("GET", url, mapOf("host" to host), null)

            val conn = url.openConnection() as HttpURLConnection
            try {
                conn.instanceFollowRedirects = false
                conn.requestMethod = "GET"
                conn.setRequestProperty("Host", host)
                conn.setRequestProperty("x-amz-date", sig.amzDate)
                conn.setRequestProperty("x-amz-content-sha256", sig.payloadHash)
                conn.setRequestProperty("Authorization", sig.authorizationHeader)
                conn.connectTimeout = 15000
                conn.readTimeout = 15000

                val code = conn.responseCode
                if (code in 200..299) {
                    val bytes = conn.inputStream.use { readBytesBounded(it) }
                    Result.success(bytes)
                } else {
                    Result.failure(Exception("读取对象失败 HTTP $code: $path"))
                }
            } finally {
                conn.disconnect()
            }
        } catch (e: Exception) {
            Result.failure(e)
        }
    }

    /**
     * Writes object bytes to the S3 bucket.
     */
    suspend fun writeObject(path: String, data: ByteArray, contentType: String = "application/json"): Result<Boolean> = withContext(Dispatchers.IO) {
        requireSecureEndpoint().onFailure { return@withContext Result.failure(it) }
        try {
            val url = resolveObjectUrl(path)
            val host = hostHeader(url)
            val headers = mapOf(
                "host" to host,
                "content-type" to contentType
            )
            val sig = signRequest("PUT", url, headers, data)

            val conn = url.openConnection() as HttpURLConnection
            val code = try {
                conn.instanceFollowRedirects = false
                conn.requestMethod = "PUT"
                conn.setRequestProperty("Host", host)
                conn.setRequestProperty("Content-Type", contentType)
                conn.setRequestProperty("x-amz-date", sig.amzDate)
                conn.setRequestProperty("x-amz-content-sha256", sig.payloadHash)
                conn.setRequestProperty("Authorization", sig.authorizationHeader)
                conn.doOutput = true
                conn.connectTimeout = 15000
                conn.readTimeout = 15000

                conn.outputStream.use { os ->
                    os.write(data)
                    os.flush()
                }

                conn.responseCode
            } finally {
                conn.disconnect()
            }

            if (code in 200..299) {
                Result.success(true)
            } else {
                Result.failure(Exception("写入对象失败 HTTP $code: $path"))
            }
        } catch (e: Exception) {
            Result.failure(e)
        }
    }

    /** Lists object keys under a given prefix, following S3 continuation tokens. */
    suspend fun listObjects(prefix: String): Result<List<String>> = withContext(Dispatchers.IO) {
        requireSecureEndpoint().onFailure { return@withContext Result.failure(it) }
        try {
            val cleanPrefix = prefix.trimStart('/')
            val fullPrefix = "$normalizedPrefix$cleanPrefix"
            val encodedPrefix = rfc3986Encode(fullPrefix)
            val allKeys = mutableListOf<String>()
            var continuationToken: String? = null
            val seenTokens = mutableSetOf<String>()
            var pages = 0
            while (pages++ < MAX_LIST_PAGES) {
                var query = "list-type=2&prefix=$encodedPrefix"
                if (continuationToken != null) {
                    query += "&continuation-token=${rfc3986Encode(continuationToken!!)}"
                }
                val url = URL("$normalizedEndpoint/$bucket?$query")
                val host = hostHeader(url)
                val sig = signRequest("GET", url, mapOf("host" to host), null)

                val conn = url.openConnection() as HttpURLConnection
                val xml = try {
                    conn.instanceFollowRedirects = false
                    conn.requestMethod = "GET"
                    conn.setRequestProperty("Host", host)
                    conn.setRequestProperty("x-amz-date", sig.amzDate)
                    conn.setRequestProperty("x-amz-content-sha256", sig.payloadHash)
                    conn.setRequestProperty("Authorization", sig.authorizationHeader)
                    conn.connectTimeout = 15000
                    conn.readTimeout = 15000

                    val code = conn.responseCode
                    if (code !in 200..299) {
                        val errorBody = try {
                            conn.errorStream?.use { String(readBytesBounded(it, MAX_ERROR_BYTES), StandardCharsets.UTF_8) }
                        } catch (_: Exception) { null }
                        val msg = when (code) {
                            403 -> "鉴权或区域不匹配 (HTTP 403)：请检查 AccessKey/SecretKey，且确保 Endpoint 与 Region 和存储桶实际区域一致（如华南-广东须填 cn-south-1）"
                            404 -> "存储桶不存在 (HTTP 404)：请检查存储桶 Bucket 名称是否与云平台完全一致"
                            else -> "列出对象失败 HTTP $code" + (if (!errorBody.isNullOrBlank()) ": $errorBody" else "")
                        }
                        return@withContext Result.failure(Exception(msg))
                    }
                    conn.inputStream.use { String(readBytesBounded(it), StandardCharsets.UTF_8) }
                } finally {
                    conn.disconnect()
                }

                Regex("<Key>([^<]+)</Key>").findAll(xml).forEach { match ->
                    val fullKey = decodeXmlEntities(match.groupValues[1])
                    val relativeKey = if (fullKey.startsWith(normalizedPrefix)) {
                        fullKey.removePrefix(normalizedPrefix)
                    } else fullKey
                    allKeys.add(relativeKey)
                }

                val truncated = Regex("<IsTruncated>\\s*true\\s*</IsTruncated>", RegexOption.IGNORE_CASE)
                    .containsMatchIn(xml)
                if (!truncated) break
                val next = Regex("<NextContinuationToken>([^<]+)</NextContinuationToken>")
                    .find(xml)?.groupValues?.getOrNull(1)?.let(::decodeXmlEntities)
                if (next.isNullOrBlank() || !seenTokens.add(next)) break
                continuationToken = next
            }
            Result.success(allKeys)
        } catch (e: Exception) {
            Result.failure(e)
        }
    }
}
