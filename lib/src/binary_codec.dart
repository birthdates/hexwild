import 'dart:typed_data';
import 'models.dart';

/// Custom binary container format for Hexwild world snapshots:
/// Header (24 bytes):
///   [0..3]   Magic ASCII "HWLD"
///   [4]      Version (1)
///   [5]      Flags (reserved)
///   [6..7]   Width (uint16 LE)
///   [8..9]   Height (uint16 LE)
///   [10..13] Seed (uint32 LE)
///   [14..17] Tick (uint32 LE)
///   [18..19] Player X (uint16 LE)
///   [20..21] Player Y (uint16 LE)
///   [22]     Player Health (uint8)
///   [23]     Player Energy (uint8)
/// Payload:
///   [24..27] RLE segment count (uint32 LE)
///   N * 3 bytes: (tileId uint8, biomeId uint8, runLength uint8)
/// Trailer (4 bytes):
///   CRC32 (uint32 LE) over Header + Payload
class BinaryWorldCodec {
  static const List<int> magic = [0x48, 0x57, 0x4C, 0x44]; // "HWLD"
  static const int version = 1;
  static const int headerSize = 24;

  static Uint8List encode({
    required int width,
    required int height,
    required int seed,
    required int tick,
    required int playerX,
    required int playerY,
    required int health,
    required int energy,
    required List<Tile> tiles,
  }) {
    final segments = <int>[];
    var i = 0;
    while (i < tiles.length) {
      final tid = tiles[i].type.id;
      final bid = tiles[i].biome.index;
      var run = 1;
      while (i + run < tiles.length &&
          run < 255 &&
          tiles[i + run].type.id == tid &&
          tiles[i + run].biome.index == bid) {
        run++;
      }
      segments.add(tid);
      segments.add(bid);
      segments.add(run);
      i += run;
    }

    final segmentCount = segments.length ~/ 3;
    final total = headerSize + 4 + segments.length + 4;
    final buf = Uint8List(total);
    final bd = ByteData.sublistView(buf);

    for (var m = 0; m < 4; m++) {
      buf[m] = magic[m];
    }
    buf[4] = version;
    buf[5] = 0;
    bd.setUint16(6, width, Endian.little);
    bd.setUint16(8, height, Endian.little);
    bd.setUint32(10, seed, Endian.little);
    bd.setUint32(14, tick, Endian.little);
    bd.setUint16(18, playerX, Endian.little);
    bd.setUint16(20, playerY, Endian.little);
    buf[22] = health.clamp(0, 100);
    buf[23] = energy.clamp(0, 100);
    bd.setUint32(24, segmentCount, Endian.little);

    buf.setRange(28, 28 + segments.length, segments);
    final crc = crc32(Uint8List.sublistView(buf, 0, total - 4));
    bd.setUint32(total - 4, crc, Endian.little);
    return buf;
  }

  static DecodedWorld decode(Uint8List data) {
    if (data.length < headerSize + 8) {
      throw const FormatException('Corrupt HWLD file: file is too small.');
    }
    for (var m = 0; m < 4; m++) {
      if (data[m] != magic[m]) {
        throw const FormatException('Invalid HWLD file: magic header mismatch.');
      }
    }
    if (data[4] != version) {
      throw FormatException('Unsupported HWLD version: ${data[4]}.');
    }

    final bd = ByteData.sublistView(data);
    final storedCrc = bd.getUint32(data.length - 4, Endian.little);
    final computedCrc = crc32(Uint8List.sublistView(data, 0, data.length - 4));
    if (storedCrc != computedCrc) {
      throw FormatException(
        'Checksum mismatch: expected 0x${storedCrc.toRadixString(16).padLeft(8, '0')}, '
        'got 0x${computedCrc.toRadixString(16).padLeft(8, '0')}.',
      );
    }

    final width = bd.getUint16(6, Endian.little);
    final height = bd.getUint16(8, Endian.little);
    final seed = bd.getUint32(10, Endian.little);
    final tick = bd.getUint32(14, Endian.little);
    final playerX = bd.getUint16(18, Endian.little);
    final playerY = bd.getUint16(20, Endian.little);
    final health = data[22];
    final energy = data[23];
    final segmentCount = bd.getUint32(24, Endian.little);

    final tiles = <Tile>[];
    var offset = 28;
    for (var s = 0; s < segmentCount; s++) {
      if (offset + 3 > data.length - 4) {
        throw const FormatException('Truncated RLE payload in HWLD file.');
      }
      final tid = data[offset++];
      final bid = data[offset++];
      final run = data[offset++];
      final tileType = TileType.fromId(tid);
      final biome = (bid >= 0 && bid < Biome.values.length) ? Biome.values[bid] : Biome.meadow;
      for (var r = 0; r < run; r++) {
        tiles.add(Tile(type: tileType, biome: biome));
      }
    }

    if (tiles.length != width * height) {
      throw FormatException(
        'Tile count mismatch: expected ${width * height}, decoded ${tiles.length}.',
      );
    }

    return DecodedWorld(
      width: width,
      height: height,
      seed: seed,
      tick: tick,
      playerX: playerX,
      playerY: playerY,
      health: health,
      energy: energy,
      tiles: tiles,
      crc32: storedCrc,
    );
  }

  static int crc32(Uint8List bytes) {
    var crc = 0xFFFFFFFF;
    for (final b in bytes) {
      crc ^= b;
      for (var i = 0; i < 8; i++) {
        final mask = -(crc & 1);
        crc = (crc >> 1) ^ (0xEDB88320 & mask);
      }
    }
    return (~crc) & 0xFFFFFFFF;
  }

  static List<String> formatHexDump(Uint8List bytes, {int maxLines = 8, int width = 8}) {
    final lines = <String>[];
    final limit = bytes.length.clamp(0, maxLines * width);
    for (var i = 0; i < limit; i += width) {
      final addr = i.toRadixString(16).padLeft(4, '0');
      final hexParts = <String>[];
      final asciiParts = <String>[];
      for (var j = 0; j < width; j++) {
        if (i + j < bytes.length) {
          final b = bytes[i + j];
          hexParts.add(b.toRadixString(16).padLeft(2, '0'));
          asciiParts.add((b >= 32 && b <= 126) ? String.fromCharCode(b) : '.');
        } else {
          hexParts.add('  ');
          asciiParts.add(' ');
        }
      }
      lines.add('$addr: ${hexParts.join(' ')}  ${asciiParts.join()}');
    }
    return lines;
  }
}

class DecodedWorld {
  const DecodedWorld({
    required this.width,
    required this.height,
    required this.seed,
    required this.tick,
    required this.playerX,
    required this.playerY,
    required this.health,
    required this.energy,
    required this.tiles,
    required this.crc32,
  });

  final int width;
  final int height;
  final int seed;
  final int tick;
  final int playerX;
  final int playerY;
  final int health;
  final int energy;
  final List<Tile> tiles;
  final int crc32;
}
