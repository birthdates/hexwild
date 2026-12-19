import 'dart:typed_data';

enum PacketOpcode {
  playerMove(0x01, 'MOVE'),
  tileUpdate(0x02, 'TILE'),
  craftItem(0x03, 'CRFT'),
  tickSync(0x04, 'TICK'),
  lightPulse(0x05, 'LITE'),
  worldSave(0x06, 'SAVE');

  const PacketOpcode(this.code, this.label);
  final int code;
  final String label;
}

class WorldPacket {
  WorldPacket({
    required this.seq,
    required this.tick,
    required this.opcode,
    required this.summary,
    required this.raw,
  });

  final int seq;
  final int tick;
  final PacketOpcode opcode;
  final String summary;
  final Uint8List raw;

  String get hexPreview {
    final slice = raw.take(10).map((b) => b.toRadixString(16).padLeft(2, '0')).join(' ');
    return raw.length > 10 ? '$slice..' : slice;
  }
}

class PacketStream {
  PacketStream({this.capacity = 64});

  final int capacity;
  final List<WorldPacket> _ring = [];
  int _nextSeq = 1;

  List<WorldPacket> get packets => List.unmodifiable(_ring);
  int get totalSent => _nextSeq - 1;

  /// Encodes a binary HWP1 frame:
  /// [0..1] magic 0x48 0x50 ("HP"), [2] opcode, [3..4] seq LE,
  /// [5..6] tick LE, [7] payloadLen, [8..N] payload, [N+1..N+2] checksum LE.
  WorldPacket emit(PacketOpcode opcode, int tick, List<int> payload, String summary) {
    final seq = _nextSeq++;
    final len = payload.length.clamp(0, 64);
    final frame = Uint8List(8 + len + 2);
    final bd = ByteData.sublistView(frame);
    frame[0] = 0x48;
    frame[1] = 0x50;
    frame[2] = opcode.code;
    bd.setUint16(3, seq & 0xFFFF, Endian.little);
    bd.setUint16(5, tick & 0xFFFF, Endian.little);
    frame[7] = len;
    for (var i = 0; i < len; i++) {
      frame[8 + i] = payload[i] & 0xFF;
    }
    var sum = 0;
    for (var i = 0; i < 8 + len; i++) {
      sum = (sum + frame[i]) & 0xFFFF;
    }
    bd.setUint16(8 + len, sum, Endian.little);

    final pkt = WorldPacket(
      seq: seq,
      tick: tick,
      opcode: opcode,
      summary: summary,
      raw: frame,
    );
    _ring.add(pkt);
    if (_ring.length > capacity) {
      _ring.removeAt(0);
    }
    return pkt;
  }
}
