import '../models/hex.dart';
import 'iso_tp.dart';
import 'vehicle_transport.dart';

/// ELM327 adapter driver on top of a [VehicleTransport].
///
/// Configuration used by FORD_LAB (raw-frame mode, we do ISO-TP ourselves):
///   ATZ reset, ATE0 echo off, ATL0 linefeeds off, ATS0 spaces off,
///   ATH1 headers on, ATCAF0 CAN auto-formatting off,
///   ATSP6 HS-CAN 500k 11-bit / ATSP7 MS-CAN variant, ATST response timeout.
class Elm327 {
  Elm327(this.transport);

  final VehicleTransport transport;
  String? adapterId;
  BusSpeed _bus = BusSpeed.auto;
  int? _headerId;
  int? _receiveId;

  bool get isConnected => transport.isConnected;

  Future<String> command(
    String cmd, {
    Duration timeout = const Duration(seconds: 3),
  }) async {
    final raw = await transport.transact(cmd, timeout: timeout);
    return raw.replaceAll('>', '').trim();
  }

  /// Full adapter initialisation. Returns the adapter ID string (ATI).
  Future<String> init({BusSpeed bus = BusSpeed.hsCan500k}) async {
    // ATZ can take a while on clones; ignore its banner content.
    await command('ATZ', timeout: const Duration(seconds: 5));
    await command('ATE0');
    await command('ATL0');
    await command('ATS0');
    await command('ATH1');
    await command('ATCAF0');
    // Response timeout: ATST is in 4 ms units; 0x64 = 400 ms per frame wait.
    await command('ATST64');
    adapterId = (await command('ATI')).split('\n').first.trim();
    await setBus(bus);
    return adapterId ?? 'ELM327';
  }

  Future<void> setBus(BusSpeed bus) async {
    if (bus == _bus) return;
    switch (bus) {
      case BusSpeed.hsCan500k:
        await command('ATSP6'); // ISO 15765-4 CAN 11-bit / 500 kbit/s
      case BusSpeed.msCan125k:
        // Protocol 7 is 29-bit/500k on a stock ELM327; Ford MS-CAN is
        // 11-bit/125k. Many Ford-capable adapters (OBDLink, STN, good
        // clones with an MS-CAN switch) accept ATSP7 + baud divisor
        // settings, or expose MS-CAN after flipping the HS/MS switch.
        // We try the common recipe and let the user verify on hardware.
        await command('ATSP7');
        await command('ATPB C101'); // STN/OBDLink-style baud divisor (125k)
      case BusSpeed.auto:
        await command('ATSP0');
    }
    _bus = bus;
    _headerId = null;
    _receiveId = null;
  }

  /// Selects the module: ATSH sets the request CAN ID, ATCRA filters
  /// responses to the module's response ID.
  Future<void> selectModule({
    required int requestId,
    required int responseId,
    required BusSpeed bus,
  }) async {
    await setBus(bus);
    if (_headerId != requestId) {
      await command(
        'ATSH${requestId.toRadixString(16).toUpperCase().padLeft(3, '0')}',
      );
      _headerId = requestId;
    }
    if (_receiveId != responseId) {
      await command(
        'ATCRA${responseId.toRadixString(16).toUpperCase().padLeft(3, '0')}',
      );
      _receiveId = responseId;
    }
  }

  /// Sends one raw CAN frame payload (PCI byte included, ATCAF0 mode)
  /// and returns the frames printed in reply.
  Future<List<CanFrame>> sendFrame(
    List<int> framePayload, {
    Duration timeout = const Duration(seconds: 3),
  }) async {
    final raw = await command(bytesToHex(framePayload), timeout: timeout);
    if (raw.contains('NO DATA')) return const [];
    if (raw.contains('CAN ERROR') || raw.contains('BUS ERROR')) {
      throw TransportException('ELM327 reported: $raw');
    }
    return parseElmResponse(raw);
  }
}
