import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../core/data/ford_modules.dart';
import '../core/services/elm327.dart';
import '../core/services/ford_uds_engine.dart';
import '../core/services/mock_transport.dart';
import '../core/services/vehicle_transport.dart';

/// App-wide state: connection, module profiles, traffic log.
class FordLabController extends ChangeNotifier {
  VehicleTransport? _transport;
  Elm327? elm;
  FordUdsEngine? engine;
  MethodChannelTransport? _native;

  List<FordModule> modules = builtinModules;
  bool connected = false;
  bool connecting = false;
  String? adapterId;
  String? connectionLabel;
  String? lastError;
  final List<String> trafficLog = [];

  /// Modules whose As-Built backup has been exported this session.
  final Set<String> backupExportedFor = {};

  MethodChannelTransport get native => _native ??= MethodChannelTransport();

  Future<void> loadProfiles() async {
    try {
      final text =
          await rootBundle.loadString('assets/profiles/ford_modules.json');
      final parsed = parseModuleProfiles(text);
      if (parsed.isNotEmpty) modules = parsed;
    } catch (_) {
      modules = builtinModules; // asset missing/corrupt: fall back
    }
    notifyListeners();
  }

  void addCustomModule(FordModule module) {
    modules = [...modules, module];
    notifyListeners();
  }

  void _log(String line) {
    trafficLog.add(line);
    if (trafficLog.length > 500) trafficLog.removeAt(0);
    notifyListeners();
  }

  Future<void> connectMock() async {
    await _connect(MockTransport(), 'Mock ECU (simulated)');
    // Mock accepts any security key: register an identity algorithm so
    // guarded As-Built writes can be exercised offline. Never done for
    // real adapters — FORD_LAB ships no proprietary algorithms.
    if (engine != null) {
      for (final m in modules) {
        engine!.security.register(m.id, 0x01, (seed) => seed);
      }
    }
  }

  Future<void> connectDevice(TransportDevice device) async {
    final transport = MethodChannelTransport();
    await transport.connect(
      TransportConfig(type: device.type, address: device.address),
    );
    await _attach(transport, device.name);
  }

  Future<void> _connect(VehicleTransport transport, String label) async {
    await transport.connect(
      const TransportConfig(type: TransportType.mock),
    );
    await _attach(transport, label);
  }

  Future<void> _attach(VehicleTransport transport, String label) async {
    connecting = true;
    lastError = null;
    notifyListeners();
    try {
      _transport = transport;
      elm = Elm327(transport);
      engine = FordUdsEngine(elm!)..onTraffic = _log;
      adapterId = await elm!.init();
      connectionLabel = label;
      connected = true;
      _log('Connected: $label ($adapterId)');
    } catch (e) {
      lastError = e.toString();
      connected = false;
      await transport.disconnect();
    } finally {
      connecting = false;
      notifyListeners();
    }
  }

  Future<void> disconnect() async {
    await _transport?.disconnect();
    _transport = null;
    elm = null;
    engine = null;
    connected = false;
    connectionLabel = null;
    adapterId = null;
    notifyListeners();
  }

  FordModule moduleById(String id) => modules.firstWhere(
        (m) => m.id == id,
        orElse: () => modules.first,
      );

  String exportBackupJson(Map<String, dynamic> json) =>
      const JsonEncoder.withIndent('  ').convert(json);
}
