import 'package:flutter_test/flutter_test.dart';
import 'package:ford_lab/core/data/ford_live_pids.dart';
import 'package:ford_lab/core/data/ford_modules.dart';
import 'package:ford_lab/core/services/elm327.dart';
import 'package:ford_lab/core/services/ford_uds_engine.dart';
import 'package:ford_lab/core/services/mock_transport.dart';
import 'package:ford_lab/core/services/security_access.dart';
import 'package:ford_lab/core/services/vehicle_transport.dart';

void main() {
  late MockTransport transport;
  late FordUdsEngine engine;
  final pcm = builtinModules.firstWhere((m) => m.id == 'PCM');
  final bcm = builtinModules.firstWhere((m) => m.id == 'BCM');

  setUp(() async {
    transport = MockTransport();
    await transport.connect(
      const TransportConfig(type: TransportType.mock),
    );
    final elm = Elm327(transport);
    await elm.init();
    engine = FordUdsEngine(elm);
  });

  tearDown(() => transport.disconnect());

  test('reads VIN over multi-frame ISO-TP', () async {
    expect(await engine.readVin(pcm), '1FTFW1E84MFA12345');
  });

  test('extended session + tester present', () async {
    final r = await engine.extendedSession(pcm);
    expect(r.first, 0x50);
    await engine.testerPresent(pcm);
  });

  test('reads and decodes DTCs', () async {
    final dtcs = await engine.readDtcs(pcm);
    expect(dtcs.length, 3);
    expect(dtcs.first.code, startsWith('P0133'));
    expect(dtcs.last.code, startsWith('U0100'));
  });

  test('clear DTCs', () async {
    await engine.clearDtcs(pcm); // must not throw
  });

  test('unknown DID gives negative response 0x31', () async {
    await expectLater(
      engine.readDid(pcm, 0x1234),
      throwsA(
        isA<UdsNegativeResponse>().having((e) => e.nrc, 'nrc', 0x31),
      ),
    );
  });

  test('routine control and IO control round-trip', () async {
    final routine = await engine.routineControl(pcm, 0x01, 0xFF00);
    expect(routine.first, 0x71);
    final io = await engine.ioControl(bcm, 0x4012, 0x03, [0x01]);
    expect(io.first, 0x6F);
  });

  test('security access requires a user-registered algorithm', () async {
    await expectLater(
      engine.unlockSecurity(bcm, 0x01),
      throwsA(isA<SecurityAccessNotConfigured>()),
    );
    engine.security.register('BCM', 0x01, (seed) => seed.reversed.toList());
    await engine.unlockSecurity(bcm, 0x01); // mock accepts any key
  });

  test('As-Built backup, guarded write, read-back verify', () async {
    final backup = await engine.backupAsBuilt(bcm);
    expect(backup.blocks.length, 3);
    expect(backup.blocks.first.label, '726-01-01');

    final block = backup.blocks.first;
    final edited = block.copyWithData([0x09, 0x02, 0x03, 0x04, 0x05, 0x06]);

    // Refuses without backup export / confirmation.
    await expectLater(
      engine.writeAsBuiltBlock(
        bcm,
        edited,
        backupExported: false,
        confirmed: true,
      ),
      throwsStateError,
    );

    // Unlock (mock) then write for real.
    engine.security.register('BCM', 0x01, (seed) => seed);
    await engine.unlockSecurity(bcm, 0x01);
    await engine.writeAsBuiltBlock(
      bcm,
      edited,
      backupExported: true,
      confirmed: true,
    );
    final after = await engine.readAsBuiltBlock(bcm, 1);
    expect(after!.data.first, 0x09);
  });

  test('live PID formulas', () {
    final rpm = fordLivePids.firstWhere((p) => p.id == 'rpm');
    expect(rpm.convert([0x0B, 0xB8]), 750); // 3000/4
    final ect = fordLivePids.firstWhere((p) => p.id == 'ect');
    expect(ect.convert([131]), 91);
    final tft = fordLivePids.firstWhere((p) => p.id == 'tft');
    expect(tft.convert([0x07, 0xA0]), closeTo(82, 0.01)); // 1952/16-40
  });

  test('module profiles parse from JSON', () {
    final modules = parseModuleProfiles(
      '{"modules":[{"id":"XYZ","name":"Test","requestId":"7E0",'
      '"responseId":"7E8","asBuiltAddress":"7E0","bus":"msCan125k",'
      '"asBuiltBlocks":3,"dids":[{"did":"F190","name":"VIN","type":"ascii"}]}]}',
    );
    expect(modules.single.id, 'XYZ');
    expect(modules.single.bus, BusSpeed.msCan125k);
    expect(modules.single.dids.single.did, 0xF190);
  });
}
