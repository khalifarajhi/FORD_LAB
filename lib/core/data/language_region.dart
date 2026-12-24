/// Guided "Language & Region" configuration for imported Ford vehicles.
///
/// How Ford stores language/region (public community documentation only):
///
/// * **APIM / SYNC 3 (7D0)** — the first two bytes of line `7D0-02-01`
///   (As-Built block 2, bytes 0–1) are the ASCII country code, e.g.
///   `55 53` = "US", `55 4B` = "UK". Changing it changes which languages
///   SYNC offers in Settings → General, plus locale behaviours (911
///   Assist, SiriusXM, nav restrictions, clock/format). Sources:
///   CyanLabs As-Built database (Sync 3 APIM, DE01/7D0-02-01 "Country
///   Code / Region Setting") https://cyanlabs.net/asbuilt-db/sync3-apim/
///   and CyanLabs region-programming guides, e.g.
///   https://community.cyanlabs.net/t/current-eu-maps-installation-on-us-imported-vehicles/3852
///   FORScan forum: changing 7D0-02-01 country changed the available
///   SYNC language list (English US ↔ UK)
///   https://forscan.org/forum/viewtopic.php?f=16&t=13635
///
/// * **IPC cluster (720)** — line `720-04-02` starts with the same ASCII
///   country code; it selects the cluster language menu options. A
///   Qatar-market Edge (`51 41` = "QA") offered English (UK), French and
///   **Arabic**, while US (`55 53`) offered English (US), Spanish, French.
///   Sources: FORScan forum (F-150 2015–2020: 720-04-02 first four hex
///   digits) https://forscan.org/forum/viewtopic.php?f=16&t=15712 and
///   Ford Edge Forum community findings
///   https://www.fordedgeforum.com/profile/24673-omar302/content/page/74/
///   The byte offset of line -02 inside block 4 varies by platform, so
///   FORD_LAB auto-detects a known country-code pair inside the block
///   instead of assuming a fixed offset, and refuses to guess.
///
/// * **ACM audio (727)** — line `727-04-01`: tuner region is the low
///   nibble of byte 0 (`x*xx`, 0=North America, 1=GCC, 2=Japan,
///   3=Europe, 4=Asia Pacific) and the country code sits at bytes 5–6
///   (`xxxx xx55 53xx` = US). Source: CyanLabs region guides (above).
///
/// * **BCM (726)** — no single publicly documented country/language field
///   was found in the sources above, so FORD_LAB does **not** modify BCM
///   for language. (BCM holds market options like DRL behaviour; changing
///   them is out of scope for this tool.)
///
/// SYNC language codes (voice-pack contents, CyanLabs community):
/// ARW=Arabic, ENU=English US, ENG=English UK, FRC/FRF=French,
/// SPE/SPM=Spanish, GED=German, ITI=Italian, DUN=Dutch, PLP=Polish,
/// RUR=Russian, TRT=Turkish, PTP/PTB=Portuguese, CZC=Czech, DAD=Danish,
/// FIF=Finnish, NON=Norwegian, SWS=Swedish, KOK=Korean, MNC/MNT=Chinese,
/// THT=Thai, ENA/ENI=English AU/IN. NA voice packs contain only
/// ENU/FRC/SPM (no Arabic); EU/NNG/ROW packs include ARW. Source:
/// https://community.cyanlabs.net/t/sync-in-vehicle-software-update-ivsu-file-naming-convention/5579
/// Country codes are two ASCII letters (CA=4341, US=5553, NL=4E4C,
/// MX, WS=Samoa documented); Ford does not enable every country — an
/// unprogrammed code may be rejected, then pick another country that
/// offers the language. SYNC 4 uses different locations (APIM
/// 7D0-03-01, TCU 754-10-01, GWM 716-08-01 per community reports) and
/// is not covered by this SYNC 3 tool.
///
/// CRITICAL LIMITATION: configuration only *selects* among languages
/// already present in the module firmware / SYNC language & voice packs.
/// It cannot add Arabic to a North-American SYNC software build that does
/// not contain Arabic — that needs region-correct SYNC software/language
/// packs (e.g. Middle East / ROW) installed first, which this tool does
/// not do. Ford country codes are not always ISO (UK, GM=Germany,
/// TU=Turkey are documented); Gulf codes below follow the documented
/// QA example and ISO letters — verify on your vehicle.
library;

import '../models/hex.dart';
import '../services/as_built_codec.dart';

/// A selectable country/region and the languages its market config
/// typically exposes (subject to firmware language packs — see above).
class RegionOption {
  const RegionOption({
    required this.countryCode,
    required this.countryName,
    required this.countryNameAr,
    required this.languages,
    required this.tunerRegion,
    this.confirmed = false,
  });

  /// Two ASCII letters written into APIM/IPC/ACM, e.g. 'QA'.
  final String countryCode;
  final String countryName;
  final String countryNameAr;

  /// Language tags this market config typically offers, e.g. 'ar', 'en-GB'.
  final List<String> languages;

  /// ACM tuner region nibble: 0=NA, 1=GCC, 2=Japan, 3=Europe, 4=APAC.
  final int tunerRegion;

  /// True when the code itself is documented in a public source above.
  final bool confirmed;

  List<int> get countryBytes => countryCode.codeUnits;

  String get countryHex => bytesToHex(countryBytes);
}

/// Data-driven region list. Add rows here — no other code changes needed.
const List<RegionOption> regionOptions = [
  RegionOption(
      countryCode: 'OM',
      countryName: 'Oman',
      countryNameAr: 'عُمان',
      languages: ['ARW', 'ENG'],
      tunerRegion: 1),
  RegionOption(
      countryCode: 'QA',
      countryName: 'Qatar',
      countryNameAr: 'قطر',
      languages: ['ARW', 'ENG', 'FRF'],
      tunerRegion: 1,
      confirmed: true),
  RegionOption(
      countryCode: 'SA',
      countryName: 'Saudi Arabia',
      countryNameAr: 'السعودية',
      languages: ['ARW', 'ENG'],
      tunerRegion: 1),
  RegionOption(
      countryCode: 'AE',
      countryName: 'United Arab Emirates',
      countryNameAr: 'الإمارات',
      languages: ['ARW', 'ENG'],
      tunerRegion: 1),
  RegionOption(
      countryCode: 'KW',
      countryName: 'Kuwait',
      countryNameAr: 'الكويت',
      languages: ['ARW', 'ENG'],
      tunerRegion: 1),
  RegionOption(
      countryCode: 'BH',
      countryName: 'Bahrain',
      countryNameAr: 'البحرين',
      languages: ['ARW', 'ENG'],
      tunerRegion: 1),
  RegionOption(
      countryCode: 'EG',
      countryName: 'Egypt',
      countryNameAr: 'مصر',
      languages: ['ARW', 'ENG', 'FRF'],
      tunerRegion: 1),
  RegionOption(
      countryCode: 'JO',
      countryName: 'Jordan',
      countryNameAr: 'الأردن',
      languages: ['ARW', 'ENG'],
      tunerRegion: 1),
  RegionOption(
      countryCode: 'US',
      countryName: 'United States',
      countryNameAr: 'أمريكا',
      languages: ['ENU', 'SPM', 'FRC'],
      tunerRegion: 0,
      confirmed: true),
  RegionOption(
      countryCode: 'CA',
      countryName: 'Canada',
      countryNameAr: 'كندا',
      languages: ['ENU', 'FRC'],
      tunerRegion: 0,
      confirmed: true),
  RegionOption(
      countryCode: 'MX',
      countryName: 'Mexico',
      countryNameAr: 'المكسيك',
      languages: ['SPM', 'ENU'],
      tunerRegion: 0,
      confirmed: true),
  RegionOption(
      countryCode: 'UK',
      countryName: 'United Kingdom',
      countryNameAr: 'بريطانيا',
      languages: ['ENG', 'FRF', 'GED', 'SPE'],
      tunerRegion: 3,
      confirmed: true),
  RegionOption(
      countryCode: 'GM',
      countryName: 'Germany',
      countryNameAr: 'ألمانيا',
      languages: ['GED', 'ENG'],
      tunerRegion: 3,
      confirmed: true),
  RegionOption(
      countryCode: 'FR',
      countryName: 'France',
      countryNameAr: 'فرنسا',
      languages: ['FRF', 'ENG'],
      tunerRegion: 3),
  RegionOption(
      countryCode: 'ES',
      countryName: 'Spain',
      countryNameAr: 'إسبانيا',
      languages: ['SPE', 'ENG'],
      tunerRegion: 3),
  RegionOption(
      countryCode: 'IT',
      countryName: 'Italy',
      countryNameAr: 'إيطاليا',
      languages: ['ITI', 'ENG'],
      tunerRegion: 3),
  RegionOption(
      countryCode: 'NL',
      countryName: 'Netherlands',
      countryNameAr: 'هولندا',
      languages: ['DUN', 'ENG'],
      tunerRegion: 3,
      confirmed: true),
  RegionOption(
      countryCode: 'PL',
      countryName: 'Poland',
      countryNameAr: 'بولندا',
      languages: ['PLP', 'ENG'],
      tunerRegion: 3),
  RegionOption(
      countryCode: 'CZ',
      countryName: 'Czechia',
      countryNameAr: 'التشيك',
      languages: ['CZC', 'ENG'],
      tunerRegion: 3),
  RegionOption(
      countryCode: 'DK',
      countryName: 'Denmark',
      countryNameAr: 'الدنمارك',
      languages: ['DAD', 'ENG'],
      tunerRegion: 3),
  RegionOption(
      countryCode: 'FI',
      countryName: 'Finland',
      countryNameAr: 'فنلندا',
      languages: ['FIF', 'ENG'],
      tunerRegion: 3),
  RegionOption(
      countryCode: 'NO',
      countryName: 'Norway',
      countryNameAr: 'النرويج',
      languages: ['NON', 'ENG'],
      tunerRegion: 3),
  RegionOption(
      countryCode: 'SE',
      countryName: 'Sweden',
      countryNameAr: 'السويد',
      languages: ['SWS', 'ENG'],
      tunerRegion: 3),
  RegionOption(
      countryCode: 'PT',
      countryName: 'Portugal',
      countryNameAr: 'البرتغال',
      languages: ['PTP', 'ENG'],
      tunerRegion: 3),
  RegionOption(
      countryCode: 'RU',
      countryName: 'Russia',
      countryNameAr: 'روسيا',
      languages: ['RUR', 'ENG'],
      tunerRegion: 3),
  RegionOption(
      countryCode: 'TU',
      countryName: 'Turkey',
      countryNameAr: 'تركيا',
      languages: ['TRT', 'ENG', 'GED', 'RUR'],
      tunerRegion: 3,
      confirmed: true),
  RegionOption(
      countryCode: 'BR',
      countryName: 'Brazil',
      countryNameAr: 'البرازيل',
      languages: ['PTB', 'SPM', 'ENU'],
      tunerRegion: 4),
  RegionOption(
      countryCode: 'AU',
      countryName: 'Australia',
      countryNameAr: 'أستراليا',
      languages: ['ENA', 'ENG'],
      tunerRegion: 4),
  RegionOption(
      countryCode: 'NZ',
      countryName: 'New Zealand',
      countryNameAr: 'نيوزيلندا',
      languages: ['ENA', 'ENG'],
      tunerRegion: 4),
  RegionOption(
      countryCode: 'IN',
      countryName: 'India',
      countryNameAr: 'الهند',
      languages: ['ENI', 'ENG'],
      tunerRegion: 4),
  RegionOption(
      countryCode: 'CN',
      countryName: 'China',
      countryNameAr: 'الصين',
      languages: ['MNC', 'ENU'],
      tunerRegion: 4),
  RegionOption(
      countryCode: 'TW',
      countryName: 'Taiwan',
      countryNameAr: 'تايوان',
      languages: ['MNT', 'ENU'],
      tunerRegion: 4),
  RegionOption(
      countryCode: 'KR',
      countryName: 'South Korea',
      countryNameAr: 'كوريا الجنوبية',
      languages: ['KOK', 'ENU'],
      tunerRegion: 4),
  RegionOption(
      countryCode: 'TH',
      countryName: 'Thailand',
      countryNameAr: 'تايلاند',
      languages: ['THT', 'ENG'],
      tunerRegion: 4),
  RegionOption(
      countryCode: 'JP',
      countryName: 'Japan',
      countryNameAr: 'اليابان',
      languages: ['ENU'],
      tunerRegion: 2),
  RegionOption(
      countryCode: 'ZA',
      countryName: 'South Africa',
      countryNameAr: 'جنوب أفريقيا',
      languages: ['ENG'],
      tunerRegion: 4),
  RegionOption(
      countryCode: 'WS',
      countryName: 'Samoa (UK-English locale)',
      countryNameAr: 'ساموا (إنجليزي بريطاني)',
      languages: ['ENG'],
      tunerRegion: 4,
      confirmed: true),
];

RegionOption? regionByCode(String code) {
  for (final r in regionOptions) {
    if (r.countryCode == code.toUpperCase()) return r;
  }
  return null;
}

/// A SYNC language the user can pick by name. [syncCode] is the internal
/// Ford voice-pack code (ARW, ENU, ...) — never typed by the user.
class LanguageOption {
  const LanguageOption({
    required this.syncCode,
    required this.nameEn,
    required this.nameAr,
    required this.suggestedCountry,
  });

  final String syncCode;
  final String nameEn;
  final String nameAr;

  /// Country auto-suggested when this language is picked.
  final String suggestedCountry;

  String get label => '$nameAr / $nameEn';
}

/// SYNC 3 languages documented in CyanLabs voice-pack listings.
const List<LanguageOption> languageOptions = [
  LanguageOption(
      syncCode: 'ARW',
      nameEn: 'Arabic',
      nameAr: 'العربية',
      suggestedCountry: 'OM'),
  LanguageOption(
      syncCode: 'ENU',
      nameEn: 'English (US)',
      nameAr: 'الإنجليزية (أمريكا)',
      suggestedCountry: 'US'),
  LanguageOption(
      syncCode: 'ENG',
      nameEn: 'English (UK)',
      nameAr: 'الإنجليزية (بريطانيا)',
      suggestedCountry: 'UK'),
  LanguageOption(
      syncCode: 'FRF',
      nameEn: 'French',
      nameAr: 'الفرنسية',
      suggestedCountry: 'FR'),
  LanguageOption(
      syncCode: 'FRC',
      nameEn: 'French (Canada)',
      nameAr: 'الفرنسية (كندا)',
      suggestedCountry: 'CA'),
  LanguageOption(
      syncCode: 'SPE',
      nameEn: 'Spanish',
      nameAr: 'الإسبانية',
      suggestedCountry: 'ES'),
  LanguageOption(
      syncCode: 'SPM',
      nameEn: 'Spanish (Mexico)',
      nameAr: 'الإسبانية (المكسيك)',
      suggestedCountry: 'MX'),
  LanguageOption(
      syncCode: 'GED',
      nameEn: 'German',
      nameAr: 'الألمانية',
      suggestedCountry: 'GM'),
  LanguageOption(
      syncCode: 'ITI',
      nameEn: 'Italian',
      nameAr: 'الإيطالية',
      suggestedCountry: 'IT'),
  LanguageOption(
      syncCode: 'DUN',
      nameEn: 'Dutch',
      nameAr: 'الهولندية',
      suggestedCountry: 'NL'),
  LanguageOption(
      syncCode: 'PLP',
      nameEn: 'Polish',
      nameAr: 'البولندية',
      suggestedCountry: 'PL'),
  LanguageOption(
      syncCode: 'CZC',
      nameEn: 'Czech',
      nameAr: 'التشيكية',
      suggestedCountry: 'CZ'),
  LanguageOption(
      syncCode: 'DAD',
      nameEn: 'Danish',
      nameAr: 'الدنماركية',
      suggestedCountry: 'DK'),
  LanguageOption(
      syncCode: 'FIF',
      nameEn: 'Finnish',
      nameAr: 'الفنلندية',
      suggestedCountry: 'FI'),
  LanguageOption(
      syncCode: 'NON',
      nameEn: 'Norwegian',
      nameAr: 'النرويجية',
      suggestedCountry: 'NO'),
  LanguageOption(
      syncCode: 'SWS',
      nameEn: 'Swedish',
      nameAr: 'السويدية',
      suggestedCountry: 'SE'),
  LanguageOption(
      syncCode: 'PTP',
      nameEn: 'Portuguese',
      nameAr: 'البرتغالية',
      suggestedCountry: 'PT'),
  LanguageOption(
      syncCode: 'PTB',
      nameEn: 'Portuguese (Brazil)',
      nameAr: 'البرتغالية (البرازيل)',
      suggestedCountry: 'BR'),
  LanguageOption(
      syncCode: 'RUR',
      nameEn: 'Russian',
      nameAr: 'الروسية',
      suggestedCountry: 'RU'),
  LanguageOption(
      syncCode: 'TRT',
      nameEn: 'Turkish',
      nameAr: 'التركية',
      suggestedCountry: 'TU'),
  LanguageOption(
      syncCode: 'ENA',
      nameEn: 'English (Australia)',
      nameAr: 'الإنجليزية (أستراليا)',
      suggestedCountry: 'AU'),
  LanguageOption(
      syncCode: 'ENI',
      nameEn: 'English (India)',
      nameAr: 'الإنجليزية (الهند)',
      suggestedCountry: 'IN'),
  LanguageOption(
      syncCode: 'MNC',
      nameEn: 'Chinese (Mandarin)',
      nameAr: 'الصينية',
      suggestedCountry: 'CN'),
  LanguageOption(
      syncCode: 'MNT',
      nameEn: 'Chinese (Taiwan)',
      nameAr: 'الصينية (تايوان)',
      suggestedCountry: 'TW'),
  LanguageOption(
      syncCode: 'KOK',
      nameEn: 'Korean',
      nameAr: 'الكورية',
      suggestedCountry: 'KR'),
  LanguageOption(
      syncCode: 'THT',
      nameEn: 'Thai',
      nameAr: 'التايلاندية',
      suggestedCountry: 'TH'),
];

/// Countries whose market config typically offers [language].
List<RegionOption> regionsForLanguage(LanguageOption language) => regionOptions
    .where((r) => r.languages.contains(language.syncCode))
    .toList();

/// Decodes a 2-byte ASCII country code, or null if not A–Z letters.
String? decodeCountryCode(List<int> bytes, int offset) {
  if (offset < 0 || offset + 2 > bytes.length) return null;
  final a = bytes[offset];
  final b = bytes[offset + 1];
  bool isLetter(int v) => v >= 0x41 && v <= 0x5A;
  if (!isLetter(a) || !isLetter(b)) return null;
  return String.fromCharCodes([a, b]);
}

/// Finds a known country-code pair inside [data] (used for IPC block 4,
/// whose line offset varies by platform). Returns the byte offset only
/// when exactly one known code is found; otherwise null (never guess).
int? detectCountryOffset(List<int> data) {
  final known = regionOptions.map((r) => r.countryCode).toSet();
  int? found;
  for (var i = 0; i + 2 <= data.length; i++) {
    final code = decodeCountryCode(data, i);
    if (code != null && known.contains(code)) {
      if (found != null) return null; // ambiguous
      found = i;
    }
  }
  return found;
}

/// One planned block change inside a [LanguageRegionPlan].
class PlannedBlockChange {
  PlannedBlockChange({
    required this.moduleId,
    required this.before,
    required this.after,
    required this.description,
  });

  final String moduleId;
  final AsBuiltBlock before;
  final AsBuiltBlock after;
  final String description;

  List<ByteDiff> get diffs => diffBytes(before.data, after.data);
  bool get isNoop => diffs.isEmpty;
}

/// A complete, previewable plan: which blocks change, current → new.
class LanguageRegionPlan {
  LanguageRegionPlan({
    required this.region,
    required this.changes,
    required this.warnings,
    required this.currentCodes,
  });

  final RegionOption region;
  final List<PlannedBlockChange> changes;
  final List<String> warnings;

  /// moduleId → currently configured country code (null = not detected).
  final Map<String, String?> currentCodes;

  List<PlannedBlockChange> get effectiveChanges =>
      changes.where((c) => !c.isNoop).toList();

  bool get hasChanges => effectiveChanges.isNotEmpty;
}

const String languagePackWarning =
    'Configuration only selects among languages already present in the '
    'module firmware / SYNC language & voice packs. If Arabic is not in '
    'the installed SYNC software (e.g. a North-American build), this '
    'change alone cannot add it — region-correct SYNC software/language '
    'packs must be installed first. / الإعدادات تختار فقط من اللغات '
    'الموجودة أصلاً في برمجيات الوحدة؛ إذا العربية غير موجودة في نسخة '
    'SYNC المثبتة فلن تظهر بهذا التغيير وحده.';

const String masterResetGuidance =
    'After writing: perform a SYNC master reset (Settings → General → '
    'Master Reset), switch the vehicle off and let it sleep a few '
    'minutes, then choose the language in SYNC Settings → General and in '
    'the cluster menu (Settings → Display → Language). Keep ignition on '
    'and battery voltage stable during writes, and keep the exported '
    'backup so you can restore the original country code.';

/// Builds a plan from already-read blocks. Any block may be null
/// (module absent / block rejected) — it is skipped with a warning.
///
/// [apimBlock2] = 7D0 block 2, [ipcBlock4] = 720 block 4,
/// [acmBlock4] = 727 block 4 (optional, only if [includeAcm]).
LanguageRegionPlan buildLanguageRegionPlan({
  required RegionOption region,
  AsBuiltBlock? apimBlock2,
  AsBuiltBlock? ipcBlock4,
  AsBuiltBlock? acmBlock4,
  bool includeAcm = true,
}) {
  final changes = <PlannedBlockChange>[];
  final warnings = <String>[languagePackWarning];
  final current = <String, String?>{};
  final target = region.countryBytes;

  // APIM 7D0-02-01: bytes 0–1 of block 2.
  if (apimBlock2 == null || apimBlock2.data.length < 2) {
    warnings.add('APIM block 7D0-02 not readable — SYNC country code '
        'will NOT be changed.');
    current['APIM'] = null;
  } else {
    final code = decodeCountryCode(apimBlock2.data, 0);
    current['APIM'] = code;
    final data = List<int>.of(apimBlock2.data);
    data[0] = target[0];
    data[1] = target[1];
    changes.add(PlannedBlockChange(
      moduleId: 'APIM',
      before: apimBlock2,
      after: apimBlock2.copyWithData(data),
      description: 'APIM 7D0-02-01 country code '
          '${code ?? '??'} → ${region.countryCode} '
          '(${bytesToHex(target)})',
    ));
  }

  // IPC 720-04-02: auto-detected country pair inside block 4.
  if (ipcBlock4 == null) {
    warnings.add('IPC block 720-04 not readable — cluster language '
        'options will NOT be changed.');
    current['IPC'] = null;
  } else {
    final offset = detectCountryOffset(ipcBlock4.data);
    if (offset == null) {
      warnings.add('IPC 720-04: no unambiguous known country code found '
          'in the block — cluster will NOT be changed (refusing to '
          'guess the offset; verify with your platform spreadsheet).');
      current['IPC'] = null;
    } else {
      final code = decodeCountryCode(ipcBlock4.data, offset);
      current['IPC'] = code;
      final data = List<int>.of(ipcBlock4.data);
      data[offset] = target[0];
      data[offset + 1] = target[1];
      changes.add(PlannedBlockChange(
        moduleId: 'IPC',
        before: ipcBlock4,
        after: ipcBlock4.copyWithData(data),
        description: 'IPC 720-04-02 country code '
            '${code ?? '??'} → ${region.countryCode} '
            '(byte offset $offset in block 4)',
      ));
    }
  }

  // ACM 727-04-01: tuner region (byte 0 low nibble) + country (bytes 5–6).
  if (includeAcm) {
    if (acmBlock4 == null || acmBlock4.data.length < 7) {
      warnings.add('ACM block 727-04 not readable — radio tuner region '
          'will NOT be changed (optional).');
      current['ACM'] = null;
    } else {
      final code = decodeCountryCode(acmBlock4.data, 5);
      current['ACM'] = code;
      final data = List<int>.of(acmBlock4.data);
      data[0] = (data[0] & 0xF0) | (region.tunerRegion & 0x0F);
      data[5] = target[0];
      data[6] = target[1];
      changes.add(PlannedBlockChange(
        moduleId: 'ACM',
        before: acmBlock4,
        after: acmBlock4.copyWithData(data),
        description: 'ACM 727-04-01 tuner region → '
            '${region.tunerRegion} and country code '
            '${code ?? '??'} → ${region.countryCode}',
      ));
    }
  }

  if (!region.confirmed) {
    warnings.add('Country code "${region.countryCode}" is not confirmed '
        'in the cited public sources for Ford modules — verify against '
        'a same-market vehicle As-Built before writing.');
  }
  warnings.add(masterResetGuidance);

  return LanguageRegionPlan(
    region: region,
    changes: changes,
    warnings: warnings,
    currentCodes: current,
  );
}
