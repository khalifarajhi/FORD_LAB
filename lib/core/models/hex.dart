/// Small hex helpers shared by the transport / UDS / As-Built layers.
library;

String bytesToHex(List<int> bytes, {bool spaces = false}) {
  final parts = bytes.map(
    (b) => b.toRadixString(16).padLeft(2, '0').toUpperCase(),
  );
  return spaces ? parts.join(' ') : parts.join();
}

/// Parses a hex string (spaces allowed) into bytes.
/// Throws [FormatException] on odd length or non-hex characters.
List<int> hexToBytes(String hex) {
  final clean = hex.replaceAll(RegExp(r'[^0-9a-fA-F]'), '');
  if (clean.length.isOdd) {
    throw FormatException('Odd-length hex string: "$hex"');
  }
  final out = <int>[];
  for (var i = 0; i < clean.length; i += 2) {
    out.add(int.parse(clean.substring(i, i + 2), radix: 16));
  }
  return out;
}

bool isHex(String s) => RegExp(r'^[0-9a-fA-F\s]+$').hasMatch(s.trim());
