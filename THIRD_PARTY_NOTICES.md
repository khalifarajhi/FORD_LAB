# Third-party notices & references

FORD_LAB's code was written for this project (clean reimplementation).
No third-party source code is copied into this repository. The public
open-source projects and community resources below informed the design,
data structures and feature set; they are credited here with their
licenses. If you reuse code from them, follow their licenses.

## Design references (ideas / concepts, reimplemented cleanly)

| Project | License | What FORD_LAB learned from it |
|---|---|---|
| [python-udsoncan](https://github.com/pylessard/python-udsoncan) | MIT | UDS (ISO 14229) service-layer structure, negative-response (NRC) handling, response-pending behaviour |
| [python-can-isotp / can-isotp](https://github.com/pylessard/python-can-isotp) | MIT | ISO-TP (ISO 15765-2) framing concepts: single/first/consecutive frames, flow control, sequence checking |
| [Caruspex](https://github.com/SenseiIssei/Caruspex) | MIT | Module address-list scanning idea (probe every control unit), simulated-ECU testing approach |
| [AndroidOBD](https://github.com/barnhill/androidobd/) | MIT | ELM327 Bluetooth init-sequence pattern on Android |
| [Tomiwa-Ot/obd](https://github.com/Tomiwa-Ot/obd) | Apache-2.0 | Android ELM327 USB/Bluetooth library structure |
| [Open-Car-Diag](https://github.com/shahriarnat/Open-Car-Diag) | MIT | Offline-first, read-only-by-default safety posture; demo/simulated vehicle |
| [DDT4ALL](https://github.com/cedricp/ddt4all) | GPL-3.0 | Data-driven ECU definition databases (screens/parameters as data, not code) — concept only, no code or database copied |
| [AndrOBD](https://github.com/fr3ts0n/AndrOBD) | GPL-3.0 | ELM327 demo-mode idea — concept only, no code copied |
| [python-OBD](https://github.com/brendan-w/python-OBD) | GPL-2.0 | OBD-II PID formula conventions (SAE J1979 standard formulas) — no code/data copied |
| [ford-asbuilt-esp32-tablet](https://github.com/tnap1979/ford-asbuilt-esp32-tablet) | see repo | FORScan-style As-Built workflow: automatic backup before write, read-back verify, `.abt` file compatibility — workflow reference only |
| [elm327obd](https://pypi.org/project/elm327obd/) | see repo | Manufacturer PID profiles as data files; marking community values "unverified" |

## Community documentation (external resources for the owner)

- **CyanLabs community** — https://community.cyanlabs.net — public
  community documentation on SYNC 3 / APIM As-Built configuration
  (e.g. APIM extended lines 7D0-08-xx / 7D0-09-xx on MY18.5+ hardware,
  master-reset after As-Built changes, firmware-generation notes).
  FORD_LAB does not copy CyanLabs databases or tools; consult their
  documentation directly and verify every value for your vehicle.
  FORD_LAB does not implement SYNC jailbreaks, DRM/protection
  circumvention, or proprietary security bypasses.
- **FORScan forum / documentation** — module configuration and As-Built
  format conventions (`.abt` text format) as publicly documented.

## Standards

- ISO 14229 (UDS), ISO 15765-2 (ISO-TP), SAE J1979 (OBD-II PIDs/DTCs) —
  implemented from the public protocol behaviour; service IDs, NRC codes
  and PID formulas are standardised facts.

## Trademarks

Ford, Lincoln, SYNC and FORScan are trademarks of their respective owners.
FORD_LAB is an independent open-source project, not affiliated with or
endorsed by Ford Motor Company.
