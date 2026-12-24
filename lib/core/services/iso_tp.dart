/// ISO 15765-2 (ISO-TP) framing for 11-bit CAN IDs, as seen through an
/// ELM327 with headers ON (ATH1), spaces OFF (ATS0) and CAN auto-formatting
/// OFF (ATCAF0). In that mode every line the adapter prints is one raw CAN
/// frame: `<3-hex-digit CAN ID><PCI byte><data...>`, e.g.
/// `7E8101462F1903146` = ID 7E8, first frame, total length 0x014.
library;

class CanFrame {
  const CanFrame(this.id, this.data);
  final int id;

  /// Frame payload including the ISO-TP PCI byte(s).
  final List<int> data;

  int get pciType => data.isEmpty ? -1 : (data[0] >> 4) & 0x0F;

  @override
  String toString() => '${id.toRadixString(16).toUpperCase().padLeft(3, '0')}:'
      '${data.map((b) => b.toRadixString(16).padLeft(2, '0').toUpperCase()).join()}';
}

/// Parses one ELM327 output line into a [CanFrame], or returns null for
/// non-frame lines (OK, SEARCHING..., NO DATA, prompts, ...).
CanFrame? parseElmLine(String line) {
  final clean = line.trim().replaceAll(' ', '').toUpperCase();
  // 3 hex ID + at least 1 PCI byte; data part must be whole bytes.
  if (clean.length < 5 || (clean.length - 3).isOdd) return null;
  if (!RegExp(r'^[0-9A-F]+$').hasMatch(clean)) return null;
  final id = int.tryParse(clean.substring(0, 3), radix: 16);
  if (id == null) return null;
  final data = <int>[];
  for (var i = 3; i + 1 < clean.length; i += 2) {
    data.add(int.parse(clean.substring(i, i + 2), radix: 16));
  }
  if (data.isEmpty || data.length > 8) return null;
  return CanFrame(id, data);
}

List<CanFrame> parseElmResponse(String raw) {
  final frames = <CanFrame>[];
  for (final line in raw.split(RegExp(r'[\r\n]+'))) {
    final f = parseElmLine(line);
    if (f != null) frames.add(f);
  }
  return frames;
}

enum IsoTpState { idle, receiving, complete, error }

/// Reassembles an ISO-TP message from CAN frames of one response ID.
/// Handles single frame (0x0), first frame (0x1) + consecutive frames (0x2)
/// with sequence-number checking. Flow-control frames (0x3) are reported
/// via [needsFlowControl] so the caller can answer after a first frame.
class IsoTpAssembler {
  IsoTpAssembler({required this.responseId});

  final int responseId;
  IsoTpState _state = IsoTpState.idle;
  final List<int> _buffer = [];
  int _expectedLength = 0;
  int _nextSequence = 1;
  String? error;

  IsoTpState get state => _state;
  bool get isComplete => _state == IsoTpState.complete;
  List<int> get payload => List.unmodifiable(_buffer);

  /// True right after a first frame: caller should send flow control
  /// (30 00 00) to the module's request ID.
  bool get needsFlowControl =>
      _state == IsoTpState.receiving && _buffer.length <= 6;

  void reset() {
    _state = IsoTpState.idle;
    _buffer.clear();
    _expectedLength = 0;
    _nextSequence = 1;
    error = null;
  }

  /// Feeds one frame. Returns true if the frame belonged to this message.
  bool addFrame(CanFrame frame) {
    if (frame.id != responseId || frame.data.isEmpty) return false;
    switch (frame.pciType) {
      case 0x0: // Single frame
        final len = frame.data[0] & 0x0F;
        if (len == 0 || len > frame.data.length - 1) {
          return _fail('Bad single-frame length $len');
        }
        _buffer
          ..clear()
          ..addAll(frame.data.sublist(1, 1 + len));
        _expectedLength = len;
        _state = IsoTpState.complete;
        return true;
      case 0x1: // First frame
        if (frame.data.length < 2) return _fail('Short first frame');
        _expectedLength = ((frame.data[0] & 0x0F) << 8) | frame.data[1];
        _buffer
          ..clear()
          ..addAll(frame.data.sublist(2));
        _nextSequence = 1;
        _state = _buffer.length >= _expectedLength
            ? IsoTpState.complete
            : IsoTpState.receiving;
        if (isComplete) _trim();
        return true;
      case 0x2: // Consecutive frame
        if (_state != IsoTpState.receiving) {
          return _fail('Consecutive frame without first frame');
        }
        final seq = frame.data[0] & 0x0F;
        if (seq != _nextSequence) {
          return _fail('Sequence mismatch: got $seq, want $_nextSequence');
        }
        _nextSequence = (_nextSequence + 1) & 0x0F;
        _buffer.addAll(frame.data.sublist(1));
        if (_buffer.length >= _expectedLength) {
          _trim();
          _state = IsoTpState.complete;
        }
        return true;
      case 0x3: // Flow control (for our transmissions) — not payload.
        return true;
      default:
        return _fail('Unknown PCI type ${frame.pciType}');
    }
  }

  bool _fail(String message) {
    _state = IsoTpState.error;
    error = message;
    return true;
  }

  void _trim() {
    if (_buffer.length > _expectedLength) {
      _buffer.removeRange(_expectedLength, _buffer.length);
    }
  }
}

/// Splits a request payload into ISO-TP frame payloads (PCI included),
/// ready to hand to the ELM327 one frame at a time with ATCAF0.
List<List<int>> isoTpEncode(List<int> payload) {
  if (payload.isEmpty) {
    throw ArgumentError('Cannot encode empty payload');
  }
  if (payload.length <= 7) {
    return [
      [payload.length, ...payload],
    ];
  }
  if (payload.length > 0xFFF) {
    throw ArgumentError('Payload too large for classic ISO-TP: '
        '${payload.length} bytes');
  }
  final frames = <List<int>>[
    [
      0x10 | ((payload.length >> 8) & 0x0F),
      payload.length & 0xFF,
      ...payload.sublist(0, 6),
    ],
  ];
  var offset = 6;
  var seq = 1;
  while (offset < payload.length) {
    final end = (offset + 7 <= payload.length) ? offset + 7 : payload.length;
    frames.add([0x20 | seq, ...payload.sublist(offset, end)]);
    offset = end;
    seq = (seq + 1) & 0x0F;
  }
  return frames;
}

/// Flow-control frame payload: continue-to-send, block size 0, STmin 0.
const List<int> flowControlFrame = [0x30, 0x00, 0x00];
