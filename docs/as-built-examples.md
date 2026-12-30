# As-Built usage examples

> أمثلة عملية لاستخدام As-Built في FORD_LAB: قراءة الكتل، النسخ
> الاحتياطي بصيغتي JSON و`.abt`، مراجعة الفروقات قبل الكتابة،
> والاستعادة من النسخة الاحتياطية. كل القيم الرقمية في هذه الصفحة
> مأخوذة من وحدة **Mock ECU** المدمجة (بيانات محاكاة للتجربة دون
> عتاد) ويتحقق منها اختبار آلي حتى لا تبتعد الأمثلة عن الكود.
> لم تُختبر هذه الأمثلة على سيارة حقيقية.

Every numeric example on this page comes from the built-in **Mock ECU**
(simulated data, no hardware) and is checked by
`test/as_built_examples_test.dart`, so the examples cannot silently
drift away from the code. Nothing here has been verified on a real
vehicle — treat real-car values as vehicle-specific and always keep
your own backup.

## 1. Reading the notation

Ford As-Built configuration is organised in numbered blocks per module.
FORD_LAB uses the FORScan-style label `AAA-BB-SS`:

| Label | Module address | Block | UDS DID | Read request | Write request |
| --- | --- | --- | --- | --- | --- |
| `726-01-01` | `0x726` (BCM) | 1 | `0xDE01` | `22 DE 01` | `2E DE 01 …` |
| `726-02-01` | `0x726` (BCM) | 2 | `0xDE02` | `22 DE 02` | `2E DE 02 …` |
| `7D0-02-01` | `0x7D0` (APIM) | 2 | `0xDE02` | `22 DE 02` | `2E DE 02 …` |

Block `n` is read with service `0x22` / DID `0xDE00 + n` and written
with service `0x2E` / the same DID. The last byte stored by the module
is a checksum, not configuration data (see §3). In the app you never
type the checksum: edit the data bytes only and FORD_LAB appends the
recomputed checksum before writing, then reads the block back and
verifies it byte-for-byte.

## 2. Walkthrough in the app (Mock ECU, no hardware)

1. On the connect screen, connect the **Mock ECU**.
2. Open **Modules → BCM**, then tap **As-Built**.
3. Tap **Read all blocks**. The BCM profile probes 60 block indexes;
   the mock answers only blocks 1–3 and rejects the rest, so the
   screen reports `Read 3 blocks.` — on a real module, blocks that do
   not exist are skipped the same way.
4. Tap **Export backup (copy JSON)** or **Export .abt** and save the
   copied text somewhere safe. Writing stays blocked until a backup
   has been exported for that module.
5. Tap a block to edit its data bytes (hex, without checksum), tap
   **Review diff**, check the byte-by-byte changes and the new
   checksum, and only then confirm the write.

The three mock BCM blocks you should see are:

| Block | Data bytes | Checksum |
| --- | --- | --- |
| `726-01-01` | `01 02 03 04 05 06` | `16` |
| `726-02-01` | `0A 0B 0C 0D` | `30` |
| `726-03-01` | `FF 00 11 22 33 44 55` | `01` |

### A safe practice edit (mock only)

Change block 1 from `010203040506` to `010203040507`. The review
dialog shows exactly one change — `byte 5: 06 -> 07` — and a new
checksum of `17`. Confirming writes to the mock store and reports
`726-01-01 written & verified`. Edit it back to `010203040506` to
restore the original mock value. This is a simulation exercise only:
it does not correspond to any real vehicle feature, and on a real car
you should only change bytes whose meaning you have verified for your
exact model/year.

## 3. Checksum, worked by hand

The checksum is the low byte of *(block index + sum of data bytes)*:

```
block 1:  01 + 01+02+03+04+05+06 = 0x16
block 2:  02 + 0A+0B+0C+0D       = 0x30
block 3:  03 + FF+00+11+22+33+44+55 = 0x201 -> low byte 0x01
```

So block 1 as stored in / written to the module is
`01 02 03 04 05 06 16` (data + checksum). FORD_LAB verifies the
checksum when importing a backup and rejects the file if it does not
match, which catches truncated or hand-edited backups before they can
be written.

## 4. Backup formats

### JSON (Export backup)

The VIN and timestamp below are illustrative; a real export carries
the VIN read from the module (when available) and the export time.

```json
{
  "format": "ford_lab_asbuilt_backup_v1",
  "module": "BCM",
  "moduleAddress": "726",
  "vin": "1FTFW1E84MFA12345",
  "createdAt": "2026-12-30T12:00:00.000",
  "blocks": [
    {
      "module": "726",
      "block": 1,
      "data": "010203040506",
      "checksum": "16"
    },
    {
      "module": "726",
      "block": 2,
      "data": "0A0B0C0D",
      "checksum": "30"
    },
    {
      "module": "726",
      "block": 3,
      "data": "FF001122334455",
      "checksum": "01"
    }
  ]
}
```

Note that `data` excludes the checksum, which is stored separately
and re-verified on import.

### FORScan-style `.abt` (Export .abt)

Data is grouped in two-byte words and the final word ends with the
checksum byte:

```text
;FORD_LAB As-Built backup — BCM
;Created 2026-12-30T12:00:00.000
;VIN 1FTFW1E84MFA12345
;Block 1
726-01-01 0102 0304 0506 16
;Block 2
726-02-01 0A0B 0C0D 30
;Block 3
726-03-01 FF00 1122 3344 5501
```

## 5. Restoring from a backup

Restoring is just writing the backed-up data back, one block at a
time, through the same guarded path as any edit:

1. Read all blocks again and export a **fresh** backup of the current
   (broken) state first — never overwrite your only copy.
2. For each block that differs, open it, enter the backed-up data
   bytes (without checksum), review the diff against the current
   values, and confirm.
3. After the last block, read all blocks once more and compare with
   the backup; every block should match, checksum included.

If a write fails verification, FORD_LAB reports it instead of
pretending success — restore from the backup and check the module
before trying anything else.

## 6. Doing it in code

The same flow through the public Dart API
(`lib/core/services/ford_uds_engine.dart` and
`lib/core/services/as_built_codec.dart`):

```dart
import 'package:ford_lab/core/services/as_built_codec.dart';

// 1. Read every block of a module into a backup object.
final backup = await engine.backupAsBuilt(
  bcm,
  vin: await engine.readVin(bcm),
  onProgress: (done, total) => print('block $done/$total'),
);

// 2. Export it (JSON or .abt) and keep it somewhere safe.
final jsonText = backup.toJson(); // Map, encode with JsonEncoder
final abtText = backup.toAbt();

// 3. Prepare a change and review the byte diff before writing.
final original = backup.blocks.first; // 726-01-01 in the mock
final edited = original.copyWithData([0x01, 0x02, 0x03, 0x04, 0x05, 0x07]);
for (final diff in diffBytes(original.data, edited.data)) {
  print(diff); // byte 5: 06 -> 07
}
print(edited.checksum); // 0x17, recomputed automatically

// 4. Guarded write: refuses unless a backup was exported and the
//    user explicitly confirmed; verifies by reading back.
await engine.extendedSession(bcm);
await engine.writeAsBuiltBlock(
  bcm,
  edited,
  backupExported: true,
  confirmed: true,
);

// 5. Parse a .abt backup back into blocks (checksums verified,
//    a mismatch throws FormatException).
final restored = AsBuiltBackup.parseAbt(abtText, 0x726);
```

## Safety reminders

- Always export a backup **before** writing; the app enforces this,
  but keep the exported text outside the phone as well.
- As-Built writes are small configuration blocks only. Never flash
  VBF firmware or heavy PCM updates over Bluetooth.
- Keep ignition ON and battery voltage stable (charger recommended)
  during any write on a real vehicle.
- Wrong As-Built values can disable features or modules. If something
  behaves unexpectedly after a change, restore the backup first and
  investigate afterwards.
- Field meanings differ by model and model year. The mock values on
  this page are simulated and must not be copied into a real car.
