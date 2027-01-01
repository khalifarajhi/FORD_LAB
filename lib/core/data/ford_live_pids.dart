/// Live-data definitions. Extensible: add entries here or (future) via a
/// JSON profile like the module profiles — each entry is just a request
/// payload + a conversion formula.
///
/// `verified` marks formulas that are standard/documented. Ford-specific
/// DID scalings vary by model year — entries marked `verified: false`
/// MUST be checked against a known-good reading on the target vehicle
/// before trusting the displayed value.
class LivePid {
  const LivePid({
    required this.id,
    required this.name,
    required this.unit,
    required this.moduleId,
    required this.request,
    required this.convert,
    this.verified = true,
    this.note,
  });

  final String id;
  final String name;
  final String unit;

  /// Module profile id this PID is read from (e.g. 'PCM', 'TCM', 'BCM').
  final String moduleId;

  /// UDS/OBD request payload, e.g. [0x22, 0x1E, 0x1C] or [0x01, 0x0C].
  final List<int> request;

  /// Converts the response data bytes (after service + DID/PID echo)
  /// into an engineering value.
  final double Function(List<int> data) convert;
  final bool verified;
  final String? note;
}

int _u16(List<int> d, [int offset = 0]) =>
    d.length > offset + 1 ? (d[offset] << 8) | d[offset + 1] : 0;

final List<LivePid> fordLivePids = [
  // --- Ford-specific DIDs from Khalifa's guide ---
  LivePid(
    id: 'tft',
    name: 'Transmission fluid temperature (TFT)',
    unit: '°C',
    moduleId: 'TCM',
    request: const [0x22, 0x1E, 0x1C],
    // Common Ford scaling: raw/16 - 40. Verify per vehicle.
    convert: (d) => _u16(d) / 16 - 40,
    verified: false,
    note: 'DID 1E1C scaling varies by model — verify on vehicle.',
  ),
  LivePid(
    id: 'ect_did',
    name: 'Engine coolant temperature (ECT, DID)',
    unit: '°C',
    moduleId: 'PCM',
    request: const [0x22, 0x05, 0x00],
    convert: (d) => (d.isEmpty ? 0 : d[0]) - 40,
    verified: false,
    note: 'Guide DID 05 — verify on vehicle; '
        'prefer standard OBD PID 05 below if unsupported.',
  ),
  LivePid(
    id: 'battery',
    name: 'Battery voltage (BCM)',
    unit: 'V',
    moduleId: 'BCM',
    request: const [0x22, 0x40, 0x12],
    // Raw value in millivolts on many Ford BCMs. Verify per vehicle.
    convert: (d) => _u16(d) / 1000,
    verified: false,
    note: 'DID 4012 assumed mV — verify on vehicle.',
  ),

  // --- Standard OBD-II mode 01 PIDs (SAE J1979 formulas, verified) ---
  LivePid(
    id: 'rpm',
    name: 'Engine RPM',
    unit: 'rpm',
    moduleId: 'PCM',
    request: const [0x01, 0x0C],
    convert: (d) => _u16(d) / 4,
  ),
  LivePid(
    id: 'speed',
    name: 'Vehicle speed',
    unit: 'km/h',
    moduleId: 'PCM',
    request: const [0x01, 0x0D],
    convert: (d) => d.isEmpty ? 0 : d[0].toDouble(),
  ),
  LivePid(
    id: 'ect',
    name: 'Engine coolant temperature (OBD)',
    unit: '°C',
    moduleId: 'PCM',
    request: const [0x01, 0x05],
    convert: (d) => (d.isEmpty ? 0 : d[0]) - 40,
  ),
  LivePid(
    id: 'iat',
    name: 'Intake air temperature',
    unit: '°C',
    moduleId: 'PCM',
    request: const [0x01, 0x0F],
    convert: (d) => (d.isEmpty ? 0 : d[0]) - 40,
  ),
  LivePid(
    id: 'throttle',
    name: 'Throttle position',
    unit: '%',
    moduleId: 'PCM',
    request: const [0x01, 0x11],
    convert: (d) => (d.isEmpty ? 0 : d[0]) * 100 / 255,
  ),
  LivePid(
    id: 'fuel_level',
    name: 'Fuel level',
    unit: '%',
    moduleId: 'PCM',
    request: const [0x01, 0x2F],
    convert: (d) => (d.isEmpty ? 0 : d[0]) * 100 / 255,
  ),
  LivePid(
    id: 'module_voltage',
    name: 'Control module voltage (OBD)',
    unit: 'V',
    moduleId: 'PCM',
    request: const [0x01, 0x42],
    convert: (d) => _u16(d) / 1000,
  ),
];
