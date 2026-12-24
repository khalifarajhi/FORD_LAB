import 'package:flutter/services.dart';

/// How the phone talks to the ELM327 adapter.
enum TransportType { mock, bluetoothSpp, usbSerial }

/// CAN bus the target module lives on.
enum BusSpeed {
  /// High-speed CAN, 500 kbit/s (ELM327 protocol 6, 11-bit IDs).
  hsCan500k,

  /// Medium-speed CAN, 125 kbit/s (ELM327 protocol 7 variant via ATSP7 +
  /// custom baud divisor on clones that support it; see Elm327.init).
  msCan125k,

  /// Let the ELM327 auto-detect (ATSP0).
  auto,
}

class TransportConfig {
  const TransportConfig({
    required this.type,
    this.address,
    this.baudRate = 115200,
    this.timeout = const Duration(seconds: 3),
  });

  final TransportType type;

  /// Bluetooth MAC address, or USB device name (e.g. /dev/bus/usb/001/002).
  final String? address;
  final int baudRate;
  final Duration timeout;
}

class TransportDevice {
  const TransportDevice({
    required this.name,
    required this.address,
    required this.type,
    this.detail,
  });

  final String name;
  final String address;
  final TransportType type;

  /// e.g. "FTDI 0403:6001" for USB, "bonded" for Bluetooth.
  final String? detail;

  @override
  String toString() => '$name ($address)${detail == null ? '' : ' — $detail'}';
}

class TransportException implements Exception {
  TransportException(this.message);
  final String message;
  @override
  String toString() => 'TransportException: $message';
}

/// Unified byte-stream transport to an ELM327 adapter.
///
/// The unit of exchange is one ELM327 command: [transact] sends
/// `command + '\r'` and returns everything the adapter printed up to and
/// including the `>` prompt (or until [timeout]).
abstract class VehicleTransport {
  TransportType get type;
  bool get isConnected;

  Future<void> connect(TransportConfig config);
  Future<void> disconnect();

  /// Sends one command and returns the raw adapter response text.
  Future<String> transact(
    String command, {
    Duration timeout = const Duration(seconds: 3),
  });
}

/// Real transport backed by the native Kotlin bridge
/// (MethodChannel `org.fordlab/transport`): Bluetooth SPP + USB serial.
class MethodChannelTransport implements VehicleTransport {
  MethodChannelTransport([MethodChannel? channel])
      : _channel = channel ?? const MethodChannel('org.fordlab/transport');

  final MethodChannel _channel;
  TransportType _type = TransportType.bluetoothSpp;
  bool _connected = false;

  @override
  TransportType get type => _type;

  @override
  bool get isConnected => _connected;

  Future<String> ping() async {
    final r = await _channel.invokeMethod<String>('ping');
    return r ?? '';
  }

  Future<List<TransportDevice>> listBluetoothDevices() async {
    final raw = await _channel.invokeListMethod<dynamic>(
      'listBluetoothDevices',
    );
    return _parseDevices(raw, TransportType.bluetoothSpp);
  }

  Future<List<TransportDevice>> listUsbDevices() async {
    final raw = await _channel.invokeListMethod<dynamic>('listUsbDevices');
    return _parseDevices(raw, TransportType.usbSerial);
  }

  List<TransportDevice> _parseDevices(
    List<dynamic>? raw,
    TransportType type,
  ) {
    if (raw == null) return const [];
    return raw.map((dynamic e) {
      final m = Map<String, dynamic>.from(e as Map);
      return TransportDevice(
        name: (m['name'] as String?) ?? 'Unknown',
        address: (m['address'] as String?) ?? '',
        type: type,
        detail: m['detail'] as String?,
      );
    }).toList();
  }

  @override
  Future<void> connect(TransportConfig config) async {
    _type = config.type;
    try {
      final ok = switch (config.type) {
        TransportType.bluetoothSpp => await _channel.invokeMethod<bool>(
            'connectBluetooth',
            {'address': config.address},
          ),
        TransportType.usbSerial => await _channel.invokeMethod<bool>(
            'connectUsb',
            {'deviceName': config.address, 'baudRate': config.baudRate},
          ),
        TransportType.mock =>
          throw TransportException('Use MockTransport for mock mode'),
      };
      _connected = ok ?? false;
      if (!_connected) {
        throw TransportException('Native connect returned false');
      }
    } on PlatformException catch (e) {
      _connected = false;
      throw TransportException(e.message ?? e.code);
    }
  }

  @override
  Future<void> disconnect() async {
    try {
      await _channel.invokeMethod<bool>('disconnect');
    } on PlatformException {
      // Best effort: the link may already be gone.
    }
    _connected = false;
  }

  @override
  Future<String> transact(
    String command, {
    Duration timeout = const Duration(seconds: 3),
  }) async {
    if (!_connected) throw TransportException('Not connected');
    try {
      final r = await _channel.invokeMethod<String>('transact', {
        'command': command,
        'timeoutMs': timeout.inMilliseconds,
      });
      return r ?? '';
    } on PlatformException catch (e) {
      throw TransportException(e.message ?? e.code);
    }
  }
}
