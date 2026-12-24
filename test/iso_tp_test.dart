import 'package:flutter_test/flutter_test.dart';
import 'package:ford_lab/core/services/iso_tp.dart';

void main() {
  group('parseElmLine', () {
    test('parses a frame with header', () {
      final f = parseElmLine('7E8101462F1903146');
      expect(f, isNotNull);
      expect(f!.id, 0x7E8);
      expect(f.data, [0x10, 0x14, 0x62, 0xF1, 0x90, 0x31, 0x46]);
    });

    test('ignores non-frame lines', () {
      expect(parseElmLine('OK'), isNull);
      expect(parseElmLine('NO DATA'), isNull);
      expect(parseElmLine('>'), isNull);
      expect(parseElmLine('SEARCHING...'), isNull);
    });
  });

  group('IsoTpAssembler', () {
    test('single frame', () {
      final a = IsoTpAssembler(responseId: 0x7E8);
      a.addFrame(const CanFrame(0x7E8, [0x03, 0x50, 0x03, 0x00]));
      expect(a.isComplete, isTrue);
      expect(a.payload, [0x50, 0x03, 0x00]);
    });

    test('multi-frame VIN response with sequence check', () {
      // 62 F1 90 + 17-char VIN = 20 bytes total.
      final vin = '1FTFW1E84MFA12345'.codeUnits;
      final payload = [0x62, 0xF1, 0x90, ...vin];
      final frames = isoTpEncode(payload);
      expect(frames.length, 3);
      final a = IsoTpAssembler(responseId: 0x7E8);
      for (final frame in frames) {
        a.addFrame(CanFrame(0x7E8, frame));
      }
      expect(a.isComplete, isTrue);
      expect(a.payload, payload);
    });

    test('needsFlowControl after first frame', () {
      final a = IsoTpAssembler(responseId: 0x7E8);
      a.addFrame(const CanFrame(
          0x7E8, [0x10, 0x14, 0x62, 0xF1, 0x90, 0x31, 0x46, 0x54]));
      expect(a.needsFlowControl, isTrue);
      expect(a.isComplete, isFalse);
    });

    test('wrong sequence is an error', () {
      final a = IsoTpAssembler(responseId: 0x7E8);
      a.addFrame(const CanFrame(0x7E8, [0x10, 0x14, 1, 2, 3, 4, 5, 6]));
      a.addFrame(const CanFrame(0x7E8, [0x22, 7, 8, 9, 10, 11, 12, 13]));
      expect(a.state, IsoTpState.error);
    });

    test('frames from other IDs are ignored', () {
      final a = IsoTpAssembler(responseId: 0x7E8);
      expect(a.addFrame(const CanFrame(0x728, [0x02, 0x50, 0x03])), isFalse);
      expect(a.isComplete, isFalse);
    });
  });

  group('isoTpEncode', () {
    test('short payload is a single frame', () {
      expect(isoTpEncode([0x22, 0xF1, 0x90]), [
        [0x03, 0x22, 0xF1, 0x90],
      ]);
    });

    test('long payload segments with sequence numbers', () {
      final payload = List<int>.generate(20, (i) => i);
      final frames = isoTpEncode(payload);
      expect(frames[0].sublist(0, 2), [0x10, 20]);
      expect(frames[1][0], 0x21);
      expect(frames[2][0], 0x22);
    });
  });
}
