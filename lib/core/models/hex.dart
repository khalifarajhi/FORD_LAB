/// Small hex helpers shared by the transport / UDS / As-Built layers.
library;

String bytesToHex(List<int> bytes, {bool spaces = false}) {
  final parts = bytes.map((b) {
    if (b < 0 || b > 0xFF) {
      throw ArgumentError.value(b, 'bytes', 'Byte out of range 0..255');
    }
    return b.toRadixString(16).padLeft(2, '0').toUpperCase();
  });
  return spaces ? parts.join(' ') : parts.join();
}

/// Parses a hex string (whitespace allowed) into bytes.
/// Throws [FormatException] on odd length or non-hex characters.
///
/// Non-hex characters are rejected rather than silently dropped: this
/// parser feeds user-typed As-Built data and raw UDS payloads, where
/// quietly discarding a mistyped character would send a different
/// payload than the one shown to the user.
List<int> hexToBytes(String hex) {
  if (!RegExp(r'^[0-9a-fA-F\s]*$').hasMatch(hex)) {
    throw FormatException('Non-hex characters in hex string: "$hex"');
  }
  final clean = hex.replaceAll(RegExp(r'\s'), '');
  if (clean.length.isOdd) {
    throw FormatException('Odd-length hex string: "$hex"');
  }
  final out = <int>[];
  for (var i = 0; i < clean.length; i += 2) {
    out.add(int.parse(clean.substring(i, i + 2), radix: 16));
  }
  return out;
}

/// True when [s] is a non-empty, even-length hex string (whitespace
/// between bytes allowed) that [hexToBytes] can parse.
bool isHex(String s) {
  if (!RegExp(r'^[0-9a-fA-F\s]+$').hasMatch(s)) return false;
  final digits = s.replaceAll(RegExp(r'\s'), '');
  return digits.isNotEmpty && digits.length.isEven;
}
