import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ford_lab/core/data/language_region.dart';

/// Keeps docs/language-region-codes.md honest: every region and
/// language row in the guide is rebuilt from the app data here and
/// must appear in the document verbatim (and no stale rows may
/// remain), so the documented codes cannot drift from the code.
void main() {
  final doc = File('docs/language-region-codes.md').readAsStringSync();
  final lines = doc.split('\n');

  const tunerNames = {
    0: 'North America',
    1: 'GCC',
    2: 'Japan',
    3: 'Europe',
    4: 'Asia Pacific',
  };

  String regionRow(RegionOption r) => '| ${r.countryCode} | '
      '${r.countryNameAr} | ${r.countryName} | `${r.countryHex}` | '
      '${r.tunerRegion} (${tunerNames[r.tunerRegion]}) | '
      '${r.languages.join(', ')} | ${r.confirmed ? 'yes' : 'no'} |';

  String languageRow(LanguageOption l) => '| ${l.syncCode} | '
      '${l.nameAr} | ${l.nameEn} | ${l.suggestedCountry} |';

  test('guide region table matches regionOptions exactly', () {
    final documented =
        lines.where((l) => RegExp(r'^\| [A-Z]{2} \|').hasMatch(l)).toList();
    expect(documented, regionOptions.map(regionRow).toList());
    expect(doc, contains('Country codes (${regionOptions.length} regions)'));
  });

  test('guide language table matches languageOptions exactly', () {
    final documented =
        lines.where((l) => RegExp(r'^\| [A-Z]{3} \|').hasMatch(l)).toList();
    expect(documented, languageOptions.map(languageRow).toList());
    expect(
      doc,
      contains('SYNC 3 language codes (${languageOptions.length} languages)'),
    );
  });

  test('guide keeps the honest limitations and field positions', () {
    // Where each code lives, and that BCM is not touched.
    for (final needle in [
      '7D0-02-01',
      '720-04-02',
      '727-04-01',
      'refuses to guess',
      'Not modified',
      // Configuration cannot add a missing language pack.
      'cannot add',
      'North-American',
      // No real-vehicle claim.
      'Nothing here has been verified by us on a',
      // Non-ISO Ford codes are called out, not silently "fixed".
      '`UK` (not `GB`)',
      '`GM` for Germany',
      '`TU` for Turkey',
    ]) {
      expect(doc, contains(needle), reason: needle);
    }
    // Confirmed list in prose matches the data.
    final confirmed = regionOptions
        .where((r) => r.confirmed)
        .map((r) => '`${r.countryCode}`');
    expect(doc, contains('Confirmed codes today: ${confirmed.join(', ')}.'));
  });
}
