import 'package:flutter_test/flutter_test.dart';
import 'package:ford_lab/core/data/ford_modules.dart';
import 'package:ford_lab/core/data/language_region.dart';
import 'package:ford_lab/core/services/as_built_codec.dart';
import 'package:ford_lab/core/services/elm327.dart';
import 'package:ford_lab/core/services/ford_uds_engine.dart';
import 'package:ford_lab/core/services/mock_transport.dart';
import 'package:ford_lab/core/services/vehicle_transport.dart';

AsBuiltBlock block(int addr, int index, List<int> data) =>
    AsBuiltBlock(moduleAddress: addr, blockIndex: index, data: data);

void main() {
  test('country code encode/decode (US=5553, QA=5141, UK=554B)', () {
    expect(regionByCode('US')!.countryBytes, [0x55, 0x53]);
    expect(regionByCode('QA')!.countryHex, '5141');
    expect(regionByCode('UK')!.countryBytes, [0x55, 0x4B]);
    expect(decodeCountryCode([0x55, 0x53, 0x01], 0), 'US');
    expect(decodeCountryCode([0x00, 0x53], 0), isNull);
    expect(decodeCountryCode([0x55], 0), isNull);
  });

  test('IPC country offset auto-detect: unique, none, ambiguous', () {
    expect(detectCountryOffset([0, 0, 0, 0, 0, 0x55, 0x53, 0]), 5);
    expect(detectCountryOffset([0, 1, 2, 3]), isNull);
    // Two known codes (US and UK) -> ambiguous, refuse to guess.
    expect(
      detectCountryOffset([0x55, 0x53, 0, 0x55, 0x4B]),
      isNull,
    );
  });

  test('apply-plan US -> QA changes APIM, IPC, ACM only where needed', () {
    final plan = buildLanguageRegionPlan(
      region: regionByCode('QA')!,
      apimBlock2: block(0x7D0, 2, [0x55, 0x53, 0x01, 0x04, 0xC0]),
      ipcBlock4: block(0x720, 4, [0, 0, 0, 0, 0, 0x55, 0x53, 0]),
      acmBlock4: block(0x727, 4, [0x00, 0x01, 0, 0, 0, 0x55, 0x53, 0]),
    );
    expect(plan.currentCodes, {'APIM': 'US', 'IPC': 'US', 'ACM': 'US'});
    expect(plan.effectiveChanges.length, 3);

    final apim = plan.changes.firstWhere((c) => c.moduleId == 'APIM');
    expect(apim.after.data.sublist(0, 2), [0x51, 0x41]); // QA
    expect(apim.after.data.sublist(2), [0x01, 0x04, 0xC0]); // untouched
    expect(
      verifyAsBuiltChecksum(2, apim.after.withChecksum),
      isTrue,
    );

    final ipc = plan.changes.firstWhere((c) => c.moduleId == 'IPC');
    expect(ipc.after.data[5], 0x51);
    expect(ipc.after.data[6], 0x41);

    final acm = plan.changes.firstWhere((c) => c.moduleId == 'ACM');
    expect(acm.after.data[0] & 0x0F, 1); // GCC tuner region
    expect(acm.after.data.sublist(5, 7), [0x51, 0x41]);

    // Honest limitation warning is always present.
    expect(plan.warnings.join(), contains('cannot add'));
  });

  test('plan with missing/ambiguous blocks skips with warnings', () {
    final plan = buildLanguageRegionPlan(
      region: regionByCode('OM')!,
      ipcBlock4: block(0x720, 4, [0x55, 0x53, 0, 0x55, 0x4B]),
    );
    expect(plan.hasChanges, isFalse);
    expect(plan.warnings.join(), contains('APIM'));
    expect(plan.warnings.join(), contains('refusing to'));
    expect(plan.warnings.join(), contains('not confirmed'));
  });

  test('already-configured region is a no-op', () {
    final plan = buildLanguageRegionPlan(
      region: regionByCode('QA')!,
      apimBlock2: block(0x7D0, 2, [0x51, 0x41, 0x01, 0x04, 0xC0]),
      includeAcm: false,
    );
    expect(plan.changes.single.isNoop, isTrue);
    expect(plan.hasChanges, isFalse);
  });

  test('mock end-to-end: read US, apply QA, read back verified', () async {
    final transport = MockTransport();
    await transport.connect(const TransportConfig(type: TransportType.mock));
    final elm = Elm327(transport);
    await elm.init();
    final engine = FordUdsEngine(elm);
    for (final id in ['APIM', 'IPC', 'ACM']) {
      engine.security.register(id, 0x01, (seed) => seed);
    }
    FordModule mod(String id) => builtinModules.firstWhere((m) => m.id == id);

    final plan = buildLanguageRegionPlan(
      region: regionByCode('QA')!,
      apimBlock2: await engine.readAsBuiltBlock(mod('APIM'), 2),
      ipcBlock4: await engine.readAsBuiltBlock(mod('IPC'), 4),
      acmBlock4: await engine.readAsBuiltBlock(mod('ACM'), 4),
    );
    expect(plan.currentCodes.values, everyElement('US'));
    expect(plan.effectiveChanges.length, 3);

    for (final change in plan.effectiveChanges) {
      final module = mod(change.moduleId);
      await engine.extendedSession(module);
      await engine.unlockSecurity(module, 0x01);
      await engine.writeAsBuiltBlock(
        module,
        change.after,
        backupExported: true,
        confirmed: true,
      );
    }

    final apimAfter = await engine.readAsBuiltBlock(mod('APIM'), 2);
    expect(decodeCountryCode(apimAfter!.data, 0), 'QA');
    final ipcAfter = await engine.readAsBuiltBlock(mod('IPC'), 4);
    expect(detectCountryOffset(ipcAfter!.data), 5);
    expect(decodeCountryCode(ipcAfter.data, 5), 'QA');
    await transport.disconnect();
  });

  test('language/country catalogs: Arabic defaults to Oman/Gulf', () {
    final arabic = languageOptions.first;
    expect(arabic.syncCode, 'ARW');
    expect(arabic.suggestedCountry, 'OM');
    final gulf = regionsForLanguage(arabic).map((r) => r.countryCode);
    expect(gulf, containsAll(['OM', 'QA', 'SA', 'AE', 'KW', 'BH']));
    // Every language suggests a country that offers it; every country
    // language code exists in the language catalog.
    for (final lang in languageOptions) {
      expect(regionByCode(lang.suggestedCountry), isNotNull,
          reason: lang.syncCode);
      expect(regionsForLanguage(lang), isNotEmpty, reason: lang.syncCode);
    }
    final known = languageOptions.map((l) => l.syncCode).toSet();
    for (final r in regionOptions) {
      expect(r.languages.every(known.contains), isTrue, reason: r.countryCode);
      expect(r.countryNameAr, isNotEmpty);
    }
    expect(regionOptions.length, greaterThanOrEqualTo(30));
    expect(languageOptions.length, greaterThanOrEqualTo(20));
  });
}
