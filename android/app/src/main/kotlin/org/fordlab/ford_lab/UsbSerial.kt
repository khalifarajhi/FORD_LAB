package org.fordlab.ford_lab

import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.hardware.usb.UsbConstants
import android.hardware.usb.UsbDevice
import android.hardware.usb.UsbDeviceConnection
import android.hardware.usb.UsbEndpoint
import android.hardware.usb.UsbInterface
import android.hardware.usb.UsbManager
import android.os.Build
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit

/**
 * USB OTG serial link for ELM327 adapters (OBDLink / FTDI / CH340 / CP210x /
 * generic CDC-ACM). Chip-specific line-coding init is done with vendor
 * control transfers; data moves over bulk endpoints.
 */
class UsbSerial(private val context: Context) : ElmLink {
    private val usbManager =
        context.getSystemService(Context.USB_SERVICE) as UsbManager
    private var connection: UsbDeviceConnection? = null
    private var usbInterface: UsbInterface? = null
    private var endpointIn: UsbEndpoint? = null
    private var endpointOut: UsbEndpoint? = null
    private var connectedVendorId: Int = 0
    private val readBuffer = StringBuilder()

    override val isConnected: Boolean
        get() = connection != null

    fun listDevices(): List<Map<String, Any?>> =
        usbManager.deviceList.values.map { device ->
            mapOf(
                "name" to (device.productName ?: device.deviceName),
                "address" to device.deviceName,
                "detail" to "${chipName(device.vendorId)} " +
                    "%04X:%04X".format(device.vendorId, device.productId),
            )
        }

    private fun chipName(vendorId: Int): String = when (vendorId) {
        0x0403 -> "FTDI"
        0x1A86 -> "CH340"
        0x10C4 -> "CP210x"
        0x067B -> "Prolific"
        else -> "USB serial"
    }

    override fun connect(address: String, baudRate: Int) {
        disconnect()
        val device = usbManager.deviceList[address]
            ?: usbManager.deviceList.values.firstOrNull()
            ?: throw IllegalStateException("No USB device found. Plug in the adapter via OTG.")
        if (!usbManager.hasPermission(device)) {
            requestPermissionBlocking(device)
        }
        val conn = usbManager.openDevice(device)
            ?: throw IllegalStateException("Could not open USB device (permission denied?)")

        // Pick the first interface that has bulk IN + OUT endpoints
        // (CDC data interface or vendor serial interface).
        var chosen: UsbInterface? = null
        var epIn: UsbEndpoint? = null
        var epOut: UsbEndpoint? = null
        for (i in 0 until device.interfaceCount) {
            val iface = device.getInterface(i)
            var inEp: UsbEndpoint? = null
            var outEp: UsbEndpoint? = null
            for (e in 0 until iface.endpointCount) {
                val ep = iface.getEndpoint(e)
                if (ep.type == UsbConstants.USB_ENDPOINT_XFER_BULK) {
                    if (ep.direction == UsbConstants.USB_DIR_IN) inEp = ep
                    if (ep.direction == UsbConstants.USB_DIR_OUT) outEp = ep
                }
            }
            if (inEp != null && outEp != null) {
                chosen = iface
                epIn = inEp
                epOut = outEp
                break
            }
        }
        val iface = chosen
            ?: throw IllegalStateException("No bulk serial interface on this USB device")
        if (!conn.claimInterface(iface, true)) {
            conn.close()
            throw IllegalStateException("Could not claim USB interface")
        }
        connection = conn
        connectedVendorId = device.vendorId
        usbInterface = iface
        endpointIn = epIn
        endpointOut = epOut
        initChip(device, conn, baudRate)
    }

    private fun requestPermissionBlocking(device: UsbDevice) {
        val action = "org.fordlab.ford_lab.USB_PERMISSION"
        val latch = CountDownLatch(1)
        var granted = false
        val receiver = object : BroadcastReceiver() {
            override fun onReceive(ctx: Context, intent: Intent) {
                if (intent.action == action) {
                    granted = intent.getBooleanExtra(
                        UsbManager.EXTRA_PERMISSION_GRANTED, false,
                    )
                    latch.countDown()
                }
            }
        }
        val flags = if (Build.VERSION.SDK_INT >= 33) {
            Context.RECEIVER_NOT_EXPORTED
        } else {
            0
        }
        context.registerReceiver(receiver, IntentFilter(action), flags)
        try {
            val pendingIntent = PendingIntent.getBroadcast(
                context, 0, Intent(action).setPackage(context.packageName),
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )
            usbManager.requestPermission(device, pendingIntent)
            if (!latch.await(30, TimeUnit.SECONDS) || !granted) {
                throw IllegalStateException("USB permission not granted")
            }
        } finally {
            try { context.unregisterReceiver(receiver) } catch (_: Exception) {}
        }
    }

    /** Vendor-specific UART initialisation at [baudRate], 8N1. */
    private fun initChip(device: UsbDevice, conn: UsbDeviceConnection, baudRate: Int) {
        when (device.vendorId) {
            0x0403 -> initFtdi(conn, baudRate)
            0x1A86 -> initCh340(conn, baudRate)
            0x10C4 -> initCp210x(conn, baudRate)
            else -> initCdcAcm(conn, baudRate)
        }
    }

    private fun initFtdi(conn: UsbDeviceConnection, baudRate: Int) {
        // FTDI SIO_RESET, purge RX/TX, set baud divisor, 8N1, no flow control.
        conn.controlTransfer(0x40, 0x00, 0x0000, 0, null, 0, 1000) // reset
        conn.controlTransfer(0x40, 0x00, 0x0001, 0, null, 0, 1000) // purge RX
        conn.controlTransfer(0x40, 0x00, 0x0002, 0, null, 0, 1000) // purge TX
        // Divisor for 3 MHz base clock (FT232R): baud = 3000000 / divisor.
        val divisor = (3000000.0 / baudRate).toInt().coerceAtLeast(1)
        conn.controlTransfer(
            0x40, 0x03, divisor and 0xFFFF, (divisor shr 16) and 0xFFFF,
            null, 0, 1000,
        )
        conn.controlTransfer(0x40, 0x04, 0x0008, 0, null, 0, 1000) // 8 data bits
        conn.controlTransfer(0x40, 0x02, 0x0000, 0, null, 0, 1000) // no flow ctl
    }

    private fun initCh340(conn: UsbDeviceConnection, baudRate: Int) {
        // CH340 init sequence (register writes), then baud divisor.
        fun writeReg(reg: Int, value: Int) {
            conn.controlTransfer(0x40, 0x9A, reg, value, null, 0, 1000)
        }
        conn.controlTransfer(0xC0, 0x5F, 0, 0, ByteArray(2), 2, 1000)
        writeReg(0xA1, 0x0000)
        // Baud: factor/divisor pairs for common rates.
        val (factor, divisor) = when (baudRate) {
            9600 -> 0xB202 to 0x0013
            38400 -> 0xD901 to 0x0013
            57600 -> 0x9801 to 0x0013
            115200 -> 0xCC01 to 0x0013
            230400 -> 0xE601 to 0x0013
            500000 -> 0xF401 to 0x0013
            else -> 0xCC01 to 0x0013 // default 115200
        }
        writeReg(0x1312, factor)
        writeReg(0x0F2C, divisor)
        writeReg(0x2518, 0x00C3) // 8N1, enable RX/TX
        conn.controlTransfer(0x40, 0xA4, 0xFFFF, 0, null, 0, 1000)
    }

    private fun initCp210x(conn: UsbDeviceConnection, baudRate: Int) {
        // CP210x: enable UART, set baud, 8N1.
        conn.controlTransfer(0x41, 0x00, 0x0001, 0, null, 0, 1000) // IF enable
        val baudBytes = byteArrayOf(
            (baudRate and 0xFF).toByte(),
            ((baudRate shr 8) and 0xFF).toByte(),
            ((baudRate shr 16) and 0xFF).toByte(),
            ((baudRate shr 24) and 0xFF).toByte(),
        )
        conn.controlTransfer(0x41, 0x1E, 0, 0, baudBytes, 4, 1000) // set baud
        conn.controlTransfer(0x41, 0x03, 0x0800, 0, null, 0, 1000) // 8N1
        conn.controlTransfer(0x41, 0x13, 0x0000, 0, null, 0, 1000) // no flow
    }

    private fun initCdcAcm(conn: UsbDeviceConnection, baudRate: Int) {
        // CDC-ACM SET_LINE_CODING (class request to control interface 0)
        // + SET_CONTROL_LINE_STATE (DTR/RTS on).
        val lineCoding = byteArrayOf(
            (baudRate and 0xFF).toByte(),
            ((baudRate shr 8) and 0xFF).toByte(),
            ((baudRate shr 16) and 0xFF).toByte(),
            ((baudRate shr 24) and 0xFF).toByte(),
            0, // 1 stop bit
            0, // no parity
            8, // 8 data bits
        )
        conn.controlTransfer(0x21, 0x20, 0, 0, lineCoding, 7, 1000)
        conn.controlTransfer(0x21, 0x22, 0x0003, 0, null, 0, 1000)
    }

    override fun transact(command: String, timeoutMs: Int): String {
        val conn = connection ?: throw IllegalStateException("USB not connected")
        val epIn = endpointIn ?: throw IllegalStateException("USB not connected")
        val epOut = endpointOut ?: throw IllegalStateException("USB not connected")

        // Drain stale input.
        val drain = ByteArray(512)
        while (conn.bulkTransfer(epIn, drain, drain.size, 10) > 0) { /* drain */ }
        readBuffer.setLength(0)

        val payload = (command + "\r").toByteArray(Charsets.US_ASCII)
        val written = conn.bulkTransfer(epOut, payload, payload.size, 1000)
        if (written < 0) throw IllegalStateException("USB write failed")

        val deadline = System.currentTimeMillis() + timeoutMs
        val chunk = ByteArray(512)
        while (System.currentTimeMillis() < deadline) {
            val remaining = (deadline - System.currentTimeMillis()).toInt()
            val read = conn.bulkTransfer(epIn, chunk, chunk.size, remaining)
            if (read > 0) {
                // FTDI prepends 2 modem-status bytes per packet.
                val skip = if (isFtdi() && read >= 2) 2 else 0
                readBuffer.append(String(chunk, skip, read - skip, Charsets.US_ASCII))
                if (readBuffer.contains('>')) break
            } else if (read < 0) {
                break
            }
        }
        return readBuffer.toString()
    }

    private fun isFtdi(): Boolean = connectedVendorId == 0x0403

    override fun disconnect() {
        try {
            usbInterface?.let { connection?.releaseInterface(it) }
        } catch (_: Exception) {}
        try { connection?.close() } catch (_: Exception) {}
        connection = null
        usbInterface = null
        endpointIn = null
        endpointOut = null
    }
}
