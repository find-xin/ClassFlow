package org.classflow.band

import android.Manifest
import android.content.Context
import android.content.pm.PackageManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import androidx.core.content.ContextCompat
import com.xiaomi.xms.wearable.Wearable
import com.xiaomi.xms.wearable.auth.AuthApi
import com.xiaomi.xms.wearable.auth.Permission
import com.xiaomi.xms.wearable.message.MessageApi
import com.xiaomi.xms.wearable.message.OnMessageReceivedListener
import com.xiaomi.xms.wearable.node.Node
import com.xiaomi.xms.wearable.node.NodeApi
import org.json.JSONObject
import java.nio.charset.StandardCharsets
import java.util.ArrayDeque
import java.util.UUID

/**
 * Minimal Vela QuickApp schedule bridge over the official Xiaomi Wearable SDK
 * (`@system.interconnect`). It performs the same __hs__/device_info handshake used by
 * Mi Fitness companions, then pushes one chunked `band_schedule` payload.
 */
class BandWearableBridge private constructor(
    private val context: Context,
    private val payload: JSONObject,
    private val onFinished: (Boolean, String) -> Unit
) {
    companion object {
        private const val WATCH_ENTRY = "/pages/index"
        private const val MAX_PACKET_BYTES = 3900
        private const val CHUNK_CHARS = 850
        private const val MAX_LAUNCH_ATTEMPTS = 10
        private const val LAUNCH_RETRY_MS = 1000L
        private const val SCHEDULE_ACK_TIMEOUT_MS = 25000L
        private const val OVERALL_TIMEOUT_MS = 45000L
        private const val MAX_INCOMING_CHUNKS = 32
        private const val MAX_CHUNK_DEPTH = 1

        fun push(context: Context, payload: JSONObject, onFinished: (Boolean, String) -> Unit) {
            BandWearableBridge(context.applicationContext, payload, onFinished).start()
        }
    }

    private val handler = Handler(Looper.getMainLooper())
    private val sessionId = UUID.randomUUID().toString()
    private val incomingChunks = HashMap<String, Array<String?>>()
    private val outgoing = ArrayDeque<Outbound>()

    private var nodeApi: NodeApi? = null
    private var messageApi: MessageApi? = null
    private var authApi: AuthApi? = null
    private var node: Node? = null
    private var listenerInstalled = false
    private var handshaked = false
    private var deviceInfoReceived = false
    private var scheduleSent = false
    private var sendInFlight = false
    private var launchAttempt = 0
    private var finished = false

    private data class Outbound(val type: String, val packets: List<ByteArray>)

    private val listener = OnMessageReceivedListener { nodeId, bytes ->
        if (node?.id != nodeId || finished) return@OnMessageReceivedListener
        val raw = String(bytes, StandardCharsets.UTF_8)
        handler.post { if (!finished) handleIncoming(raw) }
    }

    private val launchRetry = object : Runnable {
        override fun run() {
            if (finished || deviceInfoReceived) return
            val target = node ?: return
            if (launchAttempt >= MAX_LAUNCH_ATTEMPTS) {
                finish(false, "手环快应用未响应，请确认手环已亮屏并打开 ClassFlow 课程表")
                return
            }
            launchAttempt++
            runCatching { nodeApi?.launchWearApp(target.id, WATCH_ENTRY) }
            sendHandshake()
            handler.postDelayed(this, LAUNCH_RETRY_MS)
        }
    }

    private val ackTimeout = Runnable {
        if (!finished && scheduleSent) {
            finish(false, "手环未确认收到课表，请保持手环靠近手机后重试")
        }
    }

    private val overallTimeout = Runnable {
        if (!finished) finish(false, "推送超时，请确认小米运动健康已连接手环且已允许互联权限")
    }

    private fun start() {
        if (Build.VERSION.SDK_INT >= 31) {
            val missing = listOf(Manifest.permission.BLUETOOTH_CONNECT, Manifest.permission.BLUETOOTH_SCAN)
                .filter { ContextCompat.checkSelfPermission(context, it) != PackageManager.PERMISSION_GRANTED }
            if (missing.isNotEmpty()) {
                finish(false, "需要蓝牙权限才能连接手环，请重新点击并允许权限")
                return
            }
        }
        handler.postDelayed(overallTimeout, OVERALL_TIMEOUT_MS)
        try {
            nodeApi = Wearable.getNodeApi(context)
            authApi = Wearable.getAuthApi(context)
            messageApi = Wearable.getMessageApi(context)
        } catch (error: Throwable) {
            finish(false, "小米互联组件不可用：${error.message ?: error.javaClass.simpleName}")
            return
        }
        try {
            nodeApi?.connectedNodes
                ?.addOnSuccessListener { nodes ->
                    handler.post {
                        if (finished) return@post
                        val found = nodes?.firstOrNull()
                        if (found == null) {
                            finish(false, "未发现已连接的小米手环，请先打开小米运动健康确认连接")
                        } else {
                            attach(found)
                        }
                    }
                }
                ?.addOnFailureListener { error ->
                    handler.post { finish(false, "读取手环节点失败：${error.message ?: "未知错误"}") }
                }
        } catch (error: Throwable) {
            finish(false, "读取小米运动健康节点失败：${error.message ?: error.javaClass.simpleName}")
        }
    }

    private fun attach(found: Node) {
        if (finished) return
        node = found
        val auth = authApi ?: return finish(false, "小米互联授权模块不可用")
        try {
            auth.checkPermission(found.id, Permission.DEVICE_MANAGER)
                .addOnSuccessListener { granted ->
                    handler.post {
                        if (finished) return@post
                        if (granted) {
                            installListener(found)
                        } else {
                            requestPermission(found)
                        }
                    }
                }
                .addOnFailureListener {
                    handler.post { if (!finished) requestPermission(found) }
                }
        } catch (error: Throwable) {
            requestPermission(found)
        }
    }

    private fun requestPermission(found: Node) {
        if (finished) return
        val auth = authApi ?: return finish(false, "小米互联授权模块不可用")
        try {
            auth.requestPermission(found.id, Permission.DEVICE_MANAGER)
                .addOnSuccessListener { permissions ->
                    handler.post {
                        if (finished) return@post
                        val allowed = permissions?.any { it.name == Permission.DEVICE_MANAGER.name } == true
                        if (allowed) installListener(found)
                        else finish(false, "小米运动健康未允许互联权限，请在小程序授权弹窗中允许后重试")
                    }
                }
                .addOnFailureListener { error ->
                    handler.post {
                        finish(false, "请求小米互联权限失败：${error.message ?: "未知错误"}")
                    }
                }
        } catch (error: Throwable) {
            finish(false, "请求小米互联权限失败：${error.message ?: error.javaClass.simpleName}")
        }
    }

    private fun installListener(found: Node) {
        if (finished) return
        val api = messageApi ?: return finish(false, "小米互联消息模块不可用")
        val install = {
            if (!finished) {
                try {
                    api.addListener(found.id, listener)
                        .addOnSuccessListener {
                            handler.post {
                                if (finished) {
                                    runCatching { api.removeListener(found.id) }
                                    return@post
                                }
                                listenerInstalled = true
                                if (!deviceInfoReceived) {
                                    startLaunchLoop(found)
                                }
                            }
                        }
                        .addOnFailureListener { error ->
                            handler.post {
                                finish(false, "注册手环消息通道失败：${error.message ?: "未知错误"}")
                            }
                        }
                } catch (error: Throwable) {
                    finish(false, "注册手环消息通道失败：${error.message ?: error.javaClass.simpleName}")
                }
            }
        }
        try {
            api.removeListener(found.id)
                .addOnSuccessListener { handler.post { install() } }
                .addOnFailureListener { handler.post { install() } }
        } catch (error: Throwable) {
            install()
        }
    }

    private fun startLaunchLoop(found: Node) {
        launchAttempt = 1
        runCatching { nodeApi?.launchWearApp(found.id, WATCH_ENTRY) }
        sendHandshake()
        handler.postDelayed(launchRetry, LAUNCH_RETRY_MS)
    }

    private fun sendHandshake() {
        if (finished || node == null) return
        sendJson(
            JSONObject()
                .put("type", "__hs__")
                .put("count", 0)
                .put("version", 1)
                .put("session", sessionId),
            urgent = true
        )
    }

    private fun handleIncoming(raw: String, depth: Int = 0) {
        if (depth > MAX_CHUNK_DEPTH) return
        val json = runCatching { JSONObject(raw) }.getOrNull() ?: return
        if (json.optBoolean("__c")) {
            val id = json.optString("id")
            val total = json.optInt("t")
            val index = json.optInt("i")
            if (id.isBlank() || total !in 1..512 || index !in 0 until total) return
            val existing = incomingChunks[id]
            val parts = if (existing != null) {
                if (existing.size != total) {
                    incomingChunks.remove(id)
                    return
                }
                existing
            } else {
                if (incomingChunks.size >= MAX_INCOMING_CHUNKS) return
                arrayOfNulls<String?>(total).also { incomingChunks[id] = it }
            }
            parts[index] = json.optString("d")
            if (parts.all { it != null }) {
                incomingChunks.remove(id)
                handleIncoming(parts.joinToString("") { it.orEmpty() }, depth + 1)
            }
            return
        }
        when (json.optString("type")) {
            "__hs__" -> {
                if (json.optString("session") != sessionId) return
                val count = json.optInt("count", -1)
                if (count >= 0) {
                    handshaked = true
                    if (count < 2) {
                        sendJson(
                            JSONObject()
                                .put("type", "__hs__")
                                .put("count", count + 1)
                                .put("version", 1)
                                .put("session", sessionId),
                            urgent = true
                        )
                    }
                }
            }
            "app_ready" -> {
                if (!deviceInfoReceived) sendHandshake()
            }
            "device_info" -> {
                if (!handshaked || json.optString("session") != sessionId) return
                if (deviceInfoReceived) return
                deviceInfoReceived = true
                handler.removeCallbacks(launchRetry)
                sendJson(
                    JSONObject()
                        .put("type", "device_info_ack")
                        .put("session", sessionId)
                        .put("version", 1)
                )
                sendSchedule()
            }
            "heartbeat" -> {
                sendJson(
                    JSONObject()
                        .put("type", "heartbeatAck")
                        .put("timestamp", System.currentTimeMillis())
                )
            }
            "heartbeatAck" -> Unit
            "band_schedule_ack" -> {
                if (json.optBoolean("ok")) {
                    val week = json.optInt("week", 0)
                    finish(true, if (week > 0) "已推送到手环（第${week}周）" else "已推送到手环")
                } else {
                    finish(false, "手环接收课表失败：${json.optString("error").ifBlank { "未知错误" }}")
                }
            }
        }
    }

    private fun sendSchedule() {
        if (finished || scheduleSent) return
        scheduleSent = true
        handler.postDelayed(ackTimeout, SCHEDULE_ACK_TIMEOUT_MS)
        sendJson(
            JSONObject()
                .put("type", "band_schedule")
                .put("version", 1)
                .put("data", payload)
        )
    }

    private fun sendJson(json: JSONObject, urgent: Boolean = false) {
        if (finished || !listenerInstalled) return
        val type = json.optString("type")
        if (!deviceInfoReceived && type != "__hs__" && type != "device_info_ack") return
        val packets = packetsFor(json.toString())
        synchronized(outgoing) {
            val item = Outbound(type, packets)
            if (urgent) outgoing.addFirst(item) else outgoing.addLast(item)
        }
        drainOutgoing()
    }

    private fun packetsFor(raw: String): List<ByteArray> {
        val direct = raw.toByteArray(StandardCharsets.UTF_8)
        if (direct.size <= MAX_PACKET_BYTES) return listOf(direct)
        val chunks = splitPreservingSurrogates(raw, CHUNK_CHARS)
        val id = UUID.randomUUID().toString()
        return chunks.mapIndexed { index, part ->
            JSONObject()
                .put("__c", true)
                .put("id", id)
                .put("i", index)
                .put("t", chunks.size)
                .put("d", part)
                .toString()
                .toByteArray(StandardCharsets.UTF_8)
        }
    }

    private fun splitPreservingSurrogates(value: String, maxChars: Int): List<String> {
        val parts = ArrayList<String>()
        var start = 0
        while (start < value.length) {
            var end = minOf(value.length, start + maxChars)
            if (end < value.length && end > start + 1 &&
                Character.isHighSurrogate(value[end - 1]) && Character.isLowSurrogate(value[end])
            ) {
                end--
            }
            parts.add(value.substring(start, end))
            start = end
        }
        return parts
    }

    private fun drainOutgoing() {
        if (sendInFlight || finished) return
        val message = synchronized(outgoing) { if (outgoing.isEmpty()) null else outgoing.removeFirst() } ?: return
        sendInFlight = true
        sendPacket(message, 0)
    }

    private fun sendPacket(message: Outbound, index: Int) {
        val target = node
        val api = messageApi
        if (finished || target == null || api == null) {
            finish(false, "手环连接已断开")
            return
        }
        val packet = message.packets.getOrNull(index) ?: run {
            sendInFlight = false
            drainOutgoing()
            return
        }
        try {
            api.sendMessage(target.id, packet)
                .addOnSuccessListener {
                    handler.post {
                        if (finished) return@post
                        if (index + 1 < message.packets.size) {
                            sendPacket(message, index + 1)
                        } else {
                            sendInFlight = false
                            drainOutgoing()
                        }
                    }
                }
                .addOnFailureListener { error ->
                    handler.post {
                        if (message.type == "__hs__") {
                            sendInFlight = false
                            drainOutgoing()
                        } else {
                            finish(false, "发送到手环失败：${error.message ?: "未知错误"}")
                        }
                    }
                }
        } catch (error: Throwable) {
            finish(false, "发送到手环失败：${error.message ?: error.javaClass.simpleName}")
        }
    }

    private fun finish(success: Boolean, message: String) {
        if (Looper.myLooper() != Looper.getMainLooper()) {
            handler.post { finish(success, message) }
            return
        }
        if (finished) return
        finished = true
        handler.removeCallbacks(launchRetry)
        handler.removeCallbacks(ackTimeout)
        handler.removeCallbacks(overallTimeout)
        synchronized(outgoing) { outgoing.clear() }
        incomingChunks.clear()
        if (listenerInstalled) {
            runCatching { messageApi?.removeListener(node?.id ?: "") }
            listenerInstalled = false
        }
        onFinished(success, message)
    }
}
