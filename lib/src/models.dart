import 'dart:math';

enum Biome {
  meadow('Meadow', 'G'),
  signalForest('Signal Forest', 'T'),
  coreVault('Core Vault', '#'),
  ashFlats('Ash Flats', '.'),
  abyssalHeap('Abyssal Heap', '~');

  const Biome(this.label, this.symbol);
  final String label;
  final String symbol;
}

enum TileType {
  grass(0, 'Grass', ',', true, null),
  dirt(1, 'Dirt', '.', true, null),
  water(2, 'Water', '~', false, null),
  tree(3, 'Tree', 'T', false, 'wood'),
  stone(4, 'Stone', '#', false, 'stone'),
  crystal(5, 'Crystal', '*', false, 'crystal'),
  ash(6, 'Ash', ':', true, null),
  torch(7, 'Torch', 'i', false, 'torch'),
  wall(8, 'Wall', '=', false, 'wall'),
  beacon(9, 'Beacon', 'B', false, 'beacon'),
  circuit(10, 'Circuit', '%', true, 'shard');

  const TileType(this.id, this.label, this.glyph, this.walkable, this.dropItem);
  final int id;
  final String label;
  final String glyph;
  final bool walkable;
  final String? dropItem;

  static TileType fromId(int id) {
    if (id < 0 || id >= values.length) return grass;
    return values[id];
  }
}

class Tile {
  Tile({
    required this.type,
    required this.biome,
    this.light = 1.0,
  });

  TileType type;
  Biome biome;
  double light;
}

class ItemDef {
  const ItemDef({
    required this.id,
    required this.name,
    required this.shortName,
    required this.glyph,
    this.placeTile,
    this.energyRestore = 0,
  });

  final String id;
  final String name;
  final String shortName;
  final String glyph;
  final TileType? placeTile;
  final int energyRestore;
}

const Map<String, ItemDef> kItems = {
  'wood': ItemDef(id: 'wood', name: 'Signal Wood', shortName: 'Wood', glyph: '/'),
  'stone': ItemDef(id: 'stone', name: 'Basalt Stone', shortName: 'Stone', glyph: 'o'),
  'crystal': ItemDef(id: 'crystal', name: 'Volt Crystal', shortName: 'Crystal', glyph: '*'),
  'shard': ItemDef(id: 'shard', name: 'Data Shard', shortName: 'Shard', glyph: '%'),
  'torch': ItemDef(id: 'torch', name: 'Torch', shortName: 'Torch', glyph: 'i', placeTile: TileType.torch),
  'wall': ItemDef(id: 'wall', name: 'Cipher Wall', shortName: 'Wall', glyph: '=', placeTile: TileType.wall),
  'beacon': ItemDef(id: 'beacon', name: 'Hex Beacon', shortName: 'Beacon', glyph: 'B', placeTile: TileType.beacon),
  'ration': ItemDef(id: 'ration', name: 'Ration', shortName: 'Ration', glyph: '+', energyRestore: 30),
};

class Recipe {
  const Recipe({
    required this.id,
    required this.outputItem,
    required this.outputCount,
    required this.ingredients,
    required this.label,
  });

  final String id;
  final String outputItem;
  final int outputCount;
  final Map<String, int> ingredients;
  final String label;
}

const List<Recipe> kBaseRecipes = [
  Recipe(
    id: 'torch',
    outputItem: 'torch',
    outputCount: 2,
    ingredients: {'wood': 1, 'stone': 1},
    label: 'Torch x2',
  ),
  Recipe(
    id: 'wall',
    outputItem: 'wall',
    outputCount: 2,
    ingredients: {'stone': 2},
    label: 'Cipher Wall x2',
  ),
  Recipe(
    id: 'beacon',
    outputItem: 'beacon',
    outputCount: 1,
    ingredients: {'crystal': 2, 'shard': 1, 'stone': 2},
    label: 'Hex Beacon x1',
  ),
  Recipe(
    id: 'ration',
    outputItem: 'ration',
    outputCount: 1,
    ingredients: {'wood': 1, 'crystal': 1},
    label: 'Ration x1',
  ),
];

class Entity {
  Entity({
    required this.id,
    required this.name,
    required this.glyph,
    required this.x,
    required this.y,
    required this.hostile,
    this.hp = 10,
  });

  final int id;
  final String name;
  final String glyph;
  int x;
  int y;
  final bool hostile;
  int hp;
}

class WorldAction {
  WorldAction({
    required this.description,
    required this.x,
    required this.y,
    required this.prevTile,
    required this.newTile,
    required this.inventoryDelta,
  });

  final String description;
  final int x;
  final int y;
  final TileType prevTile;
  final TileType newTile;
  final Map<String, int> inventoryDelta;
}

class DayNightState {
  DayNightState(this.tick, {this.cycleLength = 240});

  final int tick;
  final int cycleLength;

  double get phase => (tick % cycleLength) / cycleLength;

  /// Smooth ambient light between 0.15 (midnight) and 1.0 (noon).
  double get ambientLight {
    final angle = phase * 2 * pi;
    final raw = (sin(angle - pi / 2) + 1) / 2;
    return 0.18 + raw * 0.82;
  }

  String get label {
    if (phase < 0.2) return 'NIGHT';
    if (phase < 0.35) return 'DAWN';
    if (phase < 0.7) return 'DAY';
    if (phase < 0.85) return 'DUSK';
    return 'NIGHT';
  }

  String get clockString {
    final totalMinutes = (phase * 24 * 60).floor();
    final hh = (totalMinutes ~/ 60).toString().padLeft(2, '0');
    final mm = (totalMinutes % 60).toString().padLeft(2, '0');
    return '$hh:$mm';
  }
}
