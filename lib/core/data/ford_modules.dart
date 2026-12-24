import 'dart:convert';

import '../services/vehicle_transport.dart';

/// A known DID of a module, from its JSON profile.
class DidProfile {
  const DidProfile({required this.did, required this.name, this.type = 'hex'});

  final int did;
  final String name;

  /// 'ascii' | 'hex' — how the UI renders the value.
  final String type;

  factory DidProfile.fromJson(Map<String, dynamic> json) => DidProfile(
        did: int.parse(json['did'] as String, radix: 16),
        name: json['name'] as String,
        type: (json['type'] as String?) ?? 'hex',
      );
}

/// Data-driven Ford module profile.
///
/// Profiles ship as JSON (`assets/profiles/ford_modules.json`) so new
/// modules, vehicles and DIDs can be added **without code changes** —
/// see CONTRIBUTING.md. A custom module can also be created at runtime
/// from the UI (any request/response CAN IDs).
class FordModule {
  const FordModule({
    required this.id,
    required this.name,
    required this.requestId,
    required this.responseId,
    required this.asBuiltAddress,
    required this.bus,
    this.asBuiltBlocks = 0,
    this.dids = const [],
  });

  final String id;
  final String name;

  /// CAN ID requests are sent to (ATSH), e.g. 0x7E0 for PCM.
  final int requestId;

  /// CAN ID responses come from (ATCRA filter), e.g. 0x7E8 for PCM.
  final int responseId;

  /// Address used in As-Built labels (`726-01-01`).
  final int asBuiltAddress;
  final BusSpeed bus;

  /// How many As-Built blocks to try reading (0 = unknown).
  final int asBuiltBlocks;
  final List<DidProfile> dids;

  String get requestIdHex =>
      requestId.toRadixString(16).toUpperCase().padLeft(3, '0');
  String get responseIdHex =>
      responseId.toRadixString(16).toUpperCase().padLeft(3, '0');

  factory FordModule.fromJson(Map<String, dynamic> json) {
    int hexId(String key) => int.parse(json[key] as String, radix: 16);
    return FordModule(
      id: json['id'] as String,
      name: json['name'] as String,
      requestId: hexId('requestId'),
      responseId: hexId('responseId'),
      asBuiltAddress: hexId('asBuiltAddress'),
      bus: BusSpeed.values.firstWhere(
        (b) => b.name == (json['bus'] as String? ?? 'hsCan500k'),
        orElse: () => BusSpeed.hsCan500k,
      ),
      asBuiltBlocks: (json['asBuiltBlocks'] as num?)?.toInt() ?? 0,
      dids: ((json['dids'] as List<dynamic>?) ?? const [])
          .map((dynamic e) =>
              DidProfile.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList(),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'requestId': requestIdHex,
        'responseId': responseIdHex,
        'asBuiltAddress':
            asBuiltAddress.toRadixString(16).toUpperCase().padLeft(3, '0'),
        'bus': bus.name,
        'asBuiltBlocks': asBuiltBlocks,
        'dids': dids
            .map((d) => {
                  'did': d.did.toRadixString(16).toUpperCase().padLeft(4, '0'),
                  'name': d.name,
                  'type': d.type,
                })
            .toList(),
      };
}

/// Parses a profiles JSON document (see assets/profiles/ford_modules.json).
List<FordModule> parseModuleProfiles(String jsonText) {
  final doc = jsonDecode(jsonText) as Map<String, dynamic>;
  final modules = doc['modules'] as List<dynamic>? ?? const [];
  return modules
      .map((dynamic e) =>
          FordModule.fromJson(Map<String, dynamic>.from(e as Map)))
      .toList();
}

/// Built-in fallback profiles (same core set as the JSON asset) so the app
/// still works if the asset fails to load.
const List<FordModule> builtinModules = [
  FordModule(
    id: 'PCM',
    name: 'PCM — Powertrain Control Module',
    requestId: 0x7E0,
    responseId: 0x7E8,
    asBuiltAddress: 0x7E0,
    bus: BusSpeed.hsCan500k,
    asBuiltBlocks: 10,
  ),
  FordModule(
    id: 'TCM',
    name: 'TCM — Transmission Control Module',
    requestId: 0x7E1,
    responseId: 0x7E9,
    asBuiltAddress: 0x7E1,
    bus: BusSpeed.hsCan500k,
    asBuiltBlocks: 6,
  ),
  FordModule(
    id: 'ABS',
    name: 'ABS — Anti-lock Braking System',
    requestId: 0x760,
    responseId: 0x768,
    asBuiltAddress: 0x760,
    bus: BusSpeed.hsCan500k,
    asBuiltBlocks: 4,
  ),
  FordModule(
    id: 'BCM',
    name: 'BCM — Body Control Module',
    requestId: 0x726,
    responseId: 0x72E,
    asBuiltAddress: 0x726,
    bus: BusSpeed.hsCan500k,
    asBuiltBlocks: 60,
  ),
  FordModule(
    id: 'IPC',
    name: 'IPC — Instrument Panel Cluster',
    requestId: 0x720,
    responseId: 0x728,
    asBuiltAddress: 0x720,
    bus: BusSpeed.hsCan500k,
    asBuiltBlocks: 12,
  ),
  FordModule(
    id: 'APIM',
    name: 'APIM — SYNC Accessory Protocol Interface',
    requestId: 0x7D0,
    responseId: 0x7D8,
    asBuiltAddress: 0x7D0,
    bus: BusSpeed.hsCan500k,
    asBuiltBlocks: 9, // 7D0-01…7D0-09 (08/09: MY18.5+ SYNC 3.2+ only)
  ),
  FordModule(
    id: 'ACM',
    name: 'ACM — Audio Control Module',
    requestId: 0x727,
    responseId: 0x72F,
    asBuiltAddress: 0x727,
    bus: BusSpeed.hsCan500k,
    asBuiltBlocks: 8,
  ),
  FordModule(
    id: 'DDM',
    name: 'DDM — Driver Door Module',
    requestId: 0x740,
    responseId: 0x748,
    asBuiltAddress: 0x740,
    bus: BusSpeed.msCan125k,
    asBuiltBlocks: 8,
  ),
  FordModule(
    id: 'PDM',
    name: 'PDM — Passenger Door Module',
    requestId: 0x741,
    responseId: 0x749,
    asBuiltAddress: 0x741,
    bus: BusSpeed.msCan125k,
    asBuiltBlocks: 8,
  ),
];
