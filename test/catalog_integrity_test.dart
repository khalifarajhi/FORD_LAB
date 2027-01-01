import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ford_lab/core/data/ford_live_pids.dart';
import 'package:ford_lab/core/data/ford_modules.dart';
import 'package:ford_lab/core/services/security_access.dart';
import 'package:ford_lab/core/services/vehicle_transport.dart';

void main() {
  group('fordLivePids catalog', () {
    test('ids are unique and requests are well-formed bytes', () {
      final ids = fordLivePids.map((p) => p.id).toList();
      expect(ids.toSet().length, ids.length, reason: 'duplicate PID id');
      for (final pid in fordLivePids) {
        expect(pid.request, isNotEmpty, reason: pid.id);
        for (final b in pid.request) {
          expect(b, inInclusiveRange(0, 0xFF), reason: pid.id);
        }
        expect(pid.name, isNotEmpty, reason: pid.id);
        expect(pid.unit, isNotEmpty, reason: pid.id);
      }
    });

    test('every PID targets a built-in module', () {
      final moduleIds = builtinModules.map((m) => m.id).toSet();
      for (final pid in fordLivePids) {
        expect(moduleIds, contains(pid.moduleId), reason: pid.id);
      }
    });

    test('unverified scalings always carry a verify-on-vehicle note', () {
      for (final pid in fordLivePids.where((p) => !p.verified)) {
        expect(pid.note, isNotNull, reason: pid.id);
        expect(pid.note, contains('verify'), reason: pid.id);
      }
    });

    test('conversions tolerate empty and short responses', () {
      for (final pid in fordLivePids) {
        expect(pid.convert([]).isFinite, isTrue, reason: pid.id);
        expect(pid.convert([0x00]).isFinite, isTrue, reason: pid.id);
      }
    });

    test('standard OBD formulas at known points', () {
      double convert(String id, List<int> data) =>
          fordLivePids.firstWhere((p) => p.id == id).convert(data);
      expect(convert('speed', [88]), 88);
      expect(convert('iat', [65]), 25);
      expect(convert('throttle', [255]), 100);
      expect(convert('fuel_level', [0]), 0);
      expect(convert('module_voltage', [0x36, 0xB0]), closeTo(14.0, 0.001));
      expect(convert('battery', [0x30, 0xD4]), closeTo(12.5, 0.001));
    });
  });

  group('module profiles', () {
    test('built-in modules have unique ids and 11-bit CAN ids', () {
      final ids = builtinModules.map((m) => m.id).toList();
      expect(ids.toSet().length, ids.length);
      for (final m in builtinModules) {
        expect(m.requestId, inInclusiveRange(0, 0x7FF), reason: m.id);
        expect(m.responseId, inInclusiveRange(0, 0x7FF), reason: m.id);
        expect(m.requestId, isNot(m.responseId), reason: m.id);
      }
    });

    test('toJson/fromJson round-trips a module with DIDs', () {
      const module = FordModule(
        id: 'XYZ',
        name: 'Test module',
        requestId: 0x7E0,
        responseId: 0x7E8,
        asBuiltAddress: 0x726,
        bus: BusSpeed.msCan125k,
        asBuiltBlocks: 3,
        dids: [
          DidProfile(did: 0xF190, name: 'VIN', type: 'ascii'),
          DidProfile(did: 0x4012, name: 'Battery'),
        ],
      );
      final restored = FordModule.fromJson(
        jsonDecode(jsonEncode(module.toJson())) as Map<String, dynamic>,
      );
      expect(restored.id, module.id);
      expect(restored.requestId, module.requestId);
      expect(restored.responseId, module.responseId);
      expect(restored.asBuiltAddress, module.asBuiltAddress);
      expect(restored.bus, module.bus);
      expect(restored.asBuiltBlocks, module.asBuiltBlocks);
      expect(restored.dids.map((d) => d.did), [0xF190, 0x4012]);
      expect(restored.dids.first.type, 'ascii');
      expect(restored.dids.last.type, 'hex'); // default
    });

    test('unknown bus name falls back to HS-CAN', () {
      final modules = parseModuleProfiles(
        '{"modules":[{"id":"XYZ","name":"Test","requestId":"7E0",'
        '"responseId":"7E8","asBuiltAddress":"7E0","bus":"warpDrive"}]}',
      );
      expect(modules.single.bus, BusSpeed.hsCan500k);
      expect(modules.single.asBuiltBlocks, 0);
      expect(modules.single.dids, isEmpty);
    });

    test('shipped JSON asset parses and matches built-in module ids', () {
      final text = File('assets/profiles/ford_modules.json').readAsStringSync();
      final modules = parseModuleProfiles(text);
      expect(modules, isNotEmpty);
      final assetIds = modules.map((m) => m.id).toSet();
      for (final m in builtinModules) {
        expect(assetIds, contains(m.id), reason: m.id);
      }
    });
  });

  group('SecurityAccessRegistry', () {
    test('lookup is case-insensitive per module and separated by level', () {
      final registry = SecurityAccessRegistry();
      registry.register('bcm', 0x01, (seed) => seed.reversed.toList());

      expect(registry.has('BCM', 0x01), isTrue);
      expect(registry.has('BCM', 0x03), isFalse);
      expect(registry.has('PCM', 0x01), isFalse);
      expect(registry.lookup('Bcm', 0x01)!([1, 2, 3]), [3, 2, 1]);
    });

    test('re-registering replaces the algorithm for that level', () {
      final registry = SecurityAccessRegistry();
      registry.register('BCM', 0x01, (seed) => [0xAA]);
      registry.register('BCM', 0x01, (seed) => [0xBB]);
      expect(registry.lookup('BCM', 0x01)!([0x00]), [0xBB]);
    });

    test('not-configured error names the module and level', () {
      final error = SecurityAccessNotConfigured('BCM', 0x11);
      expect(error.toString(), contains('BCM'));
      expect(error.toString(), contains('0x11'));
    });
  });
}
