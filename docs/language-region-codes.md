# Language & region codes

> توثيق أكواد اللغة والمنطقة في أداة **Language & Region** داخل
> FORD_LAB: أكواد الدول (حرفان ASCII)، أكواد لغات SYNC 3، مناطق
> موالف الراديو، ومواضع الحقول في وحدات APIM وIPC وACM. الجداول
> أدناه مولّدة من بيانات التطبيق نفسها
> (`lib/core/data/language_region.dart`) ويتحقق منها اختبار آلي
> (`test/language_region_codes_doc_test.dart`) حتى لا تبتعد عن
> الكود. لم تُختبر هذه الأكواد على سيارة حقيقية من قبلنا؛ تحقق
> دائماً مقابل As-Built لسيارة من نفس السوق قبل أي كتابة.

This page documents every code the Language & Region tool can write.
The tables are generated from the app's own data
(`lib/core/data/language_region.dart`) and checked by
`test/language_region_codes_doc_test.dart`, so they cannot silently
drift away from the code. Nothing here has been verified by us on a
real vehicle — always verify against a same-market vehicle's
As-Built before writing.

## 1. Where the codes live

| Module | Line | Field | Encoding |
| --- | --- | --- | --- |
| APIM / SYNC 3 (`7D0`) | `7D0-02-01` | Country code, bytes 0–1 of block 2 | Two ASCII letters, e.g. `55 53` = `US` |
| IPC cluster (`720`) | `720-04-02` | Country code inside block 4 | Same two ASCII letters; byte offset varies by platform, so FORD_LAB auto-detects a unique known pair and refuses to guess when ambiguous |
| ACM audio (`727`) | `727-04-01` | Tuner region + country code | Tuner region is the low nibble of byte 0; country code at bytes 5–6 |
| BCM (`726`) | — | Not modified | No single publicly documented country/language field was found, so the tool does not touch BCM for language |

Changing the country code changes which languages SYNC and the
cluster offer, plus locale behaviour (for example 911 Assist,
SiriusXM, navigation restrictions, clock/format). SYNC 4 uses
different locations (APIM `7D0-03-01`, TCU `754-10-01`, GWM
`716-08-01` per community reports) and is **not** covered by this
SYNC 3 tool.

## 2. Country codes (37 regions)

Ford country codes are two ASCII letters and are **not always ISO**
codes: `UK` (not `GB`), `GM` for Germany and `TU` for Turkey are
documented examples. The **Confirmed** column means the code itself
is documented in the public sources cited in §5; `no` means the code
follows the documented pattern / ISO letters and must be verified
against a same-market vehicle before writing. Ford does not enable
every country — an unprogrammed code may be rejected by the module,
in which case pick another country that offers the language you
need. The language list is what that market configuration typically
exposes, subject to the firmware language packs actually installed
(see §4).

| Code | الدولة | Country | Hex (ASCII) | ACM tuner region | Languages typically offered | Confirmed in public sources |
| --- | --- | --- | --- | --- | --- | --- |
| OM | عُمان | Oman | `4F4D` | 1 (GCC) | ARW, ENG | no |
| QA | قطر | Qatar | `5141` | 1 (GCC) | ARW, ENG, FRF | yes |
| SA | السعودية | Saudi Arabia | `5341` | 1 (GCC) | ARW, ENG | no |
| AE | الإمارات | United Arab Emirates | `4145` | 1 (GCC) | ARW, ENG | no |
| KW | الكويت | Kuwait | `4B57` | 1 (GCC) | ARW, ENG | no |
| BH | البحرين | Bahrain | `4248` | 1 (GCC) | ARW, ENG | no |
| EG | مصر | Egypt | `4547` | 1 (GCC) | ARW, ENG, FRF | no |
| JO | الأردن | Jordan | `4A4F` | 1 (GCC) | ARW, ENG | no |
| US | أمريكا | United States | `5553` | 0 (North America) | ENU, SPM, FRC | yes |
| CA | كندا | Canada | `4341` | 0 (North America) | ENU, FRC | yes |
| MX | المكسيك | Mexico | `4D58` | 0 (North America) | SPM, ENU | yes |
| UK | بريطانيا | United Kingdom | `554B` | 3 (Europe) | ENG, FRF, GED, SPE | yes |
| GM | ألمانيا | Germany | `474D` | 3 (Europe) | GED, ENG | yes |
| FR | فرنسا | France | `4652` | 3 (Europe) | FRF, ENG | no |
| ES | إسبانيا | Spain | `4553` | 3 (Europe) | SPE, ENG | no |
| IT | إيطاليا | Italy | `4954` | 3 (Europe) | ITI, ENG | no |
| NL | هولندا | Netherlands | `4E4C` | 3 (Europe) | DUN, ENG | yes |
| PL | بولندا | Poland | `504C` | 3 (Europe) | PLP, ENG | no |
| CZ | التشيك | Czechia | `435A` | 3 (Europe) | CZC, ENG | no |
| DK | الدنمارك | Denmark | `444B` | 3 (Europe) | DAD, ENG | no |
| FI | فنلندا | Finland | `4649` | 3 (Europe) | FIF, ENG | no |
| NO | النرويج | Norway | `4E4F` | 3 (Europe) | NON, ENG | no |
| SE | السويد | Sweden | `5345` | 3 (Europe) | SWS, ENG | no |
| PT | البرتغال | Portugal | `5054` | 3 (Europe) | PTP, ENG | no |
| RU | روسيا | Russia | `5255` | 3 (Europe) | RUR, ENG | no |
| TU | تركيا | Turkey | `5455` | 3 (Europe) | TRT, ENG, GED, RUR | yes |
| BR | البرازيل | Brazil | `4252` | 4 (Asia Pacific) | PTB, SPM, ENU | no |
| AU | أستراليا | Australia | `4155` | 4 (Asia Pacific) | ENA, ENG | no |
| NZ | نيوزيلندا | New Zealand | `4E5A` | 4 (Asia Pacific) | ENA, ENG | no |
| IN | الهند | India | `494E` | 4 (Asia Pacific) | ENI, ENG | no |
| CN | الصين | China | `434E` | 4 (Asia Pacific) | MNC, ENU | no |
| TW | تايوان | Taiwan | `5457` | 4 (Asia Pacific) | MNT, ENU | no |
| KR | كوريا الجنوبية | South Korea | `4B52` | 4 (Asia Pacific) | KOK, ENU | no |
| TH | تايلاند | Thailand | `5448` | 4 (Asia Pacific) | THT, ENG | no |
| JP | اليابان | Japan | `4A50` | 2 (Japan) | ENU | no |
| ZA | جنوب أفريقيا | South Africa | `5A41` | 4 (Asia Pacific) | ENG | no |
| WS | ساموا (إنجليزي بريطاني) | Samoa (UK-English locale) | `5753` | 4 (Asia Pacific) | ENG | yes |

Confirmed codes today: `QA`, `US`, `CA`, `MX`, `UK`, `GM`, `NL`, `TU`, `WS`.

Worked example: Qatar is `QA` = bytes `51 41`, hex `5141`. Writing
it into APIM block 2 changes `7D0-02-01` from `55 53 …` (US) to
`51 41 …` and leaves every other byte untouched; the As-Built
checksum byte is recomputed automatically (see
[as-built-examples.md](as-built-examples.md)).

## 3. SYNC 3 language codes (26 languages)

These are the internal Ford voice-pack codes. You never type them in
the app — you pick a language by name and FORD_LAB suggests the
country in the last column (you can still choose a different country
that offers the same language).

| SYNC code | اللغة | Language | Suggested country |
| --- | --- | --- | --- |
| ARW | العربية | Arabic | OM |
| ENU | الإنجليزية (أمريكا) | English (US) | US |
| ENG | الإنجليزية (بريطانيا) | English (UK) | UK |
| FRF | الفرنسية | French | FR |
| FRC | الفرنسية (كندا) | French (Canada) | CA |
| SPE | الإسبانية | Spanish | ES |
| SPM | الإسبانية (المكسيك) | Spanish (Mexico) | MX |
| GED | الألمانية | German | GM |
| ITI | الإيطالية | Italian | IT |
| DUN | الهولندية | Dutch | NL |
| PLP | البولندية | Polish | PL |
| CZC | التشيكية | Czech | CZ |
| DAD | الدنماركية | Danish | DK |
| FIF | الفنلندية | Finnish | FI |
| NON | النرويجية | Norwegian | NO |
| SWS | السويدية | Swedish | SE |
| PTP | البرتغالية | Portuguese | PT |
| PTB | البرتغالية (البرازيل) | Portuguese (Brazil) | BR |
| RUR | الروسية | Russian | RU |
| TRT | التركية | Turkish | TU |
| ENA | الإنجليزية (أستراليا) | English (Australia) | AU |
| ENI | الإنجليزية (الهند) | English (India) | IN |
| MNC | الصينية | Chinese (Mandarin) | CN |
| MNT | الصينية (تايوان) | Chinese (Taiwan) | TW |
| KOK | الكورية | Korean | KR |
| THT | التايلاندية | Thai | TH |

North-American voice packs contain only `ENU`/`FRC`/`SPM` (no
Arabic); EU/NNG/ROW packs include `ARW` (Arabic).

## 4. The limitation that matters most

Configuration only **selects** among languages already present in
the module firmware / SYNC language and voice packs. It cannot add
Arabic to a North-American SYNC software build that does not contain
Arabic — that needs region-correct SYNC software/language packs
(e.g. Middle East / ROW) installed first, which this tool does not
do. The same applies to the cluster: a Gulf country code (the
documented example is Qatar `QA`) exposed Arabic in the IPC language
menu on a vehicle whose cluster firmware contained it, while a US
code offered English (US), Spanish and French.

After writing: export a backup first (the app enforces this), keep
ignition on and battery voltage stable, then perform a SYNC master
reset (Settings → General → Master Reset), let the vehicle sleep a
few minutes, and choose the language in SYNC Settings → General and
in the cluster menu (Settings → Display → Language).

## 5. Sources

Field positions and codes come from public community documentation,
cited in full in the header of `lib/core/data/language_region.dart`:

- CyanLabs As-Built database, Sync 3 APIM (`7D0-02-01` country code):
  https://cyanlabs.net/asbuilt-db/sync3-apim/
- CyanLabs region-programming guides, e.g.
  https://community.cyanlabs.net/t/current-eu-maps-installation-on-us-imported-vehicles/3852
- CyanLabs SYNC IVSU naming / voice-pack language codes:
  https://community.cyanlabs.net/t/sync-in-vehicle-software-update-ivsu-file-naming-convention/5579
- FORScan forum, APIM country code changing the SYNC language list:
  https://forscan.org/forum/viewtopic.php?f=16&t=13635
- FORScan forum, IPC `720-04-02` country code (F-150 2015–2020):
  https://forscan.org/forum/viewtopic.php?f=16&t=15712
