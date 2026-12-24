# Contributing to FORD_LAB

FORD_LAB is **open source (MIT)** and designed to grow beyond its built-in
module list. The easiest contributions need **no code at all**.

## Add a module / vehicle profile (no code)

Module definitions are data-driven JSON in
`assets/profiles/ford_modules.json`. To support a new Ford module or
vehicle, add an entry:

```json
{
  "id": "XYZ",
  "name": "XYZ — Example Module",
  "requestId": "7E0",
  "responseId": "7E8",
  "asBuiltAddress": "7E0",
  "bus": "hsCan500k",
  "asBuiltBlocks": 10,
  "dids": [
    { "did": "F190", "name": "VIN", "type": "ascii" }
  ]
}
```

- `requestId` / `responseId` / `asBuiltAddress`: hex CAN IDs.
- `bus`: `hsCan500k` (most modules), `msCan125k` (doors etc. — needs an
  HS/MS-switch adapter or OBDLink), or `auto`.
- `asBuiltBlocks`: how many As-Built blocks (DID `DE01`…) to try reading.
- `dids`: known DIDs shown as quick chips in the UI. `type`: `ascii`|`hex`.

You can also add a whole new profile file under `assets/profiles/` and
register it in `pubspec.yaml` under `flutter: assets:`.

Please note in your PR which vehicle/model year you verified the IDs on.

## Add live-data PIDs

Add an entry to `lib/core/data/ford_live_pids.dart`: request payload +
conversion formula. Mark Ford-specific scalings `verified: false` with a
note until they are checked against a known-good reading on a real vehicle.

## Code contributions

- Dart/Flutter code lives in `lib/`, native Bluetooth/USB in
  `android/app/src/main/kotlin/org/fordlab/ford_lab/`.
- Run `flutter analyze` and `flutter test` before submitting; add tests for
  protocol/codec changes (the mock transport makes this hardware-free).
- Keep the transport/UDS layers generic: new Ford programming features
  should be expressible through `FordUdsEngine.rawRequest`, routine control
  (0x31), IO control (0x2F), DID read/write (0x22/0x2E) or As-Built.

## Security boundary (please respect)

FORD_LAB intentionally does **not** include:

- Ford proprietary seed→key security-access algorithms,
- immobilizer / PATS key-programming or anti-theft bypasses.

The `SecurityAccessRegistry` lets a user plug in an algorithm they
legitimately own at runtime. PRs adding proprietary algorithms or
anti-theft bypasses will not be merged. This keeps the project legal,
distributable, and safe to open-source.

## Safety rules for write features

- Always require a backup export + explicit confirmation before writes.
- Never add VBF firmware flashing over Bluetooth.
- Read-back verification after every configuration write.
