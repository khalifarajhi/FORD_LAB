import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ford_lab/core/data/ford_modules.dart';
import 'package:ford_lab/core/services/as_built_codec.dart';
import 'package:ford_lab/core/services/elm327.dart';
import 'package:ford_lab/core/services/ford_uds_engine.dart';
import 'package:ford_lab/core/services/mock_transport.dart';
import 'package:ford_lab/core/services/vehicle_transport.dart';

/// Keeps docs/as-built-examples.md honest: every numeric example in the
/// guide is generated from the Mock ECU / codec here and must appear in
/// the document verbatim, so the examples cannot drift from the code.
void main() {
  final doc = File('docs/as-built-examples.md').readAsStringSync();

  // The three mock BCM blocks the guide walks through.
  final mockBcmBlocks = [
    AsBuiltBlock(moduleAddress: 0x726, blockIndex: 1, data: [1, 2, 3, 4, 5, 6]),
    AsBuiltBlock(
      moduleAddress: 0x726,
      blockIndex: 2,
      data: [0x0A, 0x0B, 0x0C, 0x0D],
    ),
    AsBuiltBlock(
      moduleAddress: 0x726,
      blockIndex: 3,
      data: [0xFF, 0x00, 0x11, 0x22, 0x33, 0x44, 0x55],
    ),
  ];

  test('guide checksums match the codec', () {
    expect(mockBcmBlocks.map((b) => b.checksum), [0x16, 0x30, 0x01]);
    // Practice edit from the guide: last data byte 06 -> 07.
    final edited =
        mockBcmBlocks.first.copyWithData([0x01, 0x02, 0x03, 0x04, 0x05, 0x07]);
    expect(edited.checksum, 0x17);
    expect(diffBytes(mockBcmBlocks.first.data, edited.data).single.toString(),
        'byte 5: 06 -> 07');
    expect(doc, contains('byte 5: 06 -> 07'));
  });

  test('guide .abt example is exactly what toAbt() generates', () {
    final backup = AsBuiltBackup(
      moduleName: 'BCM',
      moduleAddress: 0x726,
      blocks: mockBcmBlocks,
      vin: '1FTFW1E84MFA12345',
      createdAt: DateTime.parse('2026-12-30T12:00:00.000'),
    );
    for (final line in backup.toAbt().trim().split('\n')) {
      expect(doc, contains(line), reason: 'missing .abt line: $line');
    }
    // And the .abt lines printed in the guide parse back to the same data.
    final guideLines = doc
        .split('\n')
        .where((l) => RegExp(r'^726-\d{2}-01 ').hasMatch(l))
        .join('\n');
    final parsed = AsBuiltBackup.parseAbt(guideLines, 0x726);
    expect(parsed.length, 3);
    for (var i = 0; i < 3; i++) {
      expect(parsed[i].data, mockBcmBlocks[i].data);
    }
  });

  test('guide JSON example is exactly what the exporter produces', () {
    final backup = AsBuiltBackup(
      moduleName: 'BCM',
      moduleAddress: 0x726,
      blocks: mockBcmBlocks,
      vin: '1FTFW1E84MFA12345',
      createdAt: DateTime.parse('2026-12-30T12:00:00.000'),
    );
    final json = const JsonEncoder.withIndent('  ').convert(backup.toJson());
    expect(doc, contains(json));
    final restored = AsBuiltBackup.fromJson(
      Map<String, dynamic>.from(jsonDecode(json) as Map),
    );
    expect(
        restored.blocks.map((b) => b.data), mockBcmBlocks.map((b) => b.data));
  });

  test('mock BCM really answers only blocks 1-3, as the guide says', () async {
    final transport = MockTransport();
    await transport.connect(const TransportConfig(type: TransportType.mock));
    final elm = Elm327(transport);
    await elm.init();
    final engine = FordUdsEngine(elm);
    final bcm = builtinModules.firstWhere((m) => m.id == 'BCM');
    final backup = await engine.backupAsBuilt(bcm);
    expect(backup.blocks.length, 3);
    for (var i = 0; i < 3; i++) {
      expect(backup.blocks[i].label, mockBcmBlocks[i].label);
      expect(backup.blocks[i].data, mockBcmBlocks[i].data);
    }
    await transport.disconnect();
  });
}
