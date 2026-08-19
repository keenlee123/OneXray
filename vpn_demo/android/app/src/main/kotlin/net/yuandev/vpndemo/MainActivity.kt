package net.yuandev.vpndemo

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.net.VpnService
import android.os.Build
import android.os.Bundle
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import libXray.LibXray
import net.yuandev.vpndemo.pigeon.BridgeFlutterApi
import net.yuandev.vpndemo.pigeon.BridgeHostApi
import net.yuandev.vpndemo.pigeon.NativeVpnCommandResult
import net.yuandev.vpndemo.pigeon.NativeVpnCommandState
import net.yuandev.vpndemo.pigeon.PlatformPermissionKind
import net.yuandev.vpndemo.pigeon.PlatformPermissionResult
import net.yuandev.vpndemo.pigeon.PlatformPermissionState
import net.yuandev.vpndemo.pigeon.VpnStatus
import net.yuandev.vpndemo.vpn.OneVpnService
import net.yuandev.vpndemo.vpn.VpnController

class MainActivity : FlutterActivity(), BridgeHostApi {

    private var flutterApi: BridgeFlutterApi? = null
    private var vpnStatusReceiver: BroadcastReceiver? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate()
        registerVpnStatusReceiver()
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        flutterApi = BridgeFlutterApi(flutterEngine.dartExecutor.binaryMessenger)
        BridgeHostApi.setUp(flutterEngine.dartExecutor.binaryMessenger, this)
    }

    private fun registerVpnStatusReceiver() {
        if (vpnStatusReceiver != null) return
        vpnStatusReceiver = object : BroadcastReceiver() {
            override fun onReceive(context: Context?, intent: Intent?) {
                if (intent?.action == OneVpnService.ACTION_VPN_STATUS) {
                    val running = intent.getBooleanExtra(OneVpnService.EXTRA_RUNNING, false)
                    val status = if (running) VpnStatus.CONNECTED else VpnStatus.DISCONNECTED
                    flutterApi?.vpnStatusChanged(status) {}
                }
            }
        }
        val filter = IntentFilter(OneVpnService.ACTION_VPN_STATUS)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            registerReceiver(vpnStatusReceiver, filter, RECEIVER_NOT_EXPORTED)
        } else {
            registerReceiver(vpnStatusReceiver, filter)
        }
    }

    override fun onDestroy() {
        vpnStatusReceiver?.let {
            try { unregisterReceiver(it) } catch (_: Exception) {}
        }
        vpnStatusReceiver = null
        super.onDestroy()
    }

    // BridgeHostApi Implementation
    override fun getTunFilesDir(callback: (Result<String>) -> Unit) {
        callback(Result.success(filesDir.path))
    }

    override fun readVpnStatus(callback: (Result<NativeVpnCommandResult>) -> Unit) {
        val running = VpnController.readVpnRunning(this)
        val status = if (running) VpnStatus.CONNECTED else VpnStatus.DISCONNECTED
        flutterApi?.vpnStatusChanged(status) {}
        callback(Result.success(NativeVpnCommandResult(
            state = NativeVpnCommandState.SUCCESS,
            permission = queryPermission()
        )))
    }

    override fun startVpn(callback: (Result<NativeVpnCommandResult>) -> Unit) {
        val prep = VpnService.prepare(this)
        if (prep != null) {
            callback(Result.success(NativeVpnCommandResult(
                state = NativeVpnCommandState.WAITING_FOR_PLATFORM_PERMISSION,
                permission = PlatformPermissionResult(
                    kind = PlatformPermissionKind.ANDROID_VPN,
                    state = PlatformPermissionState.AWAITING_USER_APPROVAL
                )
            )))
            return
        }

        val started = VpnController.startVpn(this)
        if (started) {
            flutterApi?.vpnStatusChanged(VpnStatus.CONNECTING) {}
            callback(Result.success(NativeVpnCommandResult(
                state = NativeVpnCommandState.SUCCESS,
                permission = queryPermission()
            )))
        } else {
            callback(Result.success(NativeVpnCommandResult(
                state = NativeVpnCommandState.FAILED,
                message = "Failed to start VPN service"
            )))
        }
    }

    override fun stopVpn(callback: (Result<NativeVpnCommandResult>) -> Unit) {
        flutterApi?.vpnStatusChanged(VpnStatus.DISCONNECTING) {}
        val stopped = VpnController.stopVpn(this)
        callback(Result.success(NativeVpnCommandResult(
            state = if (stopped) NativeVpnCommandState.SUCCESS else NativeVpnCommandState.FAILED
        )))
    }

    override fun invoke(requestJson: String, callback: (Result<String>) -> Unit) {
        try {
            val response = LibXray.invoke(requestJson)
            callback(Result.success(response))
        } catch (e: Exception) {
            callback(Result.failure(e))
        }
    }

    override fun queryPlatformPermission(callback: (Result<PlatformPermissionResult>) -> Unit) {
        callback(Result.success(queryPermission()))
    }

    override fun requestPlatformPermission(callback: (Result<PlatformPermissionResult>) -> Unit) {
        val prep = VpnService.prepare(this)
        if (prep != null) {
            startActivityForResult(prep, 1001)
            callback(Result.success(PlatformPermissionResult(
                kind = PlatformPermissionKind.ANDROID_VPN,
                state = PlatformPermissionState.AWAITING_USER_APPROVAL
            )))
        } else {
            callback(Result.success(PlatformPermissionResult(
                kind = PlatformPermissionKind.ANDROID_VPN,
                state = PlatformPermissionState.GRANTED
            )))
        }
    }

    private fun queryPermission(): PlatformPermissionResult {
        val prep = VpnService.prepare(this)
        return if (prep == null) {
            PlatformPermissionResult(
                kind = PlatformPermissionKind.ANDROID_VPN,
                state = PlatformPermissionState.GRANTED
            )
        } else {
            PlatformPermissionResult(
                kind = PlatformPermissionKind.ANDROID_VPN,
                state = PlatformPermissionState.AWAITING_USER_APPROVAL
            )
        }
    }
}
