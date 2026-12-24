import 'package:flutter_test/flutter_test.dart';
import 'package:ford_lab/core/data/ford_modules.dart';
import 'package:ford_lab/core/data/sync_apim.dart';
import 'package:ford_lab/core/services/as_built_codec.dart';
import 'package:ford_lab/core/services/elm327.dart';
import 'package:ford_lab/core/services/ford_uds_engine.dart';
import 'package:ford_lab/core/services/mock_transport.dart';
import 'package:ford_lab/core/services/vehicle_transport.dart';

void main() {
  test('.abt export/import round-trip with checksum verification', () {
    final backup = AsBuiltBackup(
      moduleName: 'BCM',
      moduleAddress: 0x726,
      blocks: [
        AsBuiltBlock(
          moduleAddress: 0x726,
          blockIndex: 1,
          data: [1, 2, 3, 4, 5, 6],
        ),
        AsBuiltBlock(
          moduleAddress: 0x726,
          blockIndex: 2,
          data: [0x0A, 0x0B, 0x0C, 0x0D],
        ),
      ],
      vin: '1FTFW1E84MFA12345',
    );
    final abt = backup.toAbt();
    expect(abt, contains('726-01-01 0102 0304 0506 16'));
    final parsed = AsBuiltBackup.parseAbt(abt, 0x726);
    expect(parsed.length, 2);
    expect(parsed.first.data, [1, 2, 3, 4, 5, 6]);

    // Tampered checksum must be rejected.
    final tampered = abt.replaceFirst('0506 16', '0506 FF');
    expect(
      () => AsBuiltBackup.parseAbt(tampered, 0x726),
      throwsFormatException,
    );
  });

  test('APIM/SYNC nibble field read/apply', () {
    final field = apimSyncFields.first; // TCU present, block 2, byte 2 high
    final data = [0x00, 0x00, 0x8A, 0x00];
    expect(field.read(data), 0x8);
    final changed = field.apply(data, 0x9);
    expect(changed[2], 0x9A);
    expect(data[2], 0x8A); // original untouched
  });

  test('module scan finds mock modules', () async {
    final transport = MockTransport();
    await transport.connect(const TransportConfig(type: TransportType.mock));
    final elm = Elm327(transport);
    await elm.init();
    final engine = FordUdsEngine(elm);
    final present = await engine.scanModules(builtinModules);
    // Mock answers on every address it is asked on.
    expect(present.length, builtinModules.length);
    await transport.disconnect();
  });
}
