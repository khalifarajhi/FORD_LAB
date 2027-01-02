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
    this.dataBytes = 1,
    this.decimals = 1,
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

  /// Minimum data bytes (after the echo) a response must carry before
  /// [convert] may run. Shorter responses are treated as "no response"
  /// instead of being converted into a made-up value.
  final int dataBytes;

  /// Decimal places shown in the UI — whole numbers for RPM/speed/temps,
  /// two places for voltages, so the display never implies more
  /// precision than the raw value carries.
  final int decimals;
  final bool verified;
  final String? note;

  /// e.g. `750 rpm`, `12.65 V`, `82.5 °C`.
  String formatValue(double value) =>
      '${value.toStringAsFixed(decimals)} $unit';
}

/// Extracts the data bytes from a positive response to [pid], or returns
/// null when the response does not belong to this PID or is too short.
///
/// The echo is checked, not just stripped: the first byte must be the
/// request service + 0x40 (0x22 → 0x62, 0x01 → 0x41) and the following
/// bytes must repeat the requested DID/PID, so a stray or mismatched
/// response is never displayed as this PID's value.
List<int>? extractLiveData(LivePid pid, List<int> response) {
  final headerLen = pid.request.length;
  if (response.length < headerLen + pid.dataBytes) return null;
  if (response[0] != pid.request[0] + 0x40) return null;
  for (var i = 1; i < headerLen; i++) {
    if (response[i] != pid.request[i]) return null;
  }
  return response.sublist(headerLen);
}

/// Session state for one live PID: latest good value, min/max since the
/// last reset, when it was read, and whether the most recent poll
/// failed. A failed poll keeps the last good value (with its age)
/// instead of blanking it, so a dropout is visible as a dropout.
class LivePidReading {
  double? value;
  double? min;
  double? max;
  DateTime? updatedAt;
  bool lastPollFailed = false;

  bool get hasValue => value != null;

  void record(double newValue, DateTime at) {
    if (!newValue.isFinite) {
      recordFailure();
      return;
    }
    value = newValue;
    min = min == null || newValue < min! ? newValue : min;
    max = max == null || newValue > max! ? newValue : max;
    updatedAt = at;
    lastPollFailed = false;
  }

  void recordFailure() => lastPollFailed = true;

  void reset() {
    value = null;
    min = null;
    max = null;
    updatedAt = null;
    lastPollFailed = false;
  }

  /// Short age of the last good reading, e.g. `just now`, `5s ago`,
  /// `2m ago`. Empty when nothing has been read yet.
  String ageLabel(DateTime now) {
    final at = updatedAt;
    if (at == null) return '';
    final seconds = now.difference(at).inSeconds;
    if (seconds < 2) return 'just now';
    if (seconds < 60) return '${seconds}s ago';
    return '${seconds ~/ 60}m ago';
  }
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
    dataBytes: 2,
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
    decimals: 0,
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
    dataBytes: 2,
    decimals: 2,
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
    dataBytes: 2,
    decimals: 0,
  ),
  LivePid(
    id: 'speed',
    name: 'Vehicle speed',
    unit: 'km/h',
    moduleId: 'PCM',
    request: const [0x01, 0x0D],
    convert: (d) => d.isEmpty ? 0 : d[0].toDouble(),
    decimals: 0,
  ),
  LivePid(
    id: 'ect',
    name: 'Engine coolant temperature (OBD)',
    unit: '°C',
    moduleId: 'PCM',
    request: const [0x01, 0x05],
    convert: (d) => (d.isEmpty ? 0 : d[0]) - 40,
    decimals: 0,
  ),
  LivePid(
    id: 'iat',
    name: 'Intake air temperature',
    unit: '°C',
    moduleId: 'PCM',
    request: const [0x01, 0x0F],
    convert: (d) => (d.isEmpty ? 0 : d[0]) - 40,
    decimals: 0,
  ),
  LivePid(
    id: 'throttle',
    name: 'Throttle position',
    unit: '%',
    moduleId: 'PCM',
    request: const [0x01, 0x11],
    convert: (d) => (d.isEmpty ? 0 : d[0]) * 100 / 255,
    decimals: 0,
  ),
  LivePid(
    id: 'fuel_level',
    name: 'Fuel level',
    unit: '%',
    moduleId: 'PCM',
    request: const [0x01, 0x2F],
    convert: (d) => (d.isEmpty ? 0 : d[0]) * 100 / 255,
    decimals: 0,
  ),
  LivePid(
    id: 'module_voltage',
    name: 'Control module voltage (OBD)',
    unit: 'V',
    moduleId: 'PCM',
    request: const [0x01, 0x42],
    convert: (d) => _u16(d) / 1000,
    dataBytes: 2,
    decimals: 2,
  ),
];
