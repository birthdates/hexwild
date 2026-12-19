import 'dart:io';
import 'package:hexwild/src/binary_codec.dart';
import 'package:hexwild/src/models.dart';
import 'package:hexwild/src/packet_stream.dart';
import 'package:hexwild/src/storage.dart';
import 'package:hexwild/src/tui.dart';
import 'package:hexwild/src/world.dart';
import 'package:test/test.dart';

void main() {
  group('BinaryWorldCodec', () {
    test('round-trips world binary with valid CRC32', () {
      final world = HexWorld(seed: 42);
      final encoded = world.encodeBinary();
      final decoded = BinaryWorldCodec.decode(encoded);

      expect(decoded.width, world.width);
      expect(decoded.height, world.height);
      expect(decoded.seed, 42);
      expect(decoded.playerX, world.playerX);
      expect(decoded.playerY, world.playerY);
      expect(decoded.tiles.length, world.tiles.length);
    });

    test('rejects corrupted CRC32 checksum cleanly', () {
      final world = HexWorld(seed: 99);
      final encoded = world.encodeBinary();
      encoded[encoded.length - 1] ^= 0xFF;

      expect(() => BinaryWorldCodec.decode(encoded), throwsA(isA<FormatException>()));
    });

    test('formats hex dump lines', () {
      final world = HexWorld();
      final dump = BinaryWorldCodec.formatHexDump(world.encodeBinary(), maxLines: 4);
      expect(dump.length, 4);
      expect(dump.first, startsWith('0000: 48 57 4c 44'));
    });
  });

  group('PacketStream & MemoryArena', () {
    test('emits HWP1 frames into ring buffer', () {
      final ps = PacketStream(capacity: 3);
      ps.emit(PacketOpcode.playerMove, 10, [1, 2], 'm1');
      ps.emit(PacketOpcode.tileUpdate, 11, [3, 4], 't1');
      ps.emit(PacketOpcode.craftItem, 12, [5], 'c1');
      ps.emit(PacketOpcode.lightPulse, 13, [6], 'l1');

      expect(ps.totalSent, 4);
      expect(ps.packets.length, 3);
      expect(ps.packets.first.raw[0], 0x48);
      expect(ps.packets.first.raw[1], 0x50);
    });

    test('computes memory arena slab offsets and fragmentation', () {
      final world = HexWorld();
      final snap = world.memorySnapshot();
      expect(snap.slabs.length, 6);
      expect(snap.totalUsedBytes, greaterThan(0));
      expect(snap.totalCapacityBytes, greaterThanOrEqualTo(snap.totalUsedBytes));
    });
  });

  group('HexWorld gameplay & persistence', () {
    test('crafting, placing, undo, and redo work end-to-end', () {
      final world = HexWorld(seed: 7);
      final initialWood = world.inventory['wood']!;
      final torchRecipe = world.recipes.firstWhere((r) => r.id == 'torch');
      expect(world.craft(torchRecipe), isTrue);
      expect(world.inventory['wood'], initialWood - 1);
      expect(world.undo(), isTrue);
      expect(world.inventory['wood'], initialWood);
      expect(world.redo(), isTrue);
      expect(world.inventory['wood'], initialWood - 1);
    });

    test('day-night cycle transitions light levels', () {
      final night = DayNightState(0).ambientLight;
      final noon = DayNightState(120).ambientLight;
      expect(noon, greaterThan(night));
    });

    test('storage saves and reloads .hwld files', () {
      final tempDir = Directory.systemTemp.createTempSync('hexwild_test_');
      try {
        final storage = StorageManager(baseDir: tempDir.path);
        final w1 = HexWorld(seed: 123);
        storage.writeWorldBinary('slot1', w1.encodeBinary());
        final decoded = storage.readWorldBinary('slot1');
        expect(decoded.seed, 123);
      } finally {
        tempDir.deleteSync(recursive: true);
      }
    });

    test('TUI renders all three inspector tabs cleanly', () {
      final world = HexWorld();
      final tui = HexwildTui(world);
      expect(tui.renderFrame(ansi: false), contains('HWLD'));
      tui.inspectorTab = InspectorTab.packets;
      expect(tui.renderFrame(ansi: false), contains('Total Frames'));
      tui.inspectorTab = InspectorTab.memory;
      expect(tui.renderFrame(ansi: false), contains('ChunkBuf'));
    });
  });
}
