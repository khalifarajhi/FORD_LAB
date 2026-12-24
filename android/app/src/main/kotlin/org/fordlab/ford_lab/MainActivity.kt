package org.fordlab.ford_lab

import android.Manifest
import android.content.pm.PackageManager
import android.os.Build
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.Executors

/**
 * Native bridge for FORD_LAB.
 *
 * MethodChannel `org.fordlab/transport`:
 *  - ping() -> "FORD_LAB_NATIVE_READY"
 *  - listBluetoothDevices() / listUsbDevices() -> [{name, address, detail}]
 *  - connectBluetooth(address) / connectUsb(deviceName, baudRate) -> bool
 *  - transact(command, timeoutMs) -> raw ELM327 response text (until '>')
 *  - disconnect() -> bool
 *
 * All blocking I/O runs on a single background thread so commands stay
 * strictly ordered (ELM327 is a half-duplex request/response device).
 */
class MainActivity : FlutterActivity() {
    private val channelName = "org.fordlab/transport"
    private val ioExecutor = Executors.newSingleThreadExecutor()
    private lateinit var bluetooth: BluetoothSpp
    private lateinit var usb: UsbSerial
    private var activeLink: ElmLink? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        bluetooth = BluetoothSpp(this)
        usb = UsbSerial(this)
        requestBluetoothPermissions()

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "ping" -> result.success("FORD_LAB_NATIVE_READY")
                    "listBluetoothDevices" -> runIo(result) {
                        requestBluetoothPermissions()
                        bluetooth.bondedDevices()
                    }
                    "listUsbDevices" -> runIo(result) { usb.listDevices() }
                    "connectBluetooth" -> runIo(result) {
                        requestBluetoothPermissions()
                        val address = call.argument<String>("address")
                            ?: throw IllegalArgumentException("address missing")
                        activeLink?.disconnect()
                        bluetooth.connect(address, 115200)
                        activeLink = bluetooth
                        true
                    }
                    "connectUsb" -> runIo(result) {
                        val deviceName = call.argument<String>("deviceName") ?: ""
                        val baudRate = call.argument<Int>("baudRate") ?: 115200
                        activeLink?.disconnect()
                        usb.connect(deviceName, baudRate)
                        activeLink = usb
                        true
                    }
                    "transact" -> runIo(result) {
                        val link = activeLink
                            ?: throw IllegalStateException("Not connected")
                        val command = call.argument<String>("command") ?: ""
                        val timeoutMs = call.argument<Int>("timeoutMs") ?: 3000
                        link.transact(command, timeoutMs)
                    }
                    "disconnect" -> runIo(result) {
                        activeLink?.disconnect()
                        activeLink = null
                        true
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun runIo(result: MethodChannel.Result, block: () -> Any?) {
        ioExecutor.execute {
            try {
                val value = block()
                runOnUiThread { result.success(value) }
            } catch (e: Exception) {
                runOnUiThread {
                    result.error("TRANSPORT_ERROR", e.message ?: e.toString(), null)
                }
            }
        }
    }

    private fun requestBluetoothPermissions() {
        if (Build.VERSION.SDK_INT < 31) return
        val needed = arrayOf(
            Manifest.permission.BLUETOOTH_CONNECT,
            Manifest.permission.BLUETOOTH_SCAN,
        ).filter {
            ContextCompat.checkSelfPermission(this, it) !=
                PackageManager.PERMISSION_GRANTED
        }
        if (needed.isNotEmpty()) {
            runOnUiThread {
                ActivityCompat.requestPermissions(this, needed.toTypedArray(), 1001)
            }
        }
    }

    override fun onDestroy() {
        activeLink?.disconnect()
        ioExecutor.shutdownNow()
        super.onDestroy()
    }
}
