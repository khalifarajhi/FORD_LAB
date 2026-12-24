package org.fordlab.ford_lab

import android.annotation.SuppressLint
import android.bluetooth.BluetoothAdapter
import android.bluetooth.BluetoothManager
import android.bluetooth.BluetoothSocket
import android.content.Context
import java.io.InputStream
import java.io.OutputStream
import java.util.UUID

/** Bluetooth Classic SPP link to an ELM327 adapter. */
class BluetoothSpp(private val context: Context) : ElmLink {
    private var socket: BluetoothSocket? = null
    private var input: InputStream? = null
    private var output: OutputStream? = null

    override val isConnected: Boolean
        get() = socket?.isConnected == true

    @SuppressLint("MissingPermission")
    fun bondedDevices(): List<Map<String, Any?>> {
        val adapter = adapter() ?: return emptyList()
        return adapter.bondedDevices.map { device ->
            mapOf(
                "name" to (device.name ?: "Unknown"),
                "address" to device.address,
                "detail" to "bonded",
            )
        }
    }

    @SuppressLint("MissingPermission")
    override fun connect(address: String, baudRate: Int) {
        disconnect()
        val adapter = adapter() ?: throw IllegalStateException("No Bluetooth adapter")
        val device = adapter.getRemoteDevice(address)
        // Standard SPP service UUID used by ELM327 adapters.
        val sppUuid = UUID.fromString("00001101-0000-1000-8000-00805F9B34FB")
        val sock = device.createRfcommSocketToServiceRecord(sppUuid)
        adapter.cancelDiscovery()
        sock.connect()
        socket = sock
        input = sock.inputStream
        output = sock.outputStream
    }

    override fun transact(command: String, timeoutMs: Int): String {
        val inp = input ?: throw IllegalStateException("Bluetooth not connected")
        val out = output ?: throw IllegalStateException("Bluetooth not connected")
        // Drain stale bytes.
        while (inp.available() > 0) inp.read()
        out.write((command + "\r").toByteArray(Charsets.US_ASCII))
        out.flush()
        return readUntilPrompt({ inp.available() }, { inp.read() }, timeoutMs)
    }

    override fun disconnect() {
        try { input?.close() } catch (_: Exception) {}
        try { output?.close() } catch (_: Exception) {}
        try { socket?.close() } catch (_: Exception) {}
        input = null
        output = null
        socket = null
    }

    private fun adapter(): BluetoothAdapter? {
        val manager = context.getSystemService(Context.BLUETOOTH_SERVICE) as? BluetoothManager
        return manager?.adapter
    }
}

/** Common contract for ELM327 links (Bluetooth SPP / USB serial). */
interface ElmLink {
    val isConnected: Boolean
    fun connect(address: String, baudRate: Int)
    fun transact(command: String, timeoutMs: Int): String
    fun disconnect()
}

/** Reads bytes until the ELM327 '>' prompt or [timeoutMs] elapses. */
fun readUntilPrompt(available: () -> Int, read: () -> Int, timeoutMs: Int): String {
    val sb = StringBuilder()
    val deadline = System.currentTimeMillis() + timeoutMs
    while (System.currentTimeMillis() < deadline) {
        if (available() > 0) {
            val b = read()
            if (b < 0) break
            sb.append(b.toChar())
            if (b == '>'.code) break
        } else {
            Thread.sleep(5)
        }
    }
    return sb.toString()
}
