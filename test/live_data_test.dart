import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ford_lab/core/data/ford_live_pids.dart';
import 'package:ford_lab/ui/controller.dart';
import 'package:ford_lab/ui/screens.dart';

LivePid pid(String id) => fordLivePids.firstWhere((p) => p.id == id);

void main() {
  group('extractLiveData', () {
    test('accepts a matching UDS echo and returns the data bytes', () {
      // TFT DID 1E1C, raw 1952 -> 82.0 °C with the assumed scaling.
      final data = extractLiveData(pid('tft'), [0x62, 0x1E, 0x1C, 0x07, 0xA0]);
      expect(data, [0x07, 0xA0]);
      expect(pid('tft').convert(data!), 82.0);
    });

    test('accepts a matching OBD echo', () {
      final data = extractLiveData(pid('rpm'), [0x41, 0x0C, 0x0B, 0xB8]);
      expect(data, [0x0B, 0xB8]);
      expect(pid('rpm').convert(data!), 750);
    });

    test('rejects a response for a different DID/PID', () {
      expect(
          extractLiveData(pid('tft'), [0x62, 0x40, 0x12, 0x31, 0x38]), isNull);
      expect(extractLiveData(pid('rpm'), [0x41, 0x0D, 0x00, 0x00]), isNull);
    });

    test('rejects a wrong service byte and truncated responses', () {
      expect(extractLiveData(pid('rpm'), [0x42, 0x0C, 0x0B, 0xB8]), isNull);
      // Echo only, no data: must not convert into a made-up value.
      expect(extractLiveData(pid('ect'), [0x41, 0x05]), isNull);
      // One of the two bytes a 16-bit value needs.
      expect(extractLiveData(pid('battery'), [0x62, 0x40, 0x12, 0x31]), isNull);
      expect(extractLiveData(pid('rpm'), []), isNull);
    });

    test('every catalog PID declares a sane data length and precision', () {
      for (final p in fordLivePids) {
        expect(p.dataBytes, inInclusiveRange(1, 4), reason: p.id);
        expect(p.decimals, inInclusiveRange(0, 2), reason: p.id);
        // A response with exactly dataBytes of data must be accepted.
        final response = [
          p.request[0] + 0x40,
          ...p.request.sublist(1),
          ...List.filled(p.dataBytes, 0),
        ];
        expect(extractLiveData(p, response), hasLength(p.dataBytes),
            reason: p.id);
      }
    });
  });

  group('LivePid.formatValue', () {
    test('precision matches the raw value, per PID', () {
      expect(pid('rpm').formatValue(750.25), '750 rpm');
      expect(pid('speed').formatValue(88), '88 km/h');
      expect(pid('ect').formatValue(91), '91 °C');
      expect(pid('tft').formatValue(82.0625), '82.1 °C');
      expect(pid('battery').formatValue(12.654), '12.65 V');
      expect(pid('module_voltage').formatValue(14), '14.00 V');
    });
  });

  group('LivePidReading', () {
    final t0 = DateTime(2027, 1, 2, 12);

    test('tracks value, min and max across samples', () {
      final reading = LivePidReading();
      reading.record(90, t0);
      reading.record(95, t0.add(const Duration(seconds: 1)));
      reading.record(88, t0.add(const Duration(seconds: 2)));
      expect(reading.value, 88);
      expect(reading.min, 88);
      expect(reading.max, 95);
      expect(reading.lastPollFailed, isFalse);
    });

    test('a failed poll keeps the last good value and its age', () {
      final reading = LivePidReading()..record(90, t0);
      reading.recordFailure();
      expect(reading.value, 90);
      expect(reading.min, 90);
      expect(reading.lastPollFailed, isTrue);
      expect(reading.ageLabel(t0.add(const Duration(seconds: 5))), '5s ago');
      // Recovery clears the failure flag.
      reading.record(91, t0.add(const Duration(seconds: 6)));
      expect(reading.lastPollFailed, isFalse);
    });

    test('non-finite values count as failures, never as readings', () {
      final reading = LivePidReading();
      reading.record(double.nan, t0);
      expect(reading.hasValue, isFalse);
      expect(reading.lastPollFailed, isTrue);
    });

    test('reset clears value, min/max, age and failure', () {
      final reading = LivePidReading()
        ..record(90, t0)
        ..recordFailure()
        ..reset();
      expect(reading.hasValue, isFalse);
      expect(reading.min, isNull);
      expect(reading.max, isNull);
      expect(reading.lastPollFailed, isFalse);
      expect(reading.ageLabel(t0), '');
    });

    test('age label scales from seconds to minutes', () {
      final reading = LivePidReading()..record(90, t0);
      expect(reading.ageLabel(t0), 'just now');
      expect(reading.ageLabel(t0.add(const Duration(seconds: 59))), '59s ago');
      expect(reading.ageLabel(t0.add(const Duration(minutes: 2))), '2m ago');
    });
  });

  group('LiveDataScreen', () {
    testWidgets('asks for a connection first', (tester) async {
      await tester.pumpWidget(
        MaterialApp(home: LiveDataScreen(controller: FordLabController())),
      );
      expect(find.text('Connect to an adapter first'), findsOneWidget);
    });

    testWidgets(
        'polls the Mock ECU, shows min/max, resets, and stops '
        'when nothing is selected', (tester) async {
      // Phone-width surface: rows must not overflow.
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final controller = FordLabController();
      await tester.runAsync(controller.connectMock);
      expect(controller.connected, isTrue);

      await tester.pumpWidget(
        MaterialApp(home: LiveDataScreen(controller: controller)),
      );
      await tester.pump();

      // Nothing read yet, reset unavailable.
      expect(find.text('—'), findsWidgets);
      final reset = tester.widget<OutlinedButton>(
        find.ancestor(
          of: find.text('Reset min/max'),
          matching: find.byWidgetPredicate((w) => w is OutlinedButton),
        ),
      );
      expect(reset.onPressed, isNull);

      await tester.tap(find.text('Start live data'));
      // Mock commands take 5 ms each; let several polls complete.
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 500));
      }

      // Mock values, formatted per PID. Tiles are tall at phone width
      // (long names + warnings wrap), so scroll each into view: TFT
      // ~82 °C with its verify warning, battery ~12.6 V, RPM ~750
      // idle, ECT 91 °C.
      expect(find.textContaining('Min '), findsWidgets);
      expect(find.textContaining('Verify scaling on vehicle'), findsWidgets);
      expect(find.text('Stop live data'), findsOneWidget);

      await tester.scrollUntilVisible(
        find.textContaining(RegExp(r'^12\.\d\d V$')),
        100,
      );
      await tester.pump();
      expect(find.textContaining(RegExp(r'^12\.\d\d V$')), findsOneWidget);

      await tester.scrollUntilVisible(
        find.textContaining(RegExp(r'^7\d\d rpm$')),
        100,
      );
      await tester.pump();
      expect(find.textContaining(RegExp(r'^7\d\d rpm$')), findsOneWidget);

      await tester.scrollUntilVisible(find.text('91 °C'), 100);
      await tester.pump();
      expect(find.text('91 °C'), findsOneWidget);

      await tester.scrollUntilVisible(find.text('Stop live data'), -100);
      await tester.pump();

      await tester.tap(find.text('Stop live data'));
      await tester.pump();

      // Reset clears the readings back to placeholders.
      await tester.tap(find.text('Reset min/max'));
      await tester.pump();
      expect(find.textContaining('Min '), findsNothing);

      // Deselecting everything disables Start instead of polling nothing.
      for (final title in [
        'Transmission fluid temperature (TFT) (TCM)',
        'Battery voltage (BCM) (BCM)',
        'Engine RPM (PCM)',
        'Engine coolant temperature (OBD) (PCM)',
      ]) {
        await tester.scrollUntilVisible(find.text(title), 100);
        await tester.pump();
        await tester.tap(find.text(title));
        await tester.pump();
      }
      await tester.scrollUntilVisible(find.text('Start live data'), -100);
      await tester.pump();
      expect(find.text('Select at least one value to poll.'), findsOneWidget);
      final start = tester.widget<FilledButton>(
        find.ancestor(
          of: find.text('Start live data'),
          matching: find.byWidgetPredicate((w) => w is FilledButton),
        ),
      );
      expect(start.onPressed, isNull);
    });
  });
}
