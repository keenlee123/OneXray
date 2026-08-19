package net.yuandev.vpndemo.vpn

import android.content.Context
import android.content.Intent
import android.net.VpnService
import androidx.core.content.ContextCompat
import java.io.File
import java.net.InetAddress
import java.net.NetworkInterface
import java.net.SocketException

object VpnController {
    private const val startSnapshotRelativePath = "run/start.json"
    private val vpnAddresses by lazy {
        setOf(
            InetAddress.getByName(OneVpnService.IPV4_ADDRESS),
            InetAddress.getByName(OneVpnService.IPV6_ADDRESS),
        )
    }

    enum class StartResult {
        STARTED,
        MISSING_START_SNAPSHOT,
        NEED_PERMISSION,
        FAILED,
    }

    fun readVpnRunning(context: Context): Boolean {
        try {
            val interfaces = NetworkInterface.getNetworkInterfaces() ?: return false
            while (interfaces.hasMoreElements()) {
                val networkInterface = interfaces.nextElement()
                if (!networkInterface.name.startsWith("tun") || !networkInterface.isUp) {
                    continue
                }
                val addresses = networkInterface.inetAddresses
                while (addresses.hasMoreElements()) {
                    val addr = addresses.nextElement()
                    if (vpnAddresses.any { it == addr }) {
                        return true
                    }
                }
            }
        } catch (_: SocketException) {
            return false
        }
        return false
    }

    fun hasStartSnapshot(context: Context): Boolean =
        File(context.filesDir, startSnapshotRelativePath).isFile

    fun startVpn(context: Context): Boolean {
        return try {
            val intent = Intent(context, OneVpnService::class.java).apply {
                action = OneVpnService.ACTION_START
            }
            ContextCompat.startForegroundService(context, intent)
            true
        } catch (error: Exception) {
            false
        }
    }

    fun stopVpn(context: Context): Boolean {
        return try {
            context.sendBroadcast(
                Intent(OneVpnService.ACTION_STOP_REQUEST).setPackage(context.packageName)
            )
            true
        } catch (error: Exception) {
            false
        }
    }
}
