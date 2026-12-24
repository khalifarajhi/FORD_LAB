import 'dart:math';

import '../models/hex.dart';
import 'as_built_codec.dart';
import 'iso_tp.dart';
import 'vehicle_transport.dart';

/// Simulated ELM327 + Ford modules, so the UI and tests work with no
/// hardware. Speaks the same raw-frame protocol as the real adapter path
/// (ATH1/ATCAF0): requests arrive as ISO-TP frames, responses are printed
/// as `7E8...` lines ending with the `>` prompt. Multi-frame responses
/// wait for a flow-control frame (30 00 00), exactly like a real ECU.
class MockTransport implements VehicleTransport {
  MockTransport({this.vin = '1FTFW1E84MFA12345'});

  final String vin;
  bool _connected = false;
  int _headerId = 0x7E0;
  int _receiveId = 0x7E8;
  final Random _rng = Random(42);
  List<List<int>> _pendingResponseFrames = [];
  bool _securityUnlocked = false;
  final Map<String, List<int>> _asBuiltStore = {};

  @override
  TransportType get type => TransportType.mock;

  @override
  bool get isConnected => _connected;

  @override
  Future<void> connect(TransportConfig config) async {
    _connected = true;
    _seedAsBuilt();
  }

  @override
  Future<void> disconnect() async {
    _connected = false;
  }

  void _seedAsBuilt() {
    // BCM (726) sample blocks + PCM (7E0) block 1.
    _asBuiltStore['726:1'] = [0x01, 0x02, 0x03, 0x04, 0x05, 0x06];
    _asBuiltStore['726:2'] = [0x0A, 0x0B, 0x0C, 0x0D];
    _asBuiltStore['726:3'] = [0xFF, 0x00, 0x11, 0x22, 0x33, 0x44, 0x55];
    _asBuiltStore['7E0:1'] = [0x10, 0x20, 0x30, 0x40];
    // Language & Region demo data: US-market car.
    // APIM 7D0 block 2: 7D0-02-01 5553 0104 C0.. ("US" country code).
    _asBuiltStore['7D0:2'] = [0x55, 0x53, 0x01, 0x04, 0xC0, 0x00, 0x00];
    // IPC 720 block 4: country pair "US" (55 53) inside the block.
    _asBuiltStore['720:4'] = [0x00, 0x00, 0x00, 0x00, 0x00, 0x55, 0x53, 0x00];
    // ACM 727 block 4: 727-04-01 x0xx (NA tuner) .... xx5553xx ("US").
    _asBuiltStore['727:4'] = [0x00, 0x01, 0x00, 0x00, 0x00, 0x55, 0x53, 0x00];
  }

  @override
  Future<String> transact(
    String command, {
    Duration timeout = const Duration(seconds: 3),
  }) async {
    if (!_connected) throw TransportException('Mock not connected');
    final cmd = command.trim().toUpperCase().replaceAll(' ', '');
    await Future<void>.delayed(const Duration(milliseconds: 5));

    if (cmd.startsWith('AT')) return _atCommand(cmd);

    // Data frame from the engine (PCI + payload).
    final frameData = hexToBytes(cmd);
    if (frameData.isEmpty) return '?\r>';
    final pci = frameData[0] >> 4;

    if (pci == 0x3) {
      // Flow control: release the next chunk of a multi-frame response.
      return _drainResponse();
    }

    // Reassemble the request (single or multi-frame) into a buffer.
    _requestBuffer.addAll(_stripPci(frameData));
    final expected = _requestExpectedLength(frameData);
    if (expected != null) _requestTotal = expected;
    if (_requestBuffer.length < _requestTotal) {
      // Ask for flow control like a real ECU would.
      return '${_idHex(_receiveId)}300000\r>';
    }
    final request = List<int>.of(_requestBuffer);
    _requestBuffer.clear();
    _requestTotal = 0;

    final response = _handleUds(request);
    if (response == null) return 'NO DATA\r>';
    _pendingResponseFrames = isoTpEncode(response);
    return _drainResponse(firstOnly: true);
  }

  final List<int> _requestBuffer = [];
  int _requestTotal = 0;

  int? _requestExpectedLength(List<int> frameData) {
    final pci = frameData[0] >> 4;
    if (pci == 0x0) return frameData[0] & 0x0F;
    if (pci == 0x1 && frameData.length >= 2) {
      return ((frameData[0] & 0x0F) << 8) | frameData[1];
    }
    return null;
  }

  List<int> _stripPci(List<int> frameData) {
    final pci = frameData[0] >> 4;
    if (pci == 0x0) {
      final len = frameData[0] & 0x0F;
      return frameData.sublist(1, 1 + len);
    }
    if (pci == 0x1) return frameData.sublist(2);
    return frameData.sublist(1); // consecutive
  }

  String _idHex(int id) => id.toRadixString(16).toUpperCase().padLeft(3, '0');

  String _drainResponse({bool firstOnly = false}) {
    if (_pendingResponseFrames.isEmpty) return 'NO DATA\r>';
    final out = StringBuffer();
    if (firstOnly && _pendingResponseFrames.length > 1) {
      // Send first frame only; wait for flow control for the rest.
      out.write('${_idHex(_receiveId)}'
          '${bytesToHex(_pendingResponseFrames.removeAt(0))}\r');
    } else {
      while (_pendingResponseFrames.isNotEmpty) {
        out.write('${_idHex(_receiveId)}'
            '${bytesToHex(_pendingResponseFrames.removeAt(0))}\r');
      }
    }
    out.write('>');
    return out.toString();
  }

  String _atCommand(String cmd) {
    if (cmd == 'ATZ') return '\rELM327 v1.5 (MOCK)\r>';
    if (cmd == 'ATI') return 'ELM327 v1.5 (MOCK)\r>';
    if (cmd.startsWith('ATSH')) {
      _headerId = int.parse(cmd.substring(4), radix: 16);
      return 'OK\r>';
    }
    if (cmd.startsWith('ATCRA')) {
      _receiveId = int.parse(cmd.substring(5), radix: 16);
      return 'OK\r>';
    }
    if (cmd.startsWith('ATSP') ||
        cmd.startsWith('ATPB') ||
        cmd.startsWith('ATST') ||
        cmd == 'ATE0' ||
        cmd == 'ATL0' ||
        cmd == 'ATS0' ||
        cmd == 'ATH1' ||
        cmd == 'ATCAF0') {
      return 'OK\r>';
    }
    return 'OK\r>';
  }

  String get _moduleKey =>
      _headerId.toRadixString(16).toUpperCase().padLeft(3, '0');

  List<int>? _handleUds(List<int> req) {
    if (req.isEmpty) return null;
    final service = req[0];
    switch (service) {
      case 0x10: // DiagnosticSessionControl
        return [0x50, req.length > 1 ? req[1] : 0x01, 0x00, 0x32, 0x01, 0xF4];
      case 0x3E: // TesterPresent
        return [0x7E, 0x00];
      case 0x11: // ECUReset
        return [0x51, req.length > 1 ? req[1] : 0x01];
      case 0x27: // SecurityAccess — mock accepts any key.
        final level = req.length > 1 ? req[1] : 0x01;
        if (level.isOdd) {
          if (_securityUnlocked) return [0x67, level, 0, 0, 0, 0];
          return [0x67, level, 0x12, 0x34, 0x56, 0x78];
        }
        _securityUnlocked = true;
        return [0x67, level];
      case 0x22: // ReadDataByIdentifier
        return _readDid(req);
      case 0x2E: // WriteDataByIdentifier
        return _writeDid(req);
      case 0x19: // ReadDTCInformation
        return [
          0x59, 0x02, 0x8F, // status availability mask
          0x01, 0x33, 0x00, 0x2F, // P0133-00 confirmed-ish
          0x04, 0x20, 0x00, 0x08, // P0420-00
          0xC1, 0x00, 0x00, 0x0C, // U0100-00
        ];
      case 0x14: // ClearDiagnosticInformation
        return [0x54];
      case 0x31: // RoutineControl
        return [0x71, req[1], req[2], req[3], 0x00];
      case 0x2F: // IOControl
        return [0x6F, req[1], req[2], req[3]];
      case 0x01: // OBD-II mode 01
        return _obd(req);
      default:
        return [0x7F, service, 0x11]; // service not supported
    }
  }

  List<int> _readDid(List<int> req) {
    if (req.length < 3) return [0x7F, 0x22, 0x13];
    final did = (req[1] << 8) | req[2];
    List<int> data;
    switch (did) {
      case 0xF190:
        data = vin.codeUnits;
      case 0xF188:
        data = 'ML3A-14C204-AA'.codeUnits;
      case 0xF18C:
        data = 'MOCK123456'.codeUnits;
      case 0x1E1C: // TFT ~ 82 °C => (82+40)*16 = 1952
        final raw = 1952 + _rng.nextInt(32);
        data = [(raw >> 8) & 0xFF, raw & 0xFF];
      case 0x0500: // ECT 91 °C
        data = [91 + 40];
      case 0x4012: // Battery 12.6 V in mV
        final mv = 12600 + _rng.nextInt(200);
        data = [(mv >> 8) & 0xFF, mv & 0xFF];
      default:
        if (did >= 0xDE01 && did <= 0xDEFF) {
          final index = did - 0xDE00;
          final stored = _asBuiltStore['$_moduleKey:$index'];
          if (stored == null) return [0x7F, 0x22, 0x31]; // out of range
          data = [...stored, asBuiltChecksum(index, stored)];
        } else {
          return [0x7F, 0x22, 0x31];
        }
    }
    return [0x62, req[1], req[2], ...data];
  }

  List<int> _writeDid(List<int> req) {
    if (req.length < 4) return [0x7F, 0x2E, 0x13];
    final did = (req[1] << 8) | req[2];
    if (did >= 0xDE01 && did <= 0xDEFF) {
      if (!_securityUnlocked) return [0x7F, 0x2E, 0x33];
      final index = did - 0xDE00;
      final payload = req.sublist(3);
      if (!verifyAsBuiltChecksum(index, payload)) {
        return [0x7F, 0x2E, 0x31];
      }
      _asBuiltStore['$_moduleKey:$index'] =
          payload.sublist(0, payload.length - 1);
      return [0x6E, req[1], req[2]];
    }
    return [0x6E, req[1], req[2]];
  }

  List<int> _obd(List<int> req) {
    if (req.length < 2) return [0x7F, 0x01, 0x13];
    final pid = req[1];
    List<int> data;
    switch (pid) {
      case 0x0C: // RPM ~750 idle
        final raw = 750 * 4 + _rng.nextInt(80);
        data = [(raw >> 8) & 0xFF, raw & 0xFF];
      case 0x0D:
        data = [0];
      case 0x05:
        data = [91 + 40];
      case 0x0F:
        data = [38 + 40];
      case 0x11:
        data = [36]; // ~14%
      case 0x2F:
        data = [160]; // ~63%
      case 0x42:
        final mv = 13800 + _rng.nextInt(200);
        data = [(mv >> 8) & 0xFF, mv & 0xFF];
      default:
        return [0x7F, 0x01, 0x12];
    }
    return [0x41, pid, ...data];
  }
}
