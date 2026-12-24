import 'package:flutter_test/flutter_test.dart';
import 'package:ford_lab/core/services/as_built_codec.dart';

void main() {
  group('As-Built checksum', () {
    test('sum of block id + data, low byte', () {
      // block 1 + 01+02+03+04+05+06 = 1 + 21 = 22 = 0x16
      expect(asBuiltChecksum(1, [1, 2, 3, 4, 5, 6]), 0x16);
      expect(verifyAsBuiltChecksum(1, [1, 2, 3, 4, 5, 6, 0x16]), isTrue);
      expect(verifyAsBuiltChecksum(1, [1, 2, 3, 4, 5, 6, 0x17]), isFalse);
    });

    test('wraps at 256', () {
      expect(asBuiltChecksum(2, [0xFF, 0xFF]), (2 + 510) & 0xFF);
    });
  });

  group('diffBytes', () {
    test('reports changed bytes only', () {
      final diffs = diffBytes([1, 2, 3], [1, 9, 3, 4]);
      expect(diffs.length, 2);
      expect(diffs[0].index, 1);
      expect(diffs[0].before, 2);
      expect(diffs[0].after, 9);
      expect(diffs[1].index, 3);
      expect(diffs[1].before, isNull);
    });

    test('identical data has no diff', () {
      expect(diffBytes([1, 2], [1, 2]), isEmpty);
    });
  });

  group('AsBuiltBlock / backup JSON', () {
    test('label, DID and round-trip', () {
      final block = AsBuiltBlock(
        moduleAddress: 0x726,
        blockIndex: 1,
        data: [1, 2, 3, 4, 5, 6],
      );
      expect(block.label, '726-01-01');
      expect(block.did, 0xDE01);
      final backup = AsBuiltBackup(
        moduleName: 'BCM',
        moduleAddress: 0x726,
        blocks: [block],
        vin: '1FTFW1E84MFA12345',
      );
      final restored = AsBuiltBackup.fromJson(backup.toJson());
      expect(restored.blocks.single.data, block.data);
      expect(restored.vin, '1FTFW1E84MFA12345');
    });

    test('tampered checksum is rejected', () {
      final json = AsBuiltBlock(
        moduleAddress: 0x726,
        blockIndex: 1,
        data: [1, 2, 3],
      ).toJson();
      json['checksum'] = 'FF';
      expect(() => AsBuiltBlock.fromJson(json), throwsFormatException);
    });
  });
}
