import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/data/ford_live_pids.dart';
import '../core/data/language_region.dart';
import '../core/data/sync_apim.dart';
import '../core/data/ford_modules.dart';
import '../core/models/hex.dart';
import '../core/services/as_built_codec.dart';
import '../core/services/ford_uds_engine.dart';
import '../core/services/vehicle_transport.dart';
import 'controller.dart';

Future<bool> confirmDialog(
  BuildContext context, {
  required String title,
  required String body,
}) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: Text(body),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(ctx, true),
          child: const Text('Confirm'),
        ),
      ],
    ),
  );
  return result ?? false;
}

void showError(BuildContext context, Object error) {
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
        content: Text(error.toString()), duration: const Duration(seconds: 6)),
  );
}

// ---------------------------------------------------------------------------
// Connect
// ---------------------------------------------------------------------------
class ConnectScreen extends StatefulWidget {
  const ConnectScreen({super.key, required this.controller});
  final FordLabController controller;

  @override
  State<ConnectScreen> createState() => _ConnectScreenState();
}

class _ConnectScreenState extends State<ConnectScreen> {
  List<TransportDevice> _btDevices = [];
  List<TransportDevice> _usbDevices = [];
  bool _scanning = false;

  FordLabController get c => widget.controller;

  Future<void> _scan() async {
    setState(() => _scanning = true);
    try {
      final bt = await c.native.listBluetoothDevices();
      final usb = await c.native.listUsbDevices();
      setState(() {
        _btDevices = bt;
        _usbDevices = usb;
      });
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _scanning = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: c,
      builder: (context, _) => ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text(
            'FORD_LAB',
            style: TextStyle(fontSize: 28, fontWeight: FontWeight.bold),
          ),
          const Text(
            'Open-source Ford diagnostics & programming — ELM327 / UDS / As-Built',
          ),
          const SizedBox(height: 16),
          if (c.connected)
            Card(
              child: ListTile(
                leading: const Icon(Icons.link, color: Colors.green),
                title: Text('Connected: ${c.connectionLabel}'),
                subtitle: Text(c.adapterId ?? ''),
                trailing: TextButton(
                  onPressed: c.disconnect,
                  child: const Text('Disconnect'),
                ),
              ),
            )
          else ...[
            FilledButton.icon(
              onPressed: c.connecting ? null : c.connectMock,
              icon: const Icon(Icons.science),
              label: const Text('Connect to Mock ECU (no hardware)'),
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: _scanning ? null : _scan,
              icon: const Icon(Icons.search),
              label: Text(
                _scanning ? 'Scanning…' : 'Find Bluetooth / USB adapters',
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'Pair the ELM327 in Android Bluetooth settings first. '
              'For MS-CAN modules (DDM/PDM) use an adapter with an HS/MS '
              'switch or OBDLink.',
              style: TextStyle(fontSize: 12),
            ),
          ],
          if (c.lastError != null) ...[
            const SizedBox(height: 12),
            Text(c.lastError!, style: const TextStyle(color: Colors.red)),
          ],
          if (_btDevices.isNotEmpty) ...[
            const SizedBox(height: 16),
            const Text('Bluetooth',
                style: TextStyle(fontWeight: FontWeight.bold)),
            ..._btDevices.map(
              (d) => ListTile(
                leading: const Icon(Icons.bluetooth),
                title: Text(d.name),
                subtitle: Text(d.toString()),
                onTap: () async {
                  try {
                    await c.connectDevice(d);
                  } catch (e) {
                    if (mounted) showError(context, e);
                  }
                },
              ),
            ),
          ],
          if (_usbDevices.isNotEmpty) ...[
            const SizedBox(height: 16),
            const Text('USB', style: TextStyle(fontWeight: FontWeight.bold)),
            ..._usbDevices.map(
              (d) => ListTile(
                leading: const Icon(Icons.usb),
                title: Text(d.name),
                subtitle: Text(d.toString()),
                onTap: () async {
                  try {
                    await c.connectDevice(d);
                  } catch (e) {
                    if (mounted) showError(context, e);
                  }
                },
              ),
            ),
          ],
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Modules
// ---------------------------------------------------------------------------
class ModuleListScreen extends StatelessWidget {
  const ModuleListScreen({super.key, required this.controller});
  final FordLabController controller;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) => Scaffold(
        body: ListView.builder(
          itemCount: controller.modules.length,
          itemBuilder: (context, i) {
            final m = controller.modules[i];
            return ListTile(
              leading: CircleAvatar(child: Text(m.id.substring(0, 1))),
              title: Text(m.name),
              subtitle: Text(
                'Req ${m.requestIdHex} · Resp ${m.responseIdHex} · '
                '${m.bus.name} · As-Built ${m.asBuiltBlocks} blocks',
              ),
              trailing: const Icon(Icons.chevron_right),
              onTap: () {
                if (!controller.connected) {
                  showError(context, 'Connect to an adapter first');
                  return;
                }
                Navigator.push(
                  context,
                  MaterialPageRoute<void>(
                    builder: (_) =>
                        ModuleScreen(controller: controller, module: m),
                  ),
                );
              },
            );
          },
        ),
        floatingActionButton: Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            FloatingActionButton.extended(
              heroTag: 'scan',
              onPressed: () => _scanModules(context),
              icon: const Icon(Icons.radar),
              label: const Text('Scan modules'),
            ),
            const SizedBox(width: 8),
            FloatingActionButton.extended(
              heroTag: 'custom',
              onPressed: () => _addCustomModule(context),
              icon: const Icon(Icons.add),
              label: const Text('Custom module'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _scanModules(BuildContext context) async {
    final engine = controller.engine;
    if (engine == null) {
      showError(context, 'Connect to an adapter first');
      return;
    }
    final results = <String>[];
    try {
      final present = await engine.scanModules(
        controller.modules,
        onResult: (m, ok) => results.add('${m.id}: ${ok ? 'present' : '—'}'),
      );
      if (context.mounted) {
        await showDialog<void>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: Text('Module scan — ${present.length} present'),
            content: SingleChildScrollView(
              child: Text(results.join('\n')),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('OK'),
              ),
            ],
          ),
        );
      }
    } catch (e) {
      if (context.mounted) showError(context, e);
    }
  }

  Future<void> _addCustomModule(BuildContext context) async {
    final nameCtrl = TextEditingController();
    final reqCtrl = TextEditingController(text: '7E0');
    final respCtrl = TextEditingController(text: '7E8');
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Custom module (any Ford module)'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: nameCtrl,
              decoration: const InputDecoration(labelText: 'Name / ID'),
            ),
            TextField(
              controller: reqCtrl,
              decoration: const InputDecoration(
                labelText: 'Request CAN ID (hex)',
              ),
            ),
            TextField(
              controller: respCtrl,
              decoration: const InputDecoration(
                labelText: 'Response CAN ID (hex)',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Add'),
          ),
        ],
      ),
    );
    if (ok != true || nameCtrl.text.trim().isEmpty) return;
    final req = int.tryParse(reqCtrl.text.trim(), radix: 16);
    final resp = int.tryParse(respCtrl.text.trim(), radix: 16);
    if (req == null || resp == null) return;
    controller.addCustomModule(
      FordModule(
        id: nameCtrl.text.trim().toUpperCase(),
        name: nameCtrl.text.trim(),
        requestId: req,
        responseId: resp,
        asBuiltAddress: req,
        bus: BusSpeed.hsCan500k,
        asBuiltBlocks: 20,
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// One module: VIN, DTCs, DIDs, session, reset, As-Built entry
// ---------------------------------------------------------------------------
class ModuleScreen extends StatefulWidget {
  const ModuleScreen({
    super.key,
    required this.controller,
    required this.module,
  });
  final FordLabController controller;
  final FordModule module;

  @override
  State<ModuleScreen> createState() => _ModuleScreenState();
}

class _ModuleScreenState extends State<ModuleScreen> {
  String? _vin;
  List<Dtc>? _dtcs;
  bool _busy = false;
  final _didCtrl = TextEditingController(text: 'F190');
  String? _didResult;

  FordUdsEngine get engine => widget.controller.engine!;
  FordModule get m => widget.module;

  Future<void> _run(Future<void> Function() action) async {
    setState(() => _busy = true);
    try {
      await action();
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(m.name)),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton(
                onPressed: _busy
                    ? null
                    : () => _run(() async {
                          final vin = await engine.readVin(m);
                          setState(() => _vin = vin);
                        }),
                child: const Text('Read VIN'),
              ),
              FilledButton(
                onPressed: _busy
                    ? null
                    : () => _run(() async {
                          final dtcs = await engine.readDtcs(m);
                          setState(() => _dtcs = dtcs);
                        }),
                child: const Text('Read DTCs'),
              ),
              OutlinedButton(
                onPressed: _busy
                    ? null
                    : () async {
                        final ok = await confirmDialog(
                          context,
                          title: 'Clear DTCs?',
                          body:
                              'Clear all diagnostic trouble codes in ${m.id}?',
                        );
                        if (!ok) return;
                        await _run(() async {
                          await engine.clearDtcs(m);
                          setState(() => _dtcs = []);
                        });
                      },
                child: const Text('Clear DTCs'),
              ),
              OutlinedButton(
                onPressed: _busy
                    ? null
                    : () => _run(() async {
                          await engine.extendedSession(m);
                          if (mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text('Extended session started'),
                              ),
                            );
                          }
                        }),
                child: const Text('Extended session (10 03)'),
              ),
              OutlinedButton(
                onPressed: _busy
                    ? null
                    : () async {
                        final ok = await confirmDialog(
                          context,
                          title: 'Reset module?',
                          body: 'Send ECU reset (11 01) to ${m.id}?',
                        );
                        if (!ok) return;
                        await _run(() => engine.ecuReset(m));
                      },
                child: const Text('ECU reset'),
              ),
              FilledButton.tonal(
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute<void>(
                    builder: (_) => AsBuiltScreen(
                      controller: widget.controller,
                      module: m,
                    ),
                  ),
                ),
                child: const Text('As-Built'),
              ),
            ],
          ),
          if (_vin != null) ...[
            const SizedBox(height: 16),
            SelectableText('VIN: $_vin',
                style:
                    const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          ],
          if (_dtcs != null) ...[
            const SizedBox(height: 16),
            Text('DTCs (${_dtcs!.length})',
                style: const TextStyle(fontWeight: FontWeight.bold)),
            if (_dtcs!.isEmpty) const Text('No DTCs stored.'),
            ..._dtcs!.map(
              (d) => ListTile(
                dense: true,
                leading: Icon(
                  d.warningIndicator ? Icons.warning : Icons.info_outline,
                  color: d.confirmed ? Colors.red : Colors.orange,
                ),
                title: Text(d.code),
                subtitle: Text(d.toString()),
              ),
            ),
          ],
          const Divider(height: 32),
          const Text('Read any DID (22)',
              style: TextStyle(fontWeight: FontWeight.bold)),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _didCtrl,
                  decoration: const InputDecoration(
                    labelText: 'DID (hex, e.g. F190)',
                  ),
                ),
              ),
              const SizedBox(width: 8),
              FilledButton(
                onPressed: _busy
                    ? null
                    : () => _run(() async {
                          final did =
                              int.parse(_didCtrl.text.trim(), radix: 16);
                          final data = await engine.readDid(m, did);
                          final ascii = String.fromCharCodes(
                            data.where((b) => b >= 0x20 && b < 0x7F),
                          );
                          setState(
                            () => _didResult = '${bytesToHex(data, spaces: true)}'
                                '${ascii.length >= 3 ? '\nASCII: $ascii' : ''}',
                          );
                        }),
                child: const Text('Read'),
              ),
            ],
          ),
          if (m.dids.isNotEmpty) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              children: m.dids
                  .map(
                    (d) => ActionChip(
                      label: Text(
                        '${d.did.toRadixString(16).toUpperCase().padLeft(4, '0')} ${d.name}',
                      ),
                      onPressed: () => setState(
                        () => _didCtrl.text = d.did
                            .toRadixString(16)
                            .toUpperCase()
                            .padLeft(4, '0'),
                      ),
                    ),
                  )
                  .toList(),
            ),
          ],
          if (_didResult != null) ...[
            const SizedBox(height: 8),
            SelectableText(_didResult!),
          ],
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Live data
// ---------------------------------------------------------------------------
class LiveDataScreen extends StatefulWidget {
  const LiveDataScreen({super.key, required this.controller});
  final FordLabController controller;

  @override
  State<LiveDataScreen> createState() => _LiveDataScreenState();
}

class _LiveDataScreenState extends State<LiveDataScreen> {
  final Map<String, LivePidReading> _readings = {
    for (final pid in fordLivePids) pid.id: LivePidReading(),
  };
  final Set<String> _selected = {'rpm', 'ect', 'tft', 'battery'};
  Timer? _timer;
  bool _polling = false;

  /// A slow poll (adapter timeouts can take seconds) must never overlap
  /// the next timer tick — overlapping polls would interleave requests
  /// on the same adapter and let stale values overwrite fresh ones.
  bool _pollInFlight = false;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_onControllerChanged);
  }

  void _onControllerChanged() {
    // Disconnecting (from the Connect tab) stops polling instead of
    // leaving a timer running against a dead engine that would silently
    // resume on the next connection.
    if (!widget.controller.connected && _polling) {
      _timer?.cancel();
      _polling = false;
    }
    if (mounted) setState(() {});
  }

  Future<void> _pollOnce() async {
    final engine = widget.controller.engine;
    if (engine == null || _pollInFlight) return;
    _pollInFlight = true;
    try {
      for (final pid in fordLivePids.where((p) => _selected.contains(p.id))) {
        // Stop mid-poll if the user disconnected or deselected this PID.
        if (!mounted ||
            widget.controller.engine != engine ||
            !_selected.contains(pid.id)) {
          break;
        }
        final reading = _readings[pid.id]!;
        try {
          final module = widget.controller.moduleById(pid.moduleId);
          final resp = await engine.rawRequest(module, pid.request);
          final data = extractLiveData(pid, resp);
          if (data == null) {
            reading.recordFailure();
          } else {
            reading.record(pid.convert(data), DateTime.now());
          }
        } catch (_) {
          reading.recordFailure();
        }
        // Refresh after each PID: one slow module must not hold back
        // values that already arrived.
        if (mounted) setState(() {});
      }
    } finally {
      _pollInFlight = false;
    }
  }

  void _togglePolling() {
    if (_polling) {
      _timer?.cancel();
      setState(() => _polling = false);
    } else {
      _pollOnce();
      _timer = Timer.periodic(const Duration(seconds: 1), (_) => _pollOnce());
      setState(() => _polling = true);
    }
  }

  void _onSelectionChanged(LivePid pid, bool on) {
    setState(() {
      if (on) {
        _selected.add(pid.id);
      } else {
        _selected.remove(pid.id);
      }
      // Nothing left to poll: stop instead of ticking an empty timer.
      if (_selected.isEmpty && _polling) {
        _timer?.cancel();
        _polling = false;
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    widget.controller.removeListener(_onControllerChanged);
    super.dispose();
  }

  String _subtitle(LivePid pid, LivePidReading reading) {
    final lines = <String>[
      pid.verified
          ? 'Standard formula'
          : '⚠ Verify scaling on vehicle. ${pid.note ?? ''}',
    ];
    if (reading.hasValue) {
      // Age only while polling: each poll rebuilds the list, so the age
      // stays true. After stopping it would freeze and lie.
      final age = _polling ? ' • ${reading.ageLabel(DateTime.now())}' : '';
      lines.add(
        'Min ${pid.formatValue(reading.min!)} • '
        'Max ${pid.formatValue(reading.max!)}$age',
      );
    }
    if (reading.lastPollFailed) {
      lines.add(
        reading.hasValue ? 'No response — showing last reading' : 'No response',
      );
    }
    return lines.join('\n');
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.controller.connected) {
      return const Center(child: Text('Connect to an adapter first'));
    }
    final hasReadings = _readings.values.any((r) => r.hasValue);
    return Scaffold(
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // Stacked full-width: side by side, the two labels overflow
          // on narrow phones.
          FilledButton.icon(
            onPressed: _selected.isEmpty ? null : _togglePolling,
            icon: Icon(_polling ? Icons.stop : Icons.play_arrow),
            label: Text(_polling ? 'Stop live data' : 'Start live data'),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: hasReadings
                ? () => setState(() {
                      for (final reading in _readings.values) {
                        reading.reset();
                      }
                    })
                : null,
            icon: const Icon(Icons.restart_alt),
            label: const Text('Reset min/max'),
          ),
          const SizedBox(height: 8),
          Text(
            _selected.isEmpty
                ? 'Select at least one value to poll.'
                : _polling
                    ? 'Polling ${_selected.length} value(s) every second.'
                    : '${_selected.length} value(s) selected.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 12),
          ...fordLivePids.map((pid) {
            final reading = _readings[pid.id]!;
            final failed = reading.lastPollFailed;
            return CheckboxListTile(
              value: _selected.contains(pid.id),
              onChanged: (on) => _onSelectionChanged(pid, on ?? false),
              title: Text('${pid.name} (${pid.moduleId})'),
              subtitle: Text(_subtitle(pid, reading)),
              secondary: Text(
                reading.hasValue ? pid.formatValue(reading.value!) : '—',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: failed ? Theme.of(context).colorScheme.error : null,
                ),
              ),
            );
          }),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// As-Built
// ---------------------------------------------------------------------------
class AsBuiltScreen extends StatefulWidget {
  const AsBuiltScreen({
    super.key,
    required this.controller,
    required this.module,
  });
  final FordLabController controller;
  final FordModule module;

  @override
  State<AsBuiltScreen> createState() => _AsBuiltScreenState();
}

class _AsBuiltScreenState extends State<AsBuiltScreen> {
  AsBuiltBackup? _backup;
  bool _busy = false;
  String _status = '';

  FordUdsEngine get engine => widget.controller.engine!;
  FordModule get m => widget.module;

  Future<void> _readAll() async {
    setState(() {
      _busy = true;
      _status = 'Reading As-Built blocks…';
    });
    try {
      String? vin;
      try {
        vin = await engine.readVin(m);
      } catch (_) {}
      final backup = await engine.backupAsBuilt(
        m,
        vin: vin,
        onProgress: (done, total) =>
            setState(() => _status = 'Reading block $done/$total…'),
      );
      setState(() {
        _backup = backup;
        _status = 'Read ${backup.blocks.length} blocks.';
      });
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _exportBackup() async {
    final backup = _backup;
    if (backup == null) return;
    final json = widget.controller.exportBackupJson(backup.toJson());
    await Clipboard.setData(ClipboardData(text: json));
    widget.controller.backupExportedFor.add(m.id);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Backup copied to clipboard (JSON)')),
      );
      setState(() {});
    }
  }

  Future<void> _editBlock(AsBuiltBlock block) async {
    final ctrl = TextEditingController(text: bytesToHex(block.data));
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Edit ${block.label}'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              '⚠ Changing As-Built data modifies vehicle configuration. '
              'Export a backup first. Never flash VBF firmware over Bluetooth.',
              style: TextStyle(color: Colors.red),
            ),
            TextField(
              controller: ctrl,
              decoration: const InputDecoration(
                labelText: 'Data bytes (hex, checksum auto)',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Review diff'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    final List<int> newData;
    try {
      newData = hexToBytes(ctrl.text);
    } catch (e) {
      if (mounted) showError(context, e);
      return;
    }
    final diffs = diffBytes(block.data, newData);
    if (diffs.isEmpty) {
      if (mounted) showError(context, 'No changes');
      return;
    }
    if (!mounted) return;
    final confirmed = await confirmDialog(
      context,
      title: 'Write ${block.label}?',
      body: 'Changes:\n${diffs.join('\n')}\n\n'
          'New checksum: '
          '${asBuiltChecksum(block.blockIndex, newData).toRadixString(16).toUpperCase().padLeft(2, '0')}',
    );
    if (!confirmed) return;
    setState(() => _busy = true);
    try {
      await engine.extendedSession(m);
      // Best-effort security unlock with a user-registered algorithm.
      try {
        await engine.unlockSecurity(m, 0x01);
      } catch (_) {
        // Mock accepts via registered algorithm only; real modules may
        // not need security for As-Built, or the user must register one.
      }
      await engine.writeAsBuiltBlock(
        m,
        block.copyWithData(newData),
        backupExported: widget.controller.backupExportedFor.contains(m.id),
        confirmed: true,
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('${block.label} written & verified')),
        );
      }
      await _readAll();
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('As-Built — ${m.id}')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text(
            'Always export a backup before writing. As-Built writes are '
            'small configuration blocks only — never flash VBF firmware '
            'or heavy PCM updates, especially over Bluetooth.',
            style: TextStyle(color: Colors.red),
          ),
          if (m.id == 'APIM') ...[
            const SizedBox(height: 8),
            const Text(apimSyncGuidance, style: TextStyle(fontSize: 12)),
          ],
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            children: [
              FilledButton(
                onPressed: _busy ? null : _readAll,
                child: const Text('Read all blocks'),
              ),
              OutlinedButton(
                onPressed: _backup == null ? null : _exportBackup,
                child: const Text('Export backup (copy JSON)'),
              ),
              OutlinedButton(
                onPressed: _backup == null
                    ? null
                    : () async {
                        await Clipboard.setData(
                          ClipboardData(text: _backup!.toAbt()),
                        );
                        widget.controller.backupExportedFor.add(m.id);
                        if (mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text(
                                'Backup copied as FORScan-style .abt text',
                              ),
                            ),
                          );
                          setState(() {});
                        }
                      },
                child: const Text('Export .abt'),
              ),
            ],
          ),
          if (_status.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(_status),
          ],
          if (_backup != null) ...[
            const SizedBox(height: 12),
            ..._backup!.blocks.map(
              (b) => ListTile(
                dense: true,
                title: Text(b.label),
                subtitle: Text(b.toString()),
                trailing: const Icon(Icons.edit),
                onTap: _busy ? null : () => _editBlock(b),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Raw UDS console
// ---------------------------------------------------------------------------
class ConsoleScreen extends StatefulWidget {
  const ConsoleScreen({super.key, required this.controller});
  final FordLabController controller;

  @override
  State<ConsoleScreen> createState() => _ConsoleScreenState();
}

class _ConsoleScreenState extends State<ConsoleScreen> {
  final _cmdCtrl = TextEditingController(text: '22 F1 90');
  FordModule? _module;
  bool _busy = false;

  Future<void> _send() async {
    final engine = widget.controller.engine;
    final module = _module ?? widget.controller.modules.first;
    if (engine == null) return;
    final List<int> payload;
    try {
      payload = hexToBytes(_cmdCtrl.text);
    } catch (e) {
      showError(context, e);
      return;
    }
    if (payload.isEmpty) return;
    if (writeServices.contains(payload[0])) {
      final ok = await confirmDialog(
        context,
        title: 'Write-type service',
        body: 'Service 0x${payload[0].toRadixString(16).toUpperCase()} '
            'changes vehicle state on ${module.id}. '
            'Payload: ${bytesToHex(payload, spaces: true)}\n\nSend it?',
      );
      if (!ok) return;
    }
    setState(() => _busy = true);
    try {
      await engine.rawRequest(module, payload);
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    return ListenableBuilder(
      listenable: c,
      builder: (context, _) => Scaffold(
        body: Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  DropdownButton<FordModule>(
                    value: _module ?? c.modules.first,
                    items: c.modules
                        .map(
                          (m) => DropdownMenuItem(value: m, child: Text(m.id)),
                        )
                        .toList(),
                    onChanged: (m) => setState(() => _module = m),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: _cmdCtrl,
                      decoration: const InputDecoration(
                        labelText:
                            'UDS request (hex) e.g. 22 F1 90, 31 01 FF 00',
                      ),
                    ),
                  ),
                  FilledButton(
                    onPressed: (!c.connected || _busy) ? null : _send,
                    child: const Text('Send'),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: ListView.builder(
                padding: const EdgeInsets.all(12),
                itemCount: c.trafficLog.length,
                itemBuilder: (context, i) => SelectableText(
                  c.trafficLog[i],
                  style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Language & Region (اللغة والمنطقة)
// ---------------------------------------------------------------------------
class LanguageRegionScreen extends StatefulWidget {
  const LanguageRegionScreen({super.key, required this.controller});
  final FordLabController controller;

  @override
  State<LanguageRegionScreen> createState() => _LanguageRegionScreenState();
}

class _LanguageRegionScreenState extends State<LanguageRegionScreen> {
  LanguageOption _language = languageOptions.first; // Arabic.
  RegionOption _region = regionByCode('OM')!; // Default: Arabic + Oman.
  bool _includeAcm = true;
  bool _busy = false;
  bool _backupExported = false;
  LanguageRegionPlan? _plan;
  String _status = '';

  FordLabController get c => widget.controller;

  Future<AsBuiltBlock?> _read(String moduleId, int block) async {
    try {
      return await c.engine!.readAsBuiltBlock(c.moduleById(moduleId), block);
    } catch (_) {
      return null;
    }
  }

  Future<void> _readCurrent() async {
    if (c.engine == null) {
      showError(context, 'Connect to an adapter (or Mock ECU) first');
      return;
    }
    setState(() {
      _busy = true;
      _backupExported = false;
      _status = 'Reading APIM / IPC / ACM country codes…';
    });
    try {
      final apim = await _read('APIM', 2);
      final ipc = await _read('IPC', 4);
      final acm = _includeAcm ? await _read('ACM', 4) : null;
      setState(() {
        _plan = buildLanguageRegionPlan(
          region: _region,
          apimBlock2: apim,
          ipcBlock4: ipc,
          acmBlock4: acm,
          includeAcm: _includeAcm,
        );
        _status =
            'Current: ${_plan!.currentCodes.entries.map((e) => '${e.key}=${e.value ?? '?'}').join(' · ')}';
      });
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _exportBackup() async {
    final plan = _plan;
    if (plan == null) return;
    final sb = StringBuffer()
      ..writeln(';FORD_LAB Language & Region backup (before change)')
      ..writeln(';Target: ${plan.region.countryCode} '
          '${plan.region.countryName}');
    for (final change in plan.changes) {
      final backup = AsBuiltBackup(
        moduleName: change.moduleId,
        moduleAddress: change.before.moduleAddress,
        blocks: [change.before],
      );
      sb.writeln(backup.toAbt());
      c.backupExportedFor.add(change.moduleId);
    }
    await Clipboard.setData(ClipboardData(text: sb.toString()));
    setState(() => _backupExported = true);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Backup copied (.abt) — save it somewhere safe'),
        ),
      );
    }
  }

  Future<void> _apply() async {
    final plan = _plan;
    if (plan == null || !plan.hasChanges || c.engine == null) return;
    if (!_backupExported) {
      showError(context, 'Export the backup first');
      return;
    }
    final confirmed = await confirmDialog(
      context,
      title: 'Apply language & region?',
      body:
          '${plan.effectiveChanges.map((e) => '• ${e.description}').join('\n')}'
          '\n\n$languagePackWarning\n\n$masterResetGuidance',
    );
    if (!confirmed || !mounted) return;
    setState(() {
      _busy = true;
      _status = 'Writing…';
    });
    try {
      for (final change in plan.effectiveChanges) {
        final module = c.moduleById(change.moduleId);
        await c.engine!.extendedSession(module);
        try {
          await c.engine!.unlockSecurity(module, 0x01);
        } catch (_) {
          // No registered algorithm: module may not need security, or
          // the write will answer NRC 0x33 and surface as an error.
        }
        await c.engine!.writeAsBuiltBlock(
          module,
          change.after,
          backupExported: c.backupExportedFor.contains(change.moduleId),
          confirmed: true,
        );
        setState(() => _status = '${change.moduleId} written & verified');
      }
      setState(() => _status = 'Done. $masterResetGuidance');
      await _readCurrent();
    } catch (e) {
      if (mounted) showError(context, e);
      setState(() => _status = 'Stopped: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final plan = _plan;
    return ListenableBuilder(
      listenable: c,
      builder: (context, _) => ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text(
            'اللغة والمنطقة / Language & Region',
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          const Text(
            'For imported cars: sets the Ford country code in APIM/SYNC '
            '(7D0-02-01), IPC cluster (720-04-02) and optionally ACM '
            'radio region (727-04-01), which selects which languages '
            'the car offers — e.g. a Gulf (QA) config offers Arabic.',
          ),
          const SizedBox(height: 8),
          const Text(
            languagePackWarning,
            style: TextStyle(color: Colors.orange, fontSize: 12),
          ),
          const SizedBox(height: 16),
          DropdownMenu<LanguageOption>(
            initialSelection: _language,
            enableSearch: true,
            expandedInsets: EdgeInsets.zero,
            label: const Text('اللغة / Language'),
            dropdownMenuEntries: languageOptions
                .map(
                  (l) => DropdownMenuEntry(
                    value: l,
                    label: l.label,
                  ),
                )
                .toList(),
            onSelected: _busy
                ? null
                : (l) {
                    if (l == null) return;
                    setState(() {
                      _language = l;
                      // Auto-suggest a country offering this language.
                      _region = regionByCode(l.suggestedCountry) ??
                          regionsForLanguage(l).first;
                      _plan = null;
                      _backupExported = false;
                    });
                  },
          ),
          const SizedBox(height: 12),
          DropdownMenu<RegionOption>(
            key: ValueKey(
                'country-${_language.syncCode}-${_region.countryCode}'),
            initialSelection: _region,
            enableSearch: true,
            expandedInsets: EdgeInsets.zero,
            label: const Text('البلد / Country'),
            helperText:
                'Countries offering ${_language.nameEn} / بلدان توفر ${_language.nameAr}',
            dropdownMenuEntries: regionsForLanguage(_language)
                .map(
                  (r) => DropdownMenuEntry(
                    value: r,
                    label: '${r.countryNameAr} / ${r.countryName}'
                        '${r.confirmed ? '' : ' ⚠'}',
                  ),
                )
                .toList(),
            onSelected: _busy
                ? null
                : (r) => setState(() {
                      _region = r!;
                      _plan = null;
                      _backupExported = false;
                    }),
          ),
          const SizedBox(height: 4),
          const Text(
            '⚠ = country code not confirmed in public Ford references; '
            'verify before writing. Codes are handled internally — '
            'you only pick names.',
            style: TextStyle(fontSize: 11),
          ),
          SwitchListTile(
            title: const Text('Also set ACM radio tuner region (GCC etc.)'),
            value: _includeAcm,
            onChanged: _busy
                ? null
                : (v) => setState(() {
                      _includeAcm = v;
                      _plan = null;
                    }),
          ),
          const SizedBox(height: 8),
          FilledButton.icon(
            onPressed: _busy ? null : _readCurrent,
            icon: const Icon(Icons.search),
            label: const Text('Read current & preview changes'),
          ),
          if (_status.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text(_status),
          ],
          if (plan != null) ...[
            const SizedBox(height: 16),
            const Text(
              'Planned changes',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
            ...plan.changes.map(
              (change) => ListTile(
                dense: true,
                leading: Icon(
                  change.isNoop ? Icons.check_circle : Icons.edit,
                  color: change.isNoop ? Colors.green : Colors.orange,
                ),
                title: Text(change.description),
                subtitle: Text(
                  change.isNoop
                      ? 'Already set — no change'
                      : '${change.before}\n→ ${change.after}\n'
                          '${change.diffs.join(', ')}',
                ),
              ),
            ),
            const SizedBox(height: 8),
            ...plan.warnings.map(
              (w) => Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Text(w, style: const TextStyle(fontSize: 12)),
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: [
                OutlinedButton.icon(
                  onPressed: _busy ? null : _exportBackup,
                  icon: const Icon(Icons.backup),
                  label: Text(
                    _backupExported
                        ? 'Backup exported ✓'
                        : 'Export backup (copy .abt)',
                  ),
                ),
                FilledButton.icon(
                  onPressed: (_busy || !plan.hasChanges || !_backupExported)
                      ? null
                      : _apply,
                  icon: const Icon(Icons.language),
                  label: const Text('Apply (guarded write)'),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

// Re-export for main.dart convenience.
String prettyJson(Object? value) =>
    const JsonEncoder.withIndent('  ').convert(value);
