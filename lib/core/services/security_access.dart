/// Security-access (UDS service 0x27) framework.
///
/// FORD_LAB is open source and deliberately ships **without** any Ford
/// proprietary seed→key algorithm, and without immobilizer/PATS
/// key-programming bypasses. Those algorithms are manufacturer secrets /
/// anti-theft mechanisms; implementing or distributing them is out of
/// scope for this project (see README "Security boundary").
///
/// Instead, the framework lets a user who legitimately owns an algorithm
/// (e.g. from their own research, a licensed tool, or a module they own)
/// plug it in at runtime: register a [SeedKeyAlgorithm] for a module +
/// security level, and the UDS engine will use it for the 0x27 handshake.
/// The mock transport accepts any key so the flow can be tested offline.
library;

typedef SeedKeyAlgorithm = List<int> Function(List<int> seed);

class SecurityAccessRegistry {
  final Map<String, SeedKeyAlgorithm> _algorithms = {};

  String _key(String moduleId, int level) => '${moduleId.toUpperCase()}:$level';

  /// Registers a user-supplied seed→key algorithm for [moduleId] at
  /// security [level] (the odd sub-function, e.g. 0x01, 0x03, 0x11...).
  void register(String moduleId, int level, SeedKeyAlgorithm algorithm) {
    _algorithms[_key(moduleId, level)] = algorithm;
  }

  SeedKeyAlgorithm? lookup(String moduleId, int level) =>
      _algorithms[_key(moduleId, level)];

  bool has(String moduleId, int level) => lookup(moduleId, level) != null;
}

class SecurityAccessNotConfigured implements Exception {
  SecurityAccessNotConfigured(this.moduleId, this.level);
  final String moduleId;
  final int level;

  @override
  String toString() => 'No seed-key algorithm registered for $moduleId level '
      '0x${level.toRadixString(16).toUpperCase()}. FORD_LAB does not ship '
      'Ford proprietary security algorithms — register your own via '
      'SecurityAccessRegistry (see README).';
}
