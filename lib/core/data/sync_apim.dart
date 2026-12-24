/// SYNC / APIM (7D0) configuration support within the generic As-Built
/// framework.
///
/// APIM configuration is ordinary Ford As-Built data: blocks 7D0-01-xx …
/// 7D0-09-xx (extended lines 08/09 exist on MY18.5+ SYNC 3.2+ hardware,
/// per public CyanLabs community documentation). FORD_LAB edits it with
/// the same backup → diff → confirm → write → verify flow as every other
/// module, plus the nibble-level helpers below for well-known documented
/// fields.
///
/// IMPORTANT: field meanings vary by model year, region and SYNC version.
/// Every definition here is marked `verifyOnVehicle: true` — check the
/// current value and the CyanLabs community docs for your exact vehicle
/// before writing. FORD_LAB does not implement SYNC jailbreaks or any
/// DRM/protection circumvention.
library;

/// One documented nibble/bit field inside an As-Built block.
class AsBuiltField {
  const AsBuiltField({
    required this.name,
    required this.blockIndex,
    required this.byteIndex,
    required this.nibble, // 'high' or 'low'
    required this.values,
    this.note,
  });

  final String name;

  /// As-Built block group (the middle number in 7D0-02-02 → 2).
  final int blockIndex;

  /// Byte offset inside the block data (0-based, checksum excluded).
  final int byteIndex;
  final String nibble;

  /// Known value → meaning, from public community documentation.
  final Map<int, String> values;
  final String? note;

  bool get verifyOnVehicle => true;

  int read(List<int> blockData) {
    final b = blockData[byteIndex];
    return nibble == 'high' ? (b >> 4) & 0x0F : b & 0x0F;
  }

  /// Returns a copy of [blockData] with this field set to [value].
  List<int> apply(List<int> blockData, int value) {
    if (value < 0 || value > 0x0F) {
      throw ArgumentError('Nibble value out of range: $value');
    }
    final out = List<int>.of(blockData);
    final b = out[byteIndex];
    out[byteIndex] =
        nibble == 'high' ? ((value << 4) | (b & 0x0F)) : ((b & 0xF0) | value);
    return out;
  }
}

/// Publicly documented APIM fields (CyanLabs community threads).
/// Byte offsets follow the common 7D0 layout where each `-0x-0y` line is
/// stored sequentially inside its block group; verify against your own
/// backup before writing.
const List<AsBuiltField> apimSyncFields = [
  AsBuiltField(
    name: 'TCU (modem) present — 7D0-02-02 xxxx *xxx xxxx',
    blockIndex: 2,
    byteIndex: 2,
    nibble: 'high',
    values: {0x8: 'No TCU (typical)', 0x9: 'TCU present'},
    note: 'SYNC 3.2+; tells APIM a telematics unit is fitted.',
  ),
  AsBuiltField(
    name: 'TCU hotspot capable — 7D0-02-03 *xxx',
    blockIndex: 2,
    byteIndex: 6,
    nibble: 'high',
    values: {0x0: 'Not hotspot capable', 0x4: 'Hotspot capable'},
    note: 'Only with a hotspot-capable TCU fitted.',
  ),
  AsBuiltField(
    name: 'GPS antenna mount — 7D0-03-01 x*XX-XXXX-XXXX',
    blockIndex: 3,
    byteIndex: 0,
    nibble: 'low',
    values: {0x1: 'Instrument panel mount (non-heated windscreen)'},
    note: 'Wrong mount type causes GPS position errors after retrofits.',
  ),
];

/// Reminder shown in the APIM UI, from community practice.
const String apimSyncGuidance =
    'APIM/SYNC configuration is As-Built data (7D0-01…7D0-09; lines 08/09 '
    'only on MY18.5+ SYNC 3.2+ hardware). Back up first, change one thing '
    'at a time, then perform a SYNC master reset and let the vehicle sleep '
    'a few minutes. Verify every value for your model year/region in the '
    'CyanLabs community documentation. Firmware flashing is out of scope '
    'here — never flash over Bluetooth.';
