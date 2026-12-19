class ArenaSlab {
  const ArenaSlab({
    required this.name,
    required this.offset,
    required this.sizeBytes,
    required this.capacityBytes,
  });

  final String name;
  final int offset;
  final int sizeBytes;
  final int capacityBytes;

  double get utilization => capacityBytes == 0 ? 0.0 : (sizeBytes / capacityBytes).clamp(0.0, 1.0);
  String get offsetHex => '0x${offset.toRadixString(16).padLeft(4, '0')}';
}

class MemoryArenaSnapshot {
  const MemoryArenaSnapshot({
    required this.totalCapacityBytes,
    required this.slabs,
  });

  final int totalCapacityBytes;
  final List<ArenaSlab> slabs;

  int get totalUsedBytes => slabs.fold(0, (a, b) => a + b.sizeBytes);
  double get utilization => totalCapacityBytes == 0 ? 0 : totalUsedBytes / totalCapacityBytes;
  double get fragmentationPct => ((1.0 - utilization) * 18.5).clamp(0.0, 99.0);
}

class MemoryArena {
  static MemoryArenaSnapshot snapshot({
    required int tileCount,
    required int entityCount,
    required int inventorySlots,
    required int packetCount,
    required int historyCount,
  }) {
    var offset = 0x1000;
    final chunkUsed = tileCount * 4;
    final chunkCap = ((chunkUsed + 255) ~/ 256) * 256;
    final lightUsed = tileCount * 2;
    final lightCap = ((lightUsed + 255) ~/ 256) * 256;
    final entityUsed = entityCount * 24;
    final entityCap = 512;
    final invUsed = inventorySlots * 16;
    final invCap = 256;
    final pktUsed = packetCount * 22;
    final pktCap = 2048;
    final undoUsed = historyCount * 36;
    final undoCap = 1024;

    final slabs = <ArenaSlab>[
      ArenaSlab(name: 'ChunkBuf', offset: offset, sizeBytes: chunkUsed, capacityBytes: chunkCap),
      ArenaSlab(name: 'LightMap', offset: offset += chunkCap, sizeBytes: lightUsed, capacityBytes: lightCap),
      ArenaSlab(name: 'Entities', offset: offset += lightCap, sizeBytes: entityUsed, capacityBytes: entityCap),
      ArenaSlab(name: 'InvSlab', offset: offset += entityCap, sizeBytes: invUsed, capacityBytes: invCap),
      ArenaSlab(name: 'PktRing', offset: offset += invCap, sizeBytes: pktUsed, capacityBytes: pktCap),
      ArenaSlab(name: 'UndoLog', offset: offset += pktCap, sizeBytes: undoUsed, capacityBytes: undoCap),
    ];

    final totalCap = slabs.fold(0, (a, b) => a + b.capacityBytes);
    return MemoryArenaSnapshot(totalCapacityBytes: totalCap, slabs: slabs);
  }
}
