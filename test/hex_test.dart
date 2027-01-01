import 'package:flutter_test/flutter_test.dart';
import 'package:ford_lab/core/models/hex.dart';

void main() {
  group('bytesToHex', () {
    test('formats bytes as uppercase, zero-padded hex', () {
      expect(bytesToHex([0x00, 0x0A, 0x62, 0xF1, 0xFF]), '000A62F1FF');
      expect(bytesToHex([]), '');
    });

    test('spaces option separates bytes', () {
      expect(bytesToHex([0x22, 0xF1, 0x90], spaces: true), '22 F1 90');
    });

    test('rejects values outside the byte range', () {
      expect(() => bytesToHex([0x100]), throwsArgumentError);
      expect(() => bytesToHex([-1]), throwsArgumentError);
    });
  });

  group('hexToBytes', () {
    test('parses contiguous, spaced and lowercase hex', () {
      expect(hexToBytes('62F190'), [0x62, 0xF1, 0x90]);
      expect(hexToBytes('22 f1 90'), [0x22, 0xF1, 0x90]);
      expect(hexToBytes('  0a\t0B\n'), [0x0A, 0x0B]);
      expect(hexToBytes(''), isEmpty);
    });

    test('round-trips with bytesToHex', () {
      final bytes = List<int>.generate(256, (i) => i);
      expect(hexToBytes(bytesToHex(bytes)), bytes);
      expect(hexToBytes(bytesToHex(bytes, spaces: true)), bytes);
    });

    test('rejects odd-length input', () {
      expect(() => hexToBytes('ABC'), throwsFormatException);
      expect(() => hexToBytes('22 F1 9'), throwsFormatException);
    });

    test('rejects non-hex characters instead of dropping them', () {
      // A mistyped character in As-Built data or a raw payload must
      // surface as an error, never silently become a different payload.
      expect(() => hexToBytes('22G190'), throwsFormatException);
      expect(() => hexToBytes('0x22F190'), throwsFormatException);
      expect(() => hexToBytes('22-F1-90'), throwsFormatException);
      expect(() => hexToBytes('ZZ'), throwsFormatException);
    });
  });

  group('isHex', () {
    test('accepts even-length hex, with or without spaces', () {
      expect(isHex('62F190'), isTrue);
      expect(isHex('62 f1 90'), isTrue);
    });

    test('rejects empty, odd-length and non-hex input', () {
      expect(isHex(''), isFalse);
      expect(isHex('   '), isFalse);
      expect(isHex('ABC'), isFalse);
      expect(isHex('22G1'), isFalse);
    });
  });
}
