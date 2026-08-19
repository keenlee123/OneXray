package net.yuandev.vpndemo.vpn

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.ServiceInfo
import android.net.VpnService
import android.os.Build
import android.os.ParcelFileDescriptor
import androidx.core.content.ContextCompat
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.launch
import kotlinx.serialization.Serializable
import kotlinx.serialization.encodeToString
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.decodeFromJsonElement
import kotlinx.serialization.json.encodeToJsonElement
import kotlinx.serialization.json.jsonObject
import libXray.DialerController
import libXray.LibXray
import net.yuandev.vpndemo.MainActivity
import java.io.File
import java.util.concurrent.atomic.AtomicBoolean
import java.util.concurrent.atomic.AtomicInteger

@Serializable
data class TunJsonModel(
    val tunDnsIPv4: String? = "1.1.1.1",
    val tunDnsIPv6: String? = "2606:4700:4700::1111",
    val enableIPv6: Boolean? = false
)

@Serializable
data class StartVpnRequestModel(
    val tun: TunJsonModel? = null,
    val pingPort: Int? = 0,
    val pingAuth: String? = "",
    val metricsPort: Int? = 0,
    val coreInvokeText: String? = null
)

@Serializable
data class LibXrayInvokePayloadModel(
    val xrayJson: String? = null
)

@Serializable
data class LibXrayInvokeRequestModel(
    val apiVersion: Int = 2,
    val method: String? = "runXray",
    val payload: LibXrayInvokePayloadModel? = null
)

@Serializable
data class LibXrayInvokeResponseModel(
    val success: Boolean = false,
    val error: String? = null
)

@Serializable
data class XrayEnvModel(
    val tunFd: String = "",
    val assetLocation: String = "",
    val certLocation: String = ""
)

class OneVpnService : VpnService() {
    companion object {
        const val ACTION_START: String = "vpn_start"
        const val ACTION_STOP: String = "vpn_stop"
        const val ACTION_STOP_REQUEST: String = "net.yuandev.vpndemo.VPN_STOP_REQUEST"

        const val IPV4_ADDRESS = "198.18.0.1"
        const val IPV6_ADDRESS = "fc00::1"
        const val ACTION_VPN_STATUS: String = "net.yuandev.vpndemo.VPN_STATUS"
        const val EXTRA_RUNNING: String = "running"
    }

    private val jsonFormat = Json { ignoreUnknownKeys = true }

    @Volatile
    private var tunnel: ParcelFileDescriptor? = null
    private val tunMtu = 1500

    @Volatile
    private var running = false
    private val startGeneration = AtomicInteger(0)
    private val released = AtomicBoolean(true)

    private val scope = CoroutineScope(Dispatchers.IO + SupervisorJob())

    class VPNController : DialerController {
        var vpn: OneVpnService? = null
        override fun protectFd(p0: Long): Boolean {
            val socket = p0.toInt()
            return vpn?.protect(socket) == true
        }
    }

    private var controllerInit = false
    private val controller = VPNController()

    private fun sendStatusBroadcast(running: Boolean) {
        val intent = Intent(ACTION_VPN_STATUS).apply {
            setPackage(packageName)
            putExtra(EXTRA_RUNNING, running)
        }
        sendBroadcast(intent)
    }

    override fun onCreate() {
        super.onCreate()
        val filter = IntentFilter(ACTION_STOP_REQUEST)
        ContextCompat.registerReceiver(
            this,
            object : BroadcastReceiver() {
                override fun onReceive(context: Context?, intent: Intent?) {
                    if (intent?.action == ACTION_STOP_REQUEST) {
                        stopTun()
                    }
                }
            },
            filter,
            ContextCompat.RECEIVER_NOT_EXPORTED,
        )
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (intent?.action == ACTION_STOP) {
            stopTun()
            return START_NOT_STICKY
        }
        if (intent?.action == ACTION_START) {
            if (!running && tunnel == null) {
                startTun(startId)
            }
            return START_NOT_STICKY
        }
        return START_NOT_STICKY
    }

    override fun onDestroy() {
        releaseTun()
        scope.cancel()
        super.onDestroy()
    }

    private fun startTun(startId: Int) {
        if (!released.compareAndSet(true, false)) {
            return
        }
        val generation = startGeneration.incrementAndGet()
        try {
            showNotification(startId)
            val model = readStartRequest()
            runTun(model, generation)
        } catch (e: Exception) {
            failStart(e, generation)
        }
    }

    private fun readStartRequest(): StartVpnRequestModel {
        val runPath = File(this.filesDir.path, "run")
        val file = File(runPath.path, "start.json")
        val data = file.readText()
        return jsonFormat.decodeFromString<StartVpnRequestModel>(data)
    }

    private fun stopTun() {
        if (!releaseTun()) {
            stopForeground(STOP_FOREGROUND_REMOVE)
            sendStatusBroadcast(false)
        }
        stopSelf()
    }

    private fun releaseTun(): Boolean {
        if (!released.compareAndSet(false, true)) {
            return false
        }
        startGeneration.incrementAndGet()
        stopForeground(STOP_FOREGROUND_REMOVE)
        try {
            stopXray()
        } catch (_: Exception) {}
        try {
            LibXray.resetDNS()
        } catch (_: Exception) {}
        try {
            tunnel?.close()
        } catch (_: Exception) {}
        tunnel = null
        controller.vpn = null
        running = false
        sendStatusBroadcast(false)
        return true
    }

    private fun failStart(error: Exception, generation: Int? = null) {
        if (generation != null && generation != startGeneration.get()) {
            return
        }
        releaseTun()
        stopSelf()
    }

    private fun showNotification(startId: Int) {
        val appName = "VPN Demo"
        val channelId = "net.yuandev.vpndemo"
        val channel = NotificationChannel(
            channelId,
            appName,
            NotificationManager.IMPORTANCE_LOW
        )
        val notificationManager = getSystemService(NotificationManager::class.java)
        notificationManager.createNotificationChannel(channel)

        val openIntent = PendingIntent.getActivity(
            this,
            1,
            Intent(this, MainActivity::class.java).apply {
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP)
            },
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
        )
        val stopIntent = PendingIntent.getService(
            this,
            2,
            Intent(this, OneVpnService::class.java).apply {
                action = ACTION_STOP
            },
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
        )

        val notification = Notification.Builder(this, channelId)
            .setContentTitle(appName)
            .setContentText("VPN Service Running")
            .setSmallIcon(android.R.drawable.ic_menu_compass)
            .setContentIntent(openIntent)
            .setOngoing(true)
            .addAction(
                Notification.Action.Builder(
                    null,
                    "Stop",
                    stopIntent
                ).build()
            )
            .build()

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
            startForeground(startId.coerceAtLeast(1), notification, ServiceInfo.FOREGROUND_SERVICE_TYPE_SPECIAL_USE)
        } else {
            startForeground(startId.coerceAtLeast(1), notification)
        }
    }

    private fun runTun(request: StartVpnRequestModel, generation: Int) {
        if (generation != startGeneration.get() || tunnel != null) return

        val builder = Builder()
        val tun = request.tun ?: TunJsonModel()
        builder.addAddress(IPV4_ADDRESS, 32)
            .addRoute("0.0.0.0", 0)
            .setMtu(tunMtu)

        tun.tunDnsIPv4?.let { builder.addDnsServer(it) }
        if (tun.enableIPv6 == true) {
            builder.addAddress(IPV6_ADDRESS, 128).addRoute("::", 0)
            tun.tunDnsIPv6?.let { builder.addDnsServer(it) }
        }

        val establishedTunnel = builder.establish()
            ?: throw IllegalStateException("Failed to establish VPN tunnel")
        if (generation != startGeneration.get()) {
            establishedTunnel.close()
            return
        }
        tunnel = establishedTunnel

        val coreInvokeText = requireNotNull(request.coreInvokeText) { "Missing Xray run request" }
        controller.vpn = this
        tun.tunDnsIPv4?.let { dns ->
            LibXray.setDNS(controller, "$dns:53")
        }

        runXray(coreInvokeText, establishedTunnel, generation)
    }

    private fun initController() {
        if (!controllerInit) {
            LibXray.registerDialerController(controller)
            LibXray.registerListenerController(controller)
            controllerInit = true
        }
    }

    private fun runXray(coreInvokeText: String, establishedTunnel: ParcelFileDescriptor, generation: Int) {
        scope.launch {
            try {
                initController()
                if (generation != startGeneration.get() || tunnel !== establishedTunnel) return@launch

                val result = LibXray.invoke(patchRuntimeEnv(coreInvokeText, establishedTunnel.fd))
                val response = jsonFormat.decodeFromString<LibXrayInvokeResponseModel>(result)
                if (!response.success) {
                    throw IllegalStateException(response.error ?: "Xray invocation failed")
                }

                if (generation != startGeneration.get() || tunnel !== establishedTunnel) {
                    if (tunnel == null) stopXray()
                    return@launch
                }

                running = true
                sendStatusBroadcast(true)
            } catch (e: Exception) {
                failStart(e, generation)
            }
        }
    }

    private fun stopXray() {
        val request = LibXrayInvokeRequestModel(method = "stopXray")
        LibXray.invoke(jsonFormat.encodeToString(request))
    }

    private fun patchRuntimeEnv(requestJson: String, fd: Int): String {
        val request = jsonFormat.decodeFromString<LibXrayInvokeRequestModel>(requestJson)
        val payload = request.payload ?: throw IllegalStateException("runXray payload is empty")
        val xrayJson = payload.xrayJson ?: throw IllegalStateException("xrayJson is empty")

        val root = jsonFormat.parseToJsonElement(xrayJson).jsonObject
        val currentEnv = root["env"]?.let {
            jsonFormat.decodeFromJsonElement<XrayEnvModel>(it)
        } ?: XrayEnvModel()

        val env = currentEnv.copy(tunFd = fd.toString())
        val updated = buildJsonObject {
            root.forEach { (key, value) ->
                if (key != "env") put(key, value)
            }
            put("env", jsonFormat.encodeToJsonElement(env))
        }

        val updatedPayload = payload.copy(xrayJson = jsonFormat.encodeToString(updated))
        return jsonFormat.encodeToString(request.copy(payload = updatedPayload))
    }
}
