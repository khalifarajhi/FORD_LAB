import '../models/hex.dart';

/// One As-Built configuration block of a Ford module.
///
/// Ford exposes As-Built data through UDS DIDs in the 0xDE00 range:
/// block `n` (1-based in FORScan-style notation `726-01-01`) is read with
/// service 0x22 / DID `0xDE00 + n` and written with service 0x2E.
/// The last byte stored by the module is a checksum over the block ID
/// bytes + data bytes (low byte of the sum).
class AsBuiltBlock {
  AsBuiltBlock({
    required this.moduleAddress,
    required this.blockIndex,
    required this.data,
  });

  /// Module As-Built address, e.g. 0x726 for BCM, 0x7E0 for PCM.
  final int moduleAddress;

  /// 1-based block index (the middle number in `726-01-01`).
  final int blockIndex;

  /// Data bytes WITHOUT the trailing checksum byte.
  final List<int> data;

  int get did => 0xDE00 + blockIndex;

  /// FORScan-style label, e.g. `726-01-01`.
  String get label =>
      '${moduleAddress.toRadixString(16).toUpperCase().padLeft(3, '0')}-'
      '${blockIndex.toString().padLeft(2, '0')}-01';

  int get checksum => asBuiltChecksum(blockIndex, data);

  /// Data + checksum, as stored in / written to the module.
  List<int> get withChecksum => [...data, checksum];

  String get dataHex => bytesToHex(data, spaces: true);

  AsBuiltBlock copyWithData(List<int> newData) => AsBuiltBlock(
        moduleAddress: moduleAddress,
        blockIndex: blockIndex,
        data: List.of(newData),
      );

  Map<String, dynamic> toJson() => {
        'module': moduleAddress.toRadixString(16).toUpperCase(),
        'block': blockIndex,
        'data': bytesToHex(data),
        'checksum': checksum.toRadixString(16).toUpperCase().padLeft(2, '0'),
      };

  factory AsBuiltBlock.fromJson(Map<String, dynamic> json) {
    final block = AsBuiltBlock(
      moduleAddress: int.parse(json['module'] as String, radix: 16),
      blockIndex: json['block'] as int,
      data: hexToBytes(json['data'] as String),
    );
    final stored = json['checksum'] as String?;
    if (stored != null && int.parse(stored, radix: 16) != block.checksum) {
      throw FormatException(
        'Checksum mismatch for ${block.label}: stored $stored, '
        'computed ${block.checksum.toRadixString(16).toUpperCase()}',
      );
    }
    return block;
  }

  @override
  String toString() => '$label $dataHex '
      '${checksum.toRadixString(16).toUpperCase().padLeft(2, '0')}';
}

/// Ford As-Built checksum: low byte of (block ID byte + sum of data bytes).
int asBuiltChecksum(int blockIndex, List<int> data) {
  var sum = blockIndex & 0xFF;
  for (final b in data) {
    sum += b;
  }
  return sum & 0xFF;
}

bool verifyAsBuiltChecksum(int blockIndex, List<int> dataWithChecksum) {
  if (dataWithChecksum.isEmpty) return false;
  final data = dataWithChecksum.sublist(0, dataWithChecksum.length - 1);
  return asBuiltChecksum(blockIndex, data) == dataWithChecksum.last;
}

class ByteDiff {
  const ByteDiff(this.index, this.before, this.after);
  final int index;
  final int? before;
  final int? after;

  @override
  String toString() {
    String fmt(int? v) =>
        v == null ? '--' : v.toRadixString(16).padLeft(2, '0').toUpperCase();
    return 'byte $index: ${fmt(before)} -> ${fmt(after)}';
  }
}

/// Byte-by-byte diff between two versions of a block's data.
List<ByteDiff> diffBytes(List<int> before, List<int> after) {
  final diffs = <ByteDiff>[];
  final len = before.length > after.length ? before.length : after.length;
  for (var i = 0; i < len; i++) {
    final b = i < before.length ? before[i] : null;
    final a = i < after.length ? after[i] : null;
    if (b != a) diffs.add(ByteDiff(i, b, a));
  }
  return diffs;
}

/// A full backup of one module's As-Built blocks, exportable as JSON text.
/// Always export a backup before writing anything.
class AsBuiltBackup {
  AsBuiltBackup({
    required this.moduleName,
    required this.moduleAddress,
    required this.blocks,
    DateTime? createdAt,
    this.vin,
  }) : createdAt = createdAt ?? DateTime.now();

  final String moduleName;
  final int moduleAddress;
  final List<AsBuiltBlock> blocks;
  final DateTime createdAt;
  final String? vin;

  Map<String, dynamic> toJson() => {
        'format': 'ford_lab_asbuilt_backup_v1',
        'module': moduleName,
        'moduleAddress':
            moduleAddress.toRadixString(16).toUpperCase().padLeft(3, '0'),
        'vin': vin,
        'createdAt': createdAt.toIso8601String(),
        'blocks': blocks.map((b) => b.toJson()).toList(),
      };

  /// FORScan-style `.abt` text export, e.g.
  /// ```
  /// ;Block 1
  /// 726-01-01 0102 0304 0516
  /// ```
  /// (data grouped in 2-byte words, last word ends with the checksum).
  String toAbt() {
    final sb = StringBuffer()
      ..writeln(';FORD_LAB As-Built backup — $moduleName')
      ..writeln(';Created ${createdAt.toIso8601String()}')
      ..writeln(';VIN ${vin ?? 'unknown'}');
    for (final block in blocks) {
      sb.writeln(';Block ${block.blockIndex}');
      final bytes = block.withChecksum;
      final words = <String>[];
      for (var i = 0; i < bytes.length; i += 2) {
        final end = i + 2 <= bytes.length ? i + 2 : bytes.length;
        words.add(bytesToHex(bytes.sublist(i, end)));
      }
      sb.writeln('${block.label} ${words.join(' ')}');
    }
    return sb.toString();
  }

  /// Parses FORScan-style `.abt` text back into blocks for [moduleAddress].
  /// Lines that don't match `XXX-BB-SS hex...` are ignored; checksums are
  /// verified and a mismatch throws [FormatException].
  static List<AsBuiltBlock> parseAbt(String text, int moduleAddress) {
    final blocks = <AsBuiltBlock>[];
    final linePattern = RegExp(
      r'^([0-9A-Fa-f]{3})-(\d{2})-(\d{2})\s+([0-9A-Fa-f\s]+)$',
    );
    for (final rawLine in text.split('\n')) {
      final line = rawLine.trim();
      final match = linePattern.firstMatch(line);
      if (match == null) continue;
      final address = int.parse(match.group(1)!, radix: 16);
      if (address != moduleAddress) continue;
      final blockIndex = int.parse(match.group(2)!);
      final bytes = hexToBytes(match.group(4)!);
      if (bytes.length < 2) continue;
      if (!verifyAsBuiltChecksum(blockIndex, bytes)) {
        throw FormatException(
          'Checksum mismatch in .abt line: $line',
        );
      }
      blocks.add(
        AsBuiltBlock(
          moduleAddress: moduleAddress,
          blockIndex: blockIndex,
          data: bytes.sublist(0, bytes.length - 1),
        ),
      );
    }
    return blocks;
  }

  factory AsBuiltBackup.fromJson(Map<String, dynamic> json) {
    if (json['format'] != 'ford_lab_asbuilt_backup_v1') {
      throw const FormatException('Not a FORD_LAB As-Built backup');
    }
    return AsBuiltBackup(
      moduleName: json['module'] as String,
      moduleAddress: int.parse(json['moduleAddress'] as String, radix: 16),
      vin: json['vin'] as String?,
      createdAt: DateTime.tryParse(json['createdAt'] as String? ?? ''),
      blocks: (json['blocks'] as List<dynamic>)
          .map((dynamic e) =>
              AsBuiltBlock.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList(),
    );
  }
}
