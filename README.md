# FORD_LAB — منصة فحص وبرمجة فورد مفتوحة المصدر

**FORD_LAB is open source (MIT license)** — an advanced Ford diagnostics &
programming Android app built with Flutter + native Kotlin. It is **not
limited to a fixed list of modules or features**: module definitions are
data-driven JSON profiles, and a generic UDS console can send any service
to any module.

> مشروع مفتوح المصدر برخصة MIT لفحص وبرمجة سيارات فورد: اتصال ELM327
> بلوتوث/USB، محرك UDS/ISO-TP، قراءة ومسح الأعطال، بيانات حية، وتعديل
> As-Built مع نسخ احتياطي وتحقق. الوحدات تُعرّف بملفات JSON قابلة
> للتوسعة دون تعديل الكود. يتضمن أداة «اللغة والمنطقة» للسيارات
> المستوردة: ضبط كود بلد الخليج (مثل QA) في APIM/IPC/ACM لإظهار
> العربية إن كانت موجودة في برمجيات الوحدة.

## Screenshots

Captured with the built-in **Mock ECU** (no hardware): the values shown
are simulated for illustration and are not readings from a real vehicle.

| Connect | Modules | Live data | Language & Region |
| --- | --- | --- | --- |
| <img src="fastlane/metadata/android/en-US/images/phoneScreenshots/01-connect.png" width="200" alt="Connect screen: Mock ECU connected, Bluetooth and USB adapters"> | <img src="fastlane/metadata/android/en-US/images/phoneScreenshots/02-modules.png" width="200" alt="Modules screen: PCM, TCM, ABS, BCM, IPC, APIM and DDM with CAN IDs"> | <img src="fastlane/metadata/android/en-US/images/phoneScreenshots/03-live-data.png" width="200" alt="Live data screen with simulated Mock ECU values"> | <img src="fastlane/metadata/android/en-US/images/phoneScreenshots/04-language-region.png" width="200" alt="Language and Region screen: Arabic and Oman selected with a change preview"> |

## Features

- **Transport**: Bluetooth ELM327 SPP + USB OTG serial (FTDI / CH340 /
  CP210x / CDC-ACM, e.g. OBDLink), implemented natively in Kotlin —
  zero third-party plugins. Mock ECU mode for testing without hardware.
- **UDS / ISO-TP engine**: multi-frame assembly, flow control, response
  pending (0x78), negative-response decoding. HS-CAN 500k and MS-CAN 125k
  (adapter-dependent, see below).
- **Modules**: PCM, TCM, ABS, BCM, IPC, APIM, DDM, PDM, SCCM, PSCM, RCM,
  HVAC, GWM, TCU built in — plus **any** module via JSON profile or the
  in-app "Custom module" form (any request/response CAN IDs).
- **Diagnostics**: VIN and any DID read (0x22), DTC read (19 02 8F) /
  clear (14 FF FF FF), sessions (0x10), ECU reset (0x11), tester present.
- **Programming / data modification**:
  - As-Built read for all modules (DID DE01…), checksum, byte diff,
    JSON backup export/import, guarded write (backup + confirmation +
    read-back verification). Worked examples (Mock ECU walkthrough,
    checksum by hand, JSON/`.abt` backups, restore, Dart API):
    [docs/as-built-examples.md](docs/as-built-examples.md).
  - DID write (0x2E), routine control (0x31), IO control (0x2F).
  - **Raw UDS console**: send any request payload to any module;
    write-type services require explicit confirmation.
- **Language & Region (اللغة والمنطقة)** — for imported cars: guided
  country-code change in APIM/SYNC (`7D0-02-01`), IPC cluster
  (`720-04-02`, offset auto-detected) and optionally ACM tuner region
  (`727-04-01`), with current→new preview, backup export, guarded write
  + read-back verify, and master-reset guidance. A Gulf config (e.g.
  QA `5141`) makes Arabic selectable **if the installed SYNC/cluster
  firmware contains Arabic** — configuration alone cannot add a language
  pack that is not in the software. Field positions from public
  CyanLabs/FORScan community documentation (cited in
  `lib/core/data/language_region.dart`). All 37 country codes, 26 SYNC
  language codes and tuner regions are documented in
  [docs/language-region-codes.md](docs/language-region-codes.md).
- **Live data**: Ford DIDs (TFT 1E1C, ECT, battery 4012 — verify scaling
  per vehicle, marked in-app) + standard OBD-II PIDs (RPM, speed, temps…),
  polled once a second with per-value min/max, reading age, and an
  explicit "No response" state that keeps the last good value instead of
  blanking it. Responses are echo-checked before conversion, so a
  mismatched or truncated reply is never shown as a value. PID
  definitions are extensible.
- **Security access framework (0x27)**: plug in your own seed→key
  algorithm via `SecurityAccessRegistry`. See "Security boundary".

## Security boundary

FORD_LAB deliberately does **not** ship Ford proprietary seed→key
algorithms or immobilizer/PATS key-programming bypasses. Those are
manufacturer secrets / anti-theft mechanisms. If you legitimately own an
algorithm, register it at runtime:

```dart
engine.security.register('BCM', 0x01, (seed) => myAlgorithm(seed));
await engine.unlockSecurity(bcmModule, 0x01);
```

The mock ECU accepts any key so the flow is testable offline.

## Safety

- **Always export an As-Built backup before writing** (the app enforces it).
- **Never flash VBF firmware or heavy PCM updates over Bluetooth.**
  As-Built writes here are small configuration blocks only.
- Keep ignition ON, battery voltage stable (charger recommended) during
  any write. Wrong As-Built values can disable features or modules —
  restore from your backup if something behaves unexpectedly.
- You are responsible for changes you make to your vehicle.

## Getting the APK (GitHub Actions)

1. Create a GitHub repository and push this project to the `main` branch.
2. Open the **Actions** tab → workflow **"Build Ford Lab APK"** runs
   automatically on push (or start it manually via *Run workflow*).
3. When it finishes, download the **`ford-lab-apk`** artifact
   (`app-release.apk`) and install it on your Android phone
   (allow "install from unknown sources" for your file manager).

The workflow uses Java 17 (Temurin) + Flutter 3.24.0, runs
`flutter pub get`, `flutter analyze`, `flutter test`, then
`flutter build apk --release`.

## Building locally

```bash
flutter pub get
flutter analyze
flutter test
flutter run            # debug on a connected phone
flutter build apk --release
```

Requirements: Flutter 3.24.0 / Dart 3.5.0 (pinned for reproducible
builds), Android SDK (compileSdk 34), Java 17 (Temurin).
Without a `key.properties` (see "Release signing" below) release builds
fall back to debug signing and are for testing only.

### Reproducible builds / F-Droid

The app has **zero third-party dependencies** — `pubspec.yaml` depends
only on the Flutter SDK itself (Bluetooth SPP and USB serial are native
Kotlin in this repo), so there are no proprietary libraries to remove
for F-Droid. License: MIT.

To reproduce the release build from a clean checkout of a tag:

```bash
git checkout v0.2.1
flutter --version   # Flutter 3.24.0, Dart 3.5.0
flutter pub get
flutter build apk --release
# output: build/app/outputs/flutter-apk/app-release.apk
```

Store metadata (title, descriptions, icon, screenshots, changelogs)
lives in `fastlane/metadata/android/` (en-US and ar) in the standard
F-Droid/Fastlane layout, so F-Droid can pick it up automatically.

## Hardware notes

- Pair Bluetooth ELM327 adapters in Android settings first; cheap clones
  vary in quality — OBDLink MX+/EX or a good STN-based adapter is
  recommended for programming.
- MS-CAN modules (DDM/PDM etc.) need an adapter with an HS/MS switch or
  native MS-CAN support; the app tries the common ATSP7 + baud-divisor
  recipe, but clone behaviour varies — validate on your vehicle.
- USB: use a USB-OTG cable; grant the USB permission prompt on connect.

## Project layout

```
lib/core/services/   transport (BT/USB/mock), ELM327, ISO-TP, UDS engine,
                     As-Built codec, security-access registry
lib/core/data/       module profiles loader, live PID definitions
assets/profiles/     data-driven module profiles (JSON) — add yours!
lib/ui/              connect / modules / live data / As-Built / console
android/.../kotlin/  native Bluetooth SPP + USB serial bridge
test/                codec, ISO-TP, UDS-over-mock unit tests
```

## References & third-party notices

Design informed by public open-source projects (python-udsoncan,
can-isotp, Caruspex, AndroidOBD, DDT4ALL, AndrOBD, …) and community
documentation (CyanLabs for SYNC/APIM configuration). No third-party code
is copied; see [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md) for
credits and licenses. SYNC/APIM configuration is supported through the
generic As-Built/DID framework (7D0 blocks, documented fields in
`lib/core/data/sync_apim.dart`) — consult CyanLabs docs for your vehicle.
No SYNC jailbreaks or protection circumvention.

## Release signing (maintainers)

Official release APKs are signed with the project's release keystore.
To sign a release build, place a `key.properties` file in `android/`
(or `keystore.properties` in a `.tooling/` folder beside the repo) with:

```properties
storePassword=…
keyPassword=…
keyAlias=ford_lab
storeFile=/absolute/path/to/ford_lab_release.jks
```

The keystore and passwords must **never** be committed (covered by
`.gitignore`). Without them, builds fall back to debug signing and are
for testing only. **Back up the keystore and its password safely**:
Android only installs an update over an existing app when both are
signed with the same key — losing the keystore means users must
uninstall before installing future versions.

## Contributing

See [CONTRIBUTING.md](CONTRIBUTING.md) — adding a module profile is a
JSON edit, no code required. Note the vehicle/model year you verified on.

## License

MIT — see [LICENSE](LICENSE). Copyright (c) 2026 Khalifa Al Rajhi and
FORD_LAB contributors.
