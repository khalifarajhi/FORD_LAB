import '../data/ford_modules.dart';
import '../models/hex.dart';
import 'as_built_codec.dart';
import 'elm327.dart';
import 'iso_tp.dart';
import 'security_access.dart';
import 'vehicle_transport.dart';

/// UDS negative response (0x7F) with decoded NRC.
class UdsNegativeResponse implements Exception {
  UdsNegativeResponse(this.service, this.nrc);
  final int service;
  final int nrc;

  String get nrcName => nrcNames[nrc] ?? 'unknown NRC';

  @override
  String toString() =>
      'Negative response to service 0x${service.toRadixString(16).toUpperCase()}: '
      'NRC 0x${nrc.toRadixString(16).toUpperCase()} ($nrcName)';

  static const Map<int, String> nrcNames = {
    0x10: 'general reject',
    0x11: 'service not supported',
    0x12: 'sub-function not supported',
    0x13: 'incorrect message length / invalid format',
    0x14: 'response too long',
    0x21: 'busy — repeat request',
    0x22: 'conditions not correct',
    0x24: 'request sequence error',
    0x25: 'no response from subnet component',
    0x31: 'request out of range',
    0x33: 'security access denied',
    0x35: 'invalid key',
    0x36: 'exceeded number of attempts',
    0x37: 'required time delay not expired',
    0x70: 'upload/download not accepted',
    0x72: 'general programming failure',
    0x78: 'response pending',
    0x7E: 'sub-function not supported in active session',
    0x7F: 'service not supported in active session',
  };
}

class Dtc {
  const Dtc(this.code, this.status);
  final String code;
  final int status;

  bool get confirmed => status & 0x08 != 0;
  bool get pending => status & 0x04 != 0;
  bool get warningIndicator => status & 0x80 != 0;

  @override
  String toString() =>
      '$code (status 0x${status.toRadixString(16).padLeft(2, '0').toUpperCase()})';
}

/// Decodes a 3-byte UDS DTC into the familiar letter+digits form.
String decodeDtcCode(List<int> b) {
  const letters = ['P', 'C', 'B', 'U'];
  final letter = letters[(b[0] >> 6) & 0x03];
  final d1 = (b[0] >> 4) & 0x03;
  final d2 = b[0] & 0x0F;
  final d3 = (b[1] >> 4) & 0x0F;
  final d4 = b[1] & 0x0F;
  final suffix = b[2];
  String hex(int v) => v.toRadixString(16).toUpperCase();
  return '$letter$d1${hex(d2)}${hex(d3)}${hex(d4)}-'
      '${suffix.toRadixString(16).padLeft(2, '0').toUpperCase()}';
}

/// Services that change vehicle state — the UI must ask for explicit
/// confirmation before sending these from the raw console.
const Set<int> writeServices = {
  0x2E, // WriteDataByIdentifier
  0x2F, // InputOutputControlByIdentifier
  0x31, // RoutineControl
  0x34, // RequestDownload
  0x36, // TransferData
  0x37, // RequestTransferExit
  0x14, // ClearDiagnosticInformation
  0x11, // ECUReset
  0x28, // CommunicationControl
  0x85, // ControlDTCSetting
};

/// Generic UDS engine over ELM327 + ISO-TP. Works with any module profile
/// (built-in, JSON-loaded, or user-defined at runtime) and any UDS service
/// via [rawRequest] — FORD_LAB is not limited to a fixed feature list.
class FordUdsEngine {
  FordUdsEngine(this.elm, {SecurityAccessRegistry? security})
      : security = security ?? SecurityAccessRegistry();

  final Elm327 elm;
  final SecurityAccessRegistry security;

  /// Optional raw-traffic logger for the console screen.
  void Function(String line)? onTraffic;

  void _log(String line) => onTraffic?.call(line);

  /// Sends one UDS request payload to [module] and returns the positive
  /// response payload. Handles ISO-TP segmentation/reassembly, flow
  /// control, and 0x78 response-pending. Throws [UdsNegativeResponse]
  /// on 0x7F, [TransportException] on timeout/no data.
  Future<List<int>> rawRequest(
    FordModule module,
    List<int> payload, {
    Duration timeout = const Duration(seconds: 5),
  }) async {
    await elm.selectModule(
      requestId: module.requestId,
      responseId: module.responseId,
      bus: module.bus,
    );
    _log('>> ${module.id} ${bytesToHex(payload, spaces: true)}');

    final frames = isoTpEncode(payload);
    final assembler = IsoTpAssembler(responseId: module.responseId);
    final deadline = DateTime.now().add(timeout);

    for (var i = 0; i < frames.length; i++) {
      final replies = await elm.sendFrame(frames[i], timeout: timeout);
      for (final f in replies) {
        assembler.addFrame(f);
      }
      // Multi-frame request: wait for flow control before continuing.
      // (ELM327 clones usually buffer; we simply proceed frame by frame.)
    }

    while (!assembler.isComplete) {
      if (assembler.state == IsoTpState.error) {
        throw TransportException('ISO-TP error: ${assembler.error}');
      }
      if (DateTime.now().isAfter(deadline)) {
        throw TransportException(
          'No response from ${module.id} '
          '(${module.responseIdHex}) — check ignition, bus and adapter.',
        );
      }
      if (assembler.needsFlowControl) {
        final replies = await elm.sendFrame(flowControlFrame);
        for (final f in replies) {
          assembler.addFrame(f);
        }
      } else if (assembler.state == IsoTpState.idle) {
        // Nothing received yet: poll by re-reading with a short wait.
        // The ELM prompt already returned; give the module a moment and
        // ask the adapter for any buffered frames via a no-op frame read.
        await Future<void>.delayed(const Duration(milliseconds: 50));
        final replies = await elm.sendFrame(flowControlFrame);
        for (final f in replies) {
          assembler.addFrame(f);
        }
      } else {
        await Future<void>.delayed(const Duration(milliseconds: 20));
        final replies = await elm.sendFrame(flowControlFrame);
        for (final f in replies) {
          assembler.addFrame(f);
        }
      }
    }

    final response = assembler.payload;
    _log('<< ${module.id} ${bytesToHex(response, spaces: true)}');

    if (response.length >= 3 && response[0] == 0x7F) {
      final nrc = response[2];
      if (nrc == 0x78) {
        // Response pending: wait and read the real response.
        await Future<void>.delayed(const Duration(milliseconds: 300));
        return _readPending(module, payload, deadline);
      }
      throw UdsNegativeResponse(response[1], nrc);
    }
    return response;
  }

  Future<List<int>> _readPending(
    FordModule module,
    List<int> originalPayload,
    DateTime deadline,
  ) async {
    final assembler = IsoTpAssembler(responseId: module.responseId);
    while (!assembler.isComplete && DateTime.now().isBefore(deadline)) {
      final replies = await elm.sendFrame(flowControlFrame);
      for (final f in replies) {
        assembler.addFrame(f);
      }
      if (!assembler.isComplete) {
        await Future<void>.delayed(const Duration(milliseconds: 100));
      }
    }
    if (!assembler.isComplete) {
      throw TransportException('Timed out waiting for pending response');
    }
    final response = assembler.payload;
    _log('<< ${module.id} ${bytesToHex(response, spaces: true)}');
    if (response.length >= 3 && response[0] == 0x7F) {
      throw UdsNegativeResponse(response[1], response[2]);
    }
    return response;
  }

  /// Probes each module profile (tester-present, falling back to VIN read)
  /// and returns the ones that answer. Idea: address-list scanning as in
  /// open-source tools like Caruspex/DDT4ALL (see THIRD_PARTY_NOTICES).
  Future<List<FordModule>> scanModules(
    List<FordModule> candidates, {
    void Function(FordModule module, bool present)? onResult,
  }) async {
    final present = <FordModule>[];
    for (final module in candidates) {
      var ok = false;
      try {
        await rawRequest(
          module,
          const [0x3E, 0x00],
          timeout: const Duration(seconds: 2),
        );
        ok = true;
      } catch (_) {
        try {
          await readVin(module);
          ok = true;
        } catch (_) {
          ok = false;
        }
      }
      if (ok) present.add(module);
      onResult?.call(module, ok);
    }
    return present;
  }

  // --- Sessions -----------------------------------------------------------
  Future<List<int>> startSession(FordModule module, int session) =>
      rawRequest(module, [0x10, session]);

  Future<List<int>> extendedSession(FordModule module) =>
      startSession(module, 0x03);

  Future<List<int>> programmingSession(FordModule module) =>
      startSession(module, 0x02);

  Future<void> testerPresent(FordModule module) async {
    await rawRequest(module, const [0x3E, 0x00]);
  }

  Future<List<int>> ecuReset(FordModule module, {int type = 0x01}) =>
      rawRequest(module, [0x11, type]);

  // --- Identification / DIDs ---------------------------------------------
  Future<List<int>> readDid(FordModule module, int did) async {
    final r = await rawRequest(module, [0x22, (did >> 8) & 0xFF, did & 0xFF]);
    if (r.length < 3 || r[0] != 0x62) {
      throw TransportException('Unexpected DID response: ${bytesToHex(r)}');
    }
    return r.sublist(3);
  }

  Future<String> readVin(FordModule module) async {
    final data = await readDid(module, 0xF190);
    return String.fromCharCodes(
      data.where((b) => b >= 0x20 && b < 0x7F),
    ).trim();
  }

  /// Writes a DID (service 0x2E). Caller is responsible for session,
  /// security access, backup and user confirmation.
  Future<void> writeDid(FordModule module, int did, List<int> data) async {
    final r = await rawRequest(
      module,
      [0x2E, (did >> 8) & 0xFF, did & 0xFF, ...data],
    );
    if (r.isEmpty || r[0] != 0x6E) {
      throw TransportException('Unexpected write response: ${bytesToHex(r)}');
    }
  }

  // --- DTCs ---------------------------------------------------------------
  Future<List<Dtc>> readDtcs(FordModule module) async {
    final r = await rawRequest(module, const [0x19, 0x02, 0x8F]);
    if (r.length < 3 || r[0] != 0x59) {
      throw TransportException('Unexpected DTC response: ${bytesToHex(r)}');
    }
    final dtcs = <Dtc>[];
    // r[1]=sub-function, r[2]=status availability mask, then 4-byte DTCs.
    for (var i = 3; i + 3 < r.length; i += 4) {
      dtcs.add(
        Dtc(decodeDtcCode(r.sublist(i, i + 3)), r[i + 3]),
      );
    }
    return dtcs;
  }

  Future<void> clearDtcs(FordModule module) async {
    await rawRequest(module, const [0x14, 0xFF, 0xFF, 0xFF]);
  }

  // --- Routine / IO control ------------------------------------------------
  /// RoutineControl 0x31. [controlType]: 0x01 start, 0x02 stop, 0x03 results.
  Future<List<int>> routineControl(
    FordModule module,
    int controlType,
    int routineId, [
    List<int> optionRecord = const [],
  ]) =>
      rawRequest(module, [
        0x31,
        controlType,
        (routineId >> 8) & 0xFF,
        routineId & 0xFF,
        ...optionRecord,
      ]);

  /// InputOutputControlByIdentifier 0x2F.
  /// [controlParameter]: 0x00 return control, 0x01 reset to default,
  /// 0x02 freeze current state, 0x03 short-term adjustment.
  Future<List<int>> ioControl(
    FordModule module,
    int did,
    int controlParameter, [
    List<int> controlState = const [],
  ]) =>
      rawRequest(module, [
        0x2F,
        (did >> 8) & 0xFF,
        did & 0xFF,
        controlParameter,
        ...controlState,
      ]);

  // --- Security access (user-supplied algorithm only) ----------------------
  /// Performs the 0x27 seed/key handshake using an algorithm the user
  /// registered in [security]. FORD_LAB ships no proprietary algorithms.
  Future<void> unlockSecurity(FordModule module, int level) async {
    final algorithm = security.lookup(module.id, level);
    if (algorithm == null) {
      throw SecurityAccessNotConfigured(module.id, level);
    }
    final seedResponse = await rawRequest(module, [0x27, level]);
    if (seedResponse.length < 2 || seedResponse[0] != 0x67) {
      throw TransportException(
        'Unexpected seed response: ${bytesToHex(seedResponse)}',
      );
    }
    final seed = seedResponse.sublist(2);
    if (seed.every((b) => b == 0)) {
      return; // Already unlocked.
    }
    final key = algorithm(seed);
    await rawRequest(module, [0x27, level + 1, ...key]);
  }

  // --- As-Built -------------------------------------------------------------
  /// Reads one As-Built block (DID 0xDE00+index). Returns null when the
  /// module rejects the DID (block does not exist on this vehicle).
  Future<AsBuiltBlock?> readAsBuiltBlock(
    FordModule module,
    int blockIndex,
  ) async {
    try {
      final data = await readDid(module, 0xDE00 + blockIndex);
      if (data.isEmpty) return null;
      // Last byte is the module-stored checksum.
      final blockData = data.sublist(0, data.length - 1);
      return AsBuiltBlock(
        moduleAddress: module.asBuiltAddress,
        blockIndex: blockIndex,
        data: blockData,
      );
    } on UdsNegativeResponse {
      return null;
    }
  }

  /// Reads all As-Built blocks of a module into a backup object.
  Future<AsBuiltBackup> backupAsBuilt(
    FordModule module, {
    String? vin,
    void Function(int done, int total)? onProgress,
  }) async {
    final total = module.asBuiltBlocks > 0 ? module.asBuiltBlocks : 20;
    final blocks = <AsBuiltBlock>[];
    for (var i = 1; i <= total; i++) {
      final block = await readAsBuiltBlock(module, i);
      if (block != null) blocks.add(block);
      onProgress?.call(i, total);
    }
    return AsBuiltBackup(
      moduleName: module.id,
      moduleAddress: module.asBuiltAddress,
      blocks: blocks,
      vin: vin,
    );
  }

  /// Guarded As-Built write. Refuses unless:
  ///  * [backupExported] is true (caller exported a backup first),
  ///  * [confirmed] is true (explicit user confirmation in the UI).
  /// Security access / session handling is the caller's job; if the module
  /// answers NRC 0x33 the caller may unlock via a user-registered
  /// algorithm and retry. After writing, the block is read back and
  /// verified byte-for-byte.
  ///
  /// WARNING: never use this to flash VBF firmware or heavy PCM updates,
  /// especially over Bluetooth. As-Built writes are small configuration
  /// blocks only.
  Future<void> writeAsBuiltBlock(
    FordModule module,
    AsBuiltBlock block, {
    required bool backupExported,
    required bool confirmed,
  }) async {
    if (!backupExported) {
      throw StateError(
        'Refusing As-Built write: export a backup of ${module.id} first.',
      );
    }
    if (!confirmed) {
      throw StateError('Refusing As-Built write: not confirmed by user.');
    }
    await writeDid(module, block.did, block.withChecksum);
    final readBack = await readAsBuiltBlock(module, block.blockIndex);
    if (readBack == null ||
        bytesToHex(readBack.data) != bytesToHex(block.data)) {
      throw TransportException(
        'As-Built write verification failed for ${block.label}. '
        'Restore from backup and check the module.',
      );
    }
  }
}
