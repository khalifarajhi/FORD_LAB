import 'package:flutter_test/flutter_test.dart';
import 'package:ford_lab/core/services/elm327.dart';
import 'package:ford_lab/core/services/vehicle_transport.dart';

/// Scripted in-memory transport: records every command and replies from
/// a per-command script (default: `OK`). No hardware involved — these
/// tests pin the adapter command sequence, not vehicle behaviour.
class FakeTransport implements VehicleTransport {
  FakeTransport({Map<String, String> replies = const {}}) : _replies = replies;

  final Map<String, String> _replies;
  final List<String> commands = [];
  bool _connected = false;

  @override
  TransportType get type => TransportType.mock;

  @override
  bool get isConnected => _connected;

  @override
  Future<void> connect(TransportConfig config) async => _connected = true;

  @override
  Future<void> disconnect() async => _connected = false;

  @override
  Future<String> transact(
    String command, {
    Duration timeout = const Duration(seconds: 3),
  }) async {
    commands.add(command);
    return _replies[command] ?? 'OK\r>';
  }
}

void main() {
  group('Elm327.init', () {
    test('sends the raw-frame setup sequence and reads the adapter id',
        () async {
      final transport = FakeTransport(replies: {
        'ATI': 'ELM327 v1.5\r>',
      });
      final elm = Elm327(transport);

      final id = await elm.init();

      expect(id, 'ELM327 v1.5');
      expect(elm.adapterId, 'ELM327 v1.5');
      expect(transport.commands, [
        'ATZ',
        'ATE0',
        'ATL0',
        'ATS0',
        'ATH1',
        'ATCAF0',
        'ATST64',
        'ATI',
        'ATSP6', // HS-CAN 500k default
      ]);
    });

    test('command strips the prompt and surrounding whitespace', () async {
      final transport = FakeTransport(replies: {'ATI': '\rELM327 v2.1\r>'});
      final elm = Elm327(transport);
      expect(await elm.command('ATI'), 'ELM327 v2.1');
    });
  });

  group('Elm327.setBus', () {
    test('switches protocols once and ignores repeat selections', () async {
      final transport = FakeTransport();
      final elm = Elm327(transport);

      await elm.setBus(BusSpeed.hsCan500k);
      await elm.setBus(BusSpeed.hsCan500k); // no-op, already selected
      await elm.setBus(BusSpeed.msCan125k);
      await elm.setBus(BusSpeed.auto);

      expect(transport.commands, [
        'ATSP6',
        'ATSP7',
        'ATPB C101',
        'ATSP0',
      ]);
    });
  });

  group('Elm327.selectModule', () {
    test('sets header/filter once, then caches them', () async {
      final transport = FakeTransport();
      final elm = Elm327(transport);
      await elm.init();
      transport.commands.clear();

      await elm.selectModule(
        requestId: 0x7E0,
        responseId: 0x7E8,
        bus: BusSpeed.hsCan500k,
      );
      await elm.selectModule(
        requestId: 0x7E0,
        responseId: 0x7E8,
        bus: BusSpeed.hsCan500k,
      );
      expect(transport.commands, ['ATSH7E0', 'ATCRA7E8']);

      // Changing only the response id resends only the filter.
      await elm.selectModule(
        requestId: 0x7E0,
        responseId: 0x7E9,
        bus: BusSpeed.hsCan500k,
      );
      expect(transport.commands, ['ATSH7E0', 'ATCRA7E8', 'ATCRA7E9']);
    });

    test('bus switch clears the header/filter cache', () async {
      final transport = FakeTransport();
      final elm = Elm327(transport);
      await elm.init();
      await elm.selectModule(
        requestId: 0x720,
        responseId: 0x728,
        bus: BusSpeed.hsCan500k,
      );
      transport.commands.clear();

      await elm.selectModule(
        requestId: 0x720,
        responseId: 0x728,
        bus: BusSpeed.msCan125k,
      );
      expect(transport.commands, [
        'ATSP7',
        'ATPB C101',
        'ATSH720',
        'ATCRA728',
      ]);
    });
  });

  group('Elm327.sendFrame', () {
    test('returns parsed response frames', () async {
      final transport = FakeTransport(replies: {
        '0322F190': '7E8101462F1903146\r>',
      });
      final elm = Elm327(transport);

      final frames = await elm.sendFrame([0x03, 0x22, 0xF1, 0x90]);

      expect(transport.commands, ['0322F190']);
      expect(frames.single.id, 0x7E8);
      expect(frames.single.data, [0x10, 0x14, 0x62, 0xF1, 0x90, 0x31, 0x46]);
    });

    test('NO DATA is an empty result, not an error', () async {
      final transport = FakeTransport(replies: {
        '0322F190': 'NO DATA\r>',
      });
      final elm = Elm327(transport);
      expect(await elm.sendFrame([0x03, 0x22, 0xF1, 0x90]), isEmpty);
    });

    test('CAN/BUS errors surface as TransportException', () async {
      for (final reply in ['CAN ERROR\r>', 'BUS ERROR\r>']) {
        final transport = FakeTransport(replies: {'0322F190': reply});
        final elm = Elm327(transport);
        await expectLater(
          elm.sendFrame([0x03, 0x22, 0xF1, 0x90]),
          throwsA(isA<TransportException>()),
        );
      }
    });
  });
}
