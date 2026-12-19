import 'dart:math';
import 'dart:typed_data';
import 'binary_codec.dart';
import 'memory_arena.dart';
import 'models.dart';
import 'packet_stream.dart';

class HexWorld {
  HexWorld({
    this.width = 44,
    this.height = 18,
    this.seed = 1337,
    List<Recipe>? extraRecipes,
  }) : recipes = [...kBaseRecipes, ...?extraRecipes] {
    generate();
    _seedDemoInventory();
    _recomputeLighting();
    _refreshEncodedSnapshot();
    packets.emit(PacketOpcode.tickSync, tick, [width, height, seed & 0xFF], 'World init ${width}x$height');
  }

  final int width;
  final int height;
  final int seed;
  final List<Recipe> recipes;

  late List<Tile> tiles;
  final List<Entity> entities = [];
  final Map<String, int> inventory = {};
  final List<WorldAction> _undoStack = [];
  final List<WorldAction> _redoStack = [];
  final PacketStream packets = PacketStream(capacity: 48);

  int playerX = 22;
  int playerY = 9;
  int health = 100;
  int energy = 92;
  int tick = 78; // Starts in pleasant morning daylight with dynamic lighting visible
  int selectedSlot = 0;
  String lastMessage = 'Welcome to Hexwild! Press ? for help, Tab for inspector.';
  Uint8List latestSnapshot = Uint8List(0);

  static const List<String> hotbarOrder = ['wood', 'stone', 'crystal', 'shard', 'torch', 'wall', 'beacon', 'ration'];

  DayNightState get dayNight => DayNightState(tick);
  int get undoDepth => _undoStack.length;
  int get redoDepth => _redoStack.length;

  Tile tileAt(int x, int y) => tiles[y * width + x];
  bool inBounds(int x, int y) => x >= 0 && y >= 0 && x < width && y < height;
  String get selectedItemId => hotbarOrder[selectedSlot % hotbarOrder.length];

  void generate() {
    final rng = Random(seed);
    tiles = List.generate(width * height, (idx) {
      final x = idx % width;
      final y = idx ~/ width;
      final biome = _biomeFor(x, y);
      final r = rng.nextDouble();

      TileType type;
      switch (biome) {
        case Biome.meadow:
          type = r < 0.08
              ? TileType.tree
              : (r < 0.13 ? TileType.stone : (r < 0.16 ? TileType.water : TileType.grass));
          break;
        case Biome.signalForest:
          type = r < 0.28
              ? TileType.tree
              : (r < 0.34 ? TileType.crystal : TileType.grass);
          break;
        case Biome.coreVault:
          type = r < 0.22
              ? TileType.stone
              : (r < 0.36 ? TileType.circuit : (r < 0.42 ? TileType.crystal : TileType.dirt));
          break;
        case Biome.ashFlats:
          type = r < 0.18 ? TileType.stone : TileType.ash;
          break;
        case Biome.abyssalHeap:
          type = r < 0.30 ? TileType.water : (r < 0.42 ? TileType.circuit : TileType.dirt);
          break;
      }
      return Tile(type: type, biome: biome);
    });

    // Clear a starter camp in the center with pre-placed torches and a beacon.
    playerX = width ~/ 2;
    playerY = height ~/ 2;
    for (var dy = -2; dy <= 2; dy++) {
      for (var dx = -3; dx <= 3; dx++) {
        final nx = playerX + dx;
        final ny = playerY + dy;
        if (inBounds(nx, ny)) {
          tileAt(nx, ny).type = TileType.grass;
        }
      }
    }
    tileAt(playerX - 2, playerY - 1).type = TileType.torch;
    tileAt(playerX + 2, playerY - 1).type = TileType.torch;
    tileAt(playerX + 3, playerY + 1).type = TileType.beacon;
    tileAt(playerX - 3, playerY + 1).type = TileType.wall;

    // Seed ambient entities.
    entities
      ..clear()
      ..addAll([
        Entity(id: 1, name: 'ByteWisp', glyph: 'w', x: playerX + 6, y: playerY - 3, hostile: false),
        Entity(id: 2, name: 'PacketFox', glyph: 'f', x: playerX - 8, y: playerY + 2, hostile: false),
        Entity(id: 3, name: 'NullCrawler', glyph: 'X', x: playerX + 11, y: playerY + 4, hostile: true),
      ]);
  }

  Biome _biomeFor(int x, int y) {
    final nx = x / width;
    final ny = y / height;
    if (nx < 0.32 && ny < 0.55) return Biome.signalForest;
    if (nx > 0.68 && ny < 0.55) return Biome.coreVault;
    if (nx < 0.38 && ny >= 0.55) return Biome.abyssalHeap;
    if (nx > 0.68 && ny >= 0.55) return Biome.ashFlats;
    return Biome.meadow;
  }

  void _seedDemoInventory() {
    inventory
      ..clear()
      ..addAll({
        'wood': 6,
        'stone': 5,
        'crystal': 3,
        'shard': 2,
        'torch': 3,
        'wall': 2,
        'beacon': 1,
        'ration': 2,
      });
  }

  bool movePlayer(int dx, int dy) {
    final nx = playerX + dx;
    final ny = playerY + dy;
    if (!inBounds(nx, ny)) {
      lastMessage = 'Edge of world chunk reached.';
      return false;
    }
    final target = tileAt(nx, ny);
    if (!target.type.walkable) {
      lastMessage = 'Blocked by ${target.type.label}. Press E to harvest/mine.';
      return false;
    }
    playerX = nx;
    playerY = ny;
    advanceTick(1);
    packets.emit(PacketOpcode.playerMove, tick, [playerX, playerY, target.biome.index], 'Move ($playerX,$playerY)');
    lastMessage = 'Entered ${target.biome.label} (${target.type.label}).';
    return true;
  }

  bool interactAdjacent() {
    final dirs = const [(0, -1), (0, 1), (-1, 0), (1, 0), (0, 0)];
    for (final (dx, dy) in dirs) {
      final nx = playerX + dx;
      final ny = playerY + dy;
      if (!inBounds(nx, ny)) continue;
      final tile = tileAt(nx, ny);
      final drop = tile.type.dropItem;
      if (drop != null && tile.type != TileType.grass && tile.type != TileType.dirt) {
        final prev = tile.type;
        tile.type = TileType.dirt;
        inventory[drop] = (inventory[drop] ?? 0) + 1;
        _recordUndo(WorldAction(
          description: 'Mined ${prev.label}',
          x: nx,
          y: ny,
          prevTile: prev,
          newTile: TileType.dirt,
          inventoryDelta: {drop: 1},
        ));
        energy = (energy - 2).clamp(0, 100);
        advanceTick(1);
        _recomputeLighting();
        _refreshEncodedSnapshot();
        packets.emit(PacketOpcode.tileUpdate, tick, [nx, ny, prev.id, TileType.dirt.id], 'Mine ${prev.label} -> +1 $drop');
        lastMessage = 'Harvested ${prev.label} (+1 ${kItems[drop]?.shortName ?? drop}).';
        return true;
      }
    }
    lastMessage = 'Nothing harvestable nearby.';
    return false;
  }

  bool useOrPlaceSelected() {
    final itemId = selectedItemId;
    final count = inventory[itemId] ?? 0;
    final def = kItems[itemId];
    if (def == null || count <= 0) {
      lastMessage = 'No ${def?.shortName ?? itemId} in inventory.';
      return false;
    }
    if (def.energyRestore > 0) {
      inventory[itemId] = count - 1;
      energy = (energy + def.energyRestore).clamp(0, 100);
      advanceTick(1);
      lastMessage = 'Used ${def.shortName} (+${def.energyRestore} energy).';
      return true;
    }
    if (def.placeTile != null) {
      final targets = [(playerX + 1, playerY), (playerX - 1, playerY), (playerX, playerY + 1), (playerX, playerY - 1)];
      for (final (tx, ty) in targets) {
        if (!inBounds(tx, ty)) continue;
        final tile = tileAt(tx, ty);
        if (tile.type == TileType.grass || tile.type == TileType.dirt || tile.type == TileType.ash) {
          final prev = tile.type;
          tile.type = def.placeTile!;
          inventory[itemId] = count - 1;
          _recordUndo(WorldAction(
            description: 'Placed ${def.shortName}',
            x: tx,
            y: ty,
            prevTile: prev,
            newTile: def.placeTile!,
            inventoryDelta: {itemId: -1},
          ));
          advanceTick(1);
          _recomputeLighting();
          _refreshEncodedSnapshot();
          packets.emit(PacketOpcode.tileUpdate, tick, [tx, ty, prev.id, def.placeTile!.id], 'Place ${def.shortName}');
          if (def.placeTile == TileType.torch || def.placeTile == TileType.beacon) {
            packets.emit(PacketOpcode.lightPulse, tick, [tx, ty, 6], 'Light source placed');
          }
          lastMessage = 'Placed ${def.shortName} at ($tx,$ty).';
          return true;
        }
      }
      lastMessage = 'No free adjacent ground tile to place ${def.shortName}.';
      return false;
    }
    lastMessage = '${def.shortName} is a crafting material.';
    return false;
  }

  bool craft(Recipe recipe) {
    for (final entry in recipe.ingredients.entries) {
      if ((inventory[entry.key] ?? 0) < entry.value) {
        lastMessage = 'Need ${entry.value}x ${kItems[entry.key]?.shortName ?? entry.key} to craft ${recipe.label}.';
        return false;
      }
    }
    final delta = <String, int>{};
    for (final entry in recipe.ingredients.entries) {
      inventory[entry.key] = (inventory[entry.key] ?? 0) - entry.value;
      delta[entry.key] = -entry.value;
    }
    inventory[recipe.outputItem] = (inventory[recipe.outputItem] ?? 0) + recipe.outputCount;
    delta[recipe.outputItem] = (delta[recipe.outputItem] ?? 0) + recipe.outputCount;

    _recordUndo(WorldAction(
      description: 'Crafted ${recipe.label}',
      x: playerX,
      y: playerY,
      prevTile: tileAt(playerX, playerY).type,
      newTile: tileAt(playerX, playerY).type,
      inventoryDelta: delta,
    ));
    advanceTick(1);
    _refreshEncodedSnapshot();
    packets.emit(PacketOpcode.craftItem, tick, [recipe.outputCount, delta.length], 'Craft ${recipe.label}');
    lastMessage = 'Crafted ${recipe.label}!';
    return true;
  }

  bool undo() {
    if (_undoStack.isEmpty) {
      lastMessage = 'Nothing to undo.';
      return false;
    }
    final act = _undoStack.removeLast();
    tileAt(act.x, act.y).type = act.prevTile;
    for (final kv in act.inventoryDelta.entries) {
      inventory[kv.key] = ((inventory[kv.key] ?? 0) - kv.value).clamp(0, 999);
    }
    _redoStack.add(act);
    _recomputeLighting();
    _refreshEncodedSnapshot();
    lastMessage = 'Undid: ${act.description}.';
    return true;
  }

  bool redo() {
    if (_redoStack.isEmpty) {
      lastMessage = 'Nothing to redo.';
      return false;
    }
    final act = _redoStack.removeLast();
    tileAt(act.x, act.y).type = act.newTile;
    for (final kv in act.inventoryDelta.entries) {
      inventory[kv.key] = ((inventory[kv.key] ?? 0) + kv.value).clamp(0, 999);
    }
    _undoStack.add(act);
    _recomputeLighting();
    _refreshEncodedSnapshot();
    lastMessage = 'Redid: ${act.description}.';
    return true;
  }

  void _recordUndo(WorldAction action) {
    _undoStack.add(action);
    if (_undoStack.length > 32) {
      _undoStack.removeAt(0);
    }
    _redoStack.clear();
  }

  void advanceTick(int steps) {
    tick += steps;
    if (tick % 8 == 0) {
      packets.emit(PacketOpcode.tickSync, tick, [dayNight.phase * 100 ~/ 1, health, energy], 'Sync ${dayNight.clockString}');
    }
    _recomputeLighting();
    _refreshEncodedSnapshot();
  }

  void _recomputeLighting() {
    final ambient = dayNight.ambientLight;
    final sources = <(int, int, double)>[];
    for (var y = 0; y < height; y++) {
      for (var x = 0; x < width; x++) {
        final t = tileAt(x, y).type;
        if (t == TileType.torch) sources.add((x, y, 5.5));
        if (t == TileType.beacon) sources.add((x, y, 8.5));
        if (t == TileType.crystal) sources.add((x, y, 2.5));
      }
    }
    for (var y = 0; y < height; y++) {
      for (var x = 0; x < width; x++) {
        var light = ambient;
        for (final (sx, sy, radius) in sources) {
          final dist = sqrt((x - sx) * (x - sx) + (y - sy) * (y - sy));
          if (dist < radius) {
            final boost = (1.0 - dist / radius) * 0.95;
            if (boost > light) light = boost;
          }
        }
        tileAt(x, y).light = light.clamp(0.15, 1.0);
      }
    }
  }

  Uint8List encodeBinary() => BinaryWorldCodec.encode(
        width: width,
        height: height,
        seed: seed,
        tick: tick,
        playerX: playerX,
        playerY: playerY,
        health: health,
        energy: energy,
        tiles: tiles,
      );

  void loadDecoded(DecodedWorld decoded) {
    if (decoded.width != width || decoded.height != height) {
      throw FormatException(
        'World size mismatch: expected ${width}x$height, got ${decoded.width}x${decoded.height}.',
      );
    }
    tiles = decoded.tiles;
    tick = decoded.tick;
    playerX = decoded.playerX.clamp(0, width - 1);
    playerY = decoded.playerY.clamp(0, height - 1);
    health = decoded.health;
    energy = decoded.energy;
    _recomputeLighting();
    _refreshEncodedSnapshot();
    packets.emit(PacketOpcode.worldSave, tick, [decoded.crc32 & 0xFF, 0x01], 'Loaded HWLD save');
    lastMessage = 'Loaded save (CRC 0x${decoded.crc32.toRadixString(16).padLeft(8, '0')}).';
  }

  void _refreshEncodedSnapshot() {
    latestSnapshot = encodeBinary();
  }

  MemoryArenaSnapshot memorySnapshot() => MemoryArena.snapshot(
        tileCount: tiles.length,
        entityCount: entities.length,
        inventorySlots: inventory.length,
        packetCount: packets.packets.length,
        historyCount: _undoStack.length + _redoStack.length,
      );
}
