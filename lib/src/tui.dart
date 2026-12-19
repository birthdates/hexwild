import 'dart:io';
import 'binary_codec.dart';
import 'models.dart';
import 'packet_stream.dart';
import 'storage.dart';
import 'world.dart';

enum InspectorTab { hex, packets, memory }

class HexwildTui {
  HexwildTui(this.world, {StorageManager? storage}) : storage = storage ?? StorageManager();

  final HexWorld world;
  final StorageManager storage;
  InspectorTab inspectorTab = InspectorTab.hex;
  bool showInspector = true;
  bool showHelp = false;
  bool running = false;
  bool darkTheme = true;

  static const String _reset = '\x1b[0m';
  static const String _bold = '\x1b[1m';
  static const String _dim = '\x1b[2m';
  static const String _clear = '\x1b[2J\x1b[H';

  String _fg(int code) => '\x1b[38;5;${code}m';
  String _bg(int code) => '\x1b[48;5;${code}m';

  String renderFrame({bool ansi = true}) {
    final cReset = ansi ? _reset : '';
    final cBold = ansi ? _bold : '';
    final cDim = ansi ? _dim : '';
    final accent = ansi ? _fg(darkTheme ? 45 : 27) : '';
    final gold = ansi ? _fg(220) : '';
    final green = ansi ? _fg(114) : '';
    final red = ansi ? _fg(203) : '';
    final muted = ansi ? _fg(244) : '';

    final buf = StringBuffer();
    final dn = world.dayNight;
    final tileHere = world.tileAt(world.playerX, world.playerY);
    final headerLine = ' HEXWILD v0.1.0  |  ${dn.clockString} ${dn.label}  |  '
        'Biome: ${tileHere.biome.label}  |  HP:${world.health} EN:${world.energy}  |  '
        'HWLD:${world.latestSnapshot.length}B  |  Pkts:${world.packets.totalSent} ';

    buf.writeln('$cBold$accent┌${'─' * 98}┐$cReset');
    buf.writeln('$cBold$accent│${headerLine.padRight(98)}│$cReset');
    buf.writeln('$cBold$accent├${'─' * 98}┤$cReset');

    final inspectorLines = showInspector ? _buildInspectorLines(ansi: ansi) : const <String>[];
    final mapWidth = world.width;
    final rightWidth = 98 - mapWidth - 3;

    for (var y = 0; y < world.height; y++) {
      final rowBuf = StringBuffer();
      for (var x = 0; x < mapWidth; x++) {
        if (x == world.playerX && y == world.playerY) {
          rowBuf.write(ansi ? '$cBold$gold@$cReset' : '@');
          continue;
        }
        Entity? ent;
        for (final e in world.entities) {
          if (e.x == x && e.y == y) {
            ent = e;
            break;
          }
        }
        if (ent != null) {
          rowBuf.write(ansi ? '$cBold${ent.hostile ? red : accent}${ent.glyph}$cReset' : ent.glyph);
          continue;
        }
        final t = world.tileAt(x, y);
        rowBuf.write(ansi ? _styledTile(t) : t.type.glyph);
      }

      final rightRaw = y < inspectorLines.length ? inspectorLines[y] : '';
      final paddedRight = _padAnsi(rightRaw, rightWidth);
      buf.writeln('${ansi ? accent : ''}│${ansi ? cReset : ''} $rowBuf ${ansi ? accent : ''}│${ansi ? cReset : ''} $paddedRight${ansi ? accent : ''}│${ansi ? cReset : ''}');
    }

    buf.writeln('$cBold$accent├${'─' * 98}┤$cReset');

    final hotbar = HexWorld.hotbarOrder.asMap().entries.map((e) {
      final idx = e.key + 1;
      final id = e.value;
      final def = kItems[id]!;
      final count = world.inventory[id] ?? 0;
      final active = e.key == world.selectedSlot;
      final tag = '[$idx:${def.shortName}=$count]';
      if (!ansi) return active ? '*$tag*' : tag;
      return active ? '$cBold${_bg(24)}$gold$tag$cReset' : '$muted$tag$cReset';
    }).join(' ');
    buf.writeln('${ansi ? accent : ''}│${ansi ? cReset : ''} $hotbar');

    final craftHint = world.recipes.take(4).toList().asMap().entries.map((e) {
      final key = ['C', 'V', 'B', 'N'][e.key];
      return '$key:${e.value.label}';
    }).join('  ');
    final statusLine = 'Status: ${world.lastMessage}   |   Undo:${world.undoDepth} Redo:${world.redoDepth}';
    buf.writeln('${ansi ? accent : ''}│${ansi ? cReset : ''} $green$statusLine$cReset');
    buf.writeln('${ansi ? accent : ''}│${ansi ? cReset : ''} $cDim$craftHint  |  WASD:Move  E:Mine  F:Place/Use  Tab:Inspector  ?:Help  S:Save  L:Load  Q:Quit$cReset');
    buf.writeln('$cBold$accent└${'─' * 98}┘$cReset');

    if (showHelp) {
      buf.writeln();
      buf.writeln('$cBold$gold  HELP: WASD/Arrows Move | E Harvest | F Place/Use | 1-8 Hotbar | C/V/B/N Craft | U/R Undo/Redo | Tab Cycle Inspector | T Theme | S Save | L Load | Q Quit$cReset');
    }
    return buf.toString();
  }

  List<String> _buildInspectorLines({required bool ansi}) {
    final cBold = ansi ? _bold : '';
    final cReset = ansi ? _reset : '';
    final accent = ansi ? _fg(45) : '';
    final gold = ansi ? _fg(220) : '';
    final green = ansi ? _fg(114) : '';
    final muted = ansi ? _fg(244) : '';

    final tabHex = inspectorTab == InspectorTab.hex ? '$cBold$gold[HEX]$cReset' : '${muted}HEX$cReset';
    final tabPkt = inspectorTab == InspectorTab.packets ? '$cBold$gold[PKT]$cReset' : '${muted}PKT$cReset';
    final tabMem = inspectorTab == InspectorTab.memory ? '$cBold$gold[MEM]$cReset' : '${muted}MEM$cReset';

    final lines = <String>[
      '$accent INSPECTOR:$cReset $tabHex $tabPkt $tabMem',
      '${muted}────────────────────────────────────────────────$cReset',
    ];

    if (inspectorTab == InspectorTab.hex) {
      final bytes = world.latestSnapshot;
      final crcHex = bytes.length >= 4
          ? ((bytes[bytes.length - 1] << 24) |
                  (bytes[bytes.length - 2] << 16) |
                  (bytes[bytes.length - 3] << 8) |
                  bytes[bytes.length - 4])
              .toRadixString(16)
              .padLeft(8, '0')
          : '00000000';
      lines.add('Magic: ${green}HWLD$cReset  v1  ${bytes.length}B  CRC:${gold}0x$crcHex$cReset');
      lines.add('Pos:(${world.playerX},${world.playerY}) Seed:${world.seed} Tick:${world.tick}');
      lines.add('');
      final hexLines = BinaryWorldCodec.formatHexDump(bytes, maxLines: 10, width: 8);
      for (final h in hexLines) {
        lines.add('$muted$h$cReset');
      }
      lines.add('');
      lines.add('${accent}Press Tab -> Packet Capture$cReset');
    } else if (inspectorTab == InspectorTab.packets) {
      lines.add('Total Frames: ${green}${world.packets.totalSent}$cReset  Ring:${world.packets.packets.length}/${world.packets.capacity}');
      lines.add('${muted}SEQ  OP   TICK  SUMMARY$cReset');
      final recent = world.packets.packets.reversed.take(12).toList();
      for (final p in recent) {
        final seq = p.seq.toString().padLeft(3, '0');
        final opColor = p.opcode == PacketOpcode.tileUpdate ? gold : (p.opcode == PacketOpcode.craftItem ? green : accent);
        lines.add('#$seq $opColor${p.opcode.label}$cReset ${p.tick.toString().padLeft(4)} ${p.summary}');
      }
      lines.add('');
      lines.add('${accent}Press Tab -> Memory Arena$cReset');
    } else {
      final snap = world.memorySnapshot();
      lines.add('Arena: ${green}${snap.totalUsedBytes}B$cReset / ${snap.totalCapacityBytes}B  Frag:${gold}${snap.fragmentationPct.toStringAsFixed(1)}%$cReset');
      lines.add('${muted}SLAB     OFFSET   USED/CAP$cReset');
      for (final s in snap.slabs) {
        final barLen = 10;
        final filled = (s.utilization * barLen).round().clamp(0, barLen);
        final bar = '${'█' * filled}${'░' * (barLen - filled)}';
        lines.add('${s.name.padRight(8)} ${s.offsetHex} $accent$bar$cReset ${s.sizeBytes}/${s.capacityBytes}');
      }
      lines.add('');
      lines.add('${accent}Press Tab -> Binary Hex Dump$cReset');
    }

    return lines;
  }

  String _styledTile(Tile t) {
    final dim = t.light < 0.45 ? _dim : '';
    final fg = switch (t.type) {
      TileType.grass => _fg(t.biome == Biome.signalForest ? 71 : (t.light > 0.6 ? 114 : 65)),
      TileType.dirt => _fg(137),
      TileType.water => _fg(t.biome == Biome.abyssalHeap ? 33 : 39),
      TileType.tree => _fg(t.biome == Biome.signalForest ? 48 : 34),
      TileType.stone => _fg(248),
      TileType.crystal => _fg(141),
      TileType.ash => _fg(243),
      TileType.torch => '$_bold${_fg(220)}',
      TileType.wall => _fg(252),
      TileType.beacon => '$_bold${_fg(51)}',
      TileType.circuit => _fg(44),
    };
    return '$dim$fg${t.type.glyph}$_reset';
  }

  String _padAnsi(String text, int targetWidth) {
    final visible = text.replaceAll(RegExp(r'\x1b\[[0-9;]*m'), '');
    if (visible.length >= targetWidth) return text;
    return '$text${' ' * (targetWidth - visible.length)}';
  }

  void runInteractive() {
    if (!stdin.hasTerminal) {
      stdout.writeln(renderFrame(ansi: false));
      return;
    }
    stdin.echoMode = false;
    stdin.lineMode = false;
    running = true;
    try {
      stdout.write('$_clear${renderFrame()}');
      stdin.listen((codes) {
        if (!running) return;
        for (final code in codes) {
          handleKey(code);
        }
        if (running) {
          stdout.write('$_clear${renderFrame()}');
        }
      });
    } finally {
      // Restored on quit in handleKey.
    }
  }

  void handleKey(int code) {
    final ch = String.fromCharCode(code);
    switch (ch) {
      case 'q':
      case 'Q':
        running = false;
        if (stdin.hasTerminal) {
          stdin.echoMode = true;
          stdin.lineMode = true;
        }
        stdout.writeln('\nExited Hexwild cleanly.');
        exit(0);
      case 'w':
      case 'W':
        world.movePlayer(0, -1);
      case 's':
      case 'S':
        if (ch == 'S') {
          _save();
        } else {
          world.movePlayer(0, 1);
        }
      case 'a':
      case 'A':
        world.movePlayer(-1, 0);
      case 'd':
      case 'D':
        world.movePlayer(1, 0);
      case 'e':
      case 'E':
        world.interactAdjacent();
      case 'f':
      case 'F':
        world.useOrPlaceSelected();
      case 'u':
      case 'U':
        world.undo();
      case 'r':
      case 'R':
        world.redo();
      case 't':
      case 'T':
        darkTheme = !darkTheme;
        world.lastMessage = 'Theme switched to ${darkTheme ? "Dark" : "Light"}.';
      case '?':
        showHelp = !showHelp;
      case '\t':
        inspectorTab = InspectorTab.values[(inspectorTab.index + 1) % InspectorTab.values.length];
      case 'l':
      case 'L':
        _load();
      case 'c':
      case 'C':
        if (world.recipes.isNotEmpty) world.craft(world.recipes[0]);
      case 'v':
      case 'V':
        if (world.recipes.length > 1) world.craft(world.recipes[1]);
      case 'b':
      case 'B':
        if (world.recipes.length > 2) world.craft(world.recipes[2]);
      case 'n':
      case 'N':
        if (world.recipes.length > 3) world.craft(world.recipes[3]);
      default:
        if (code >= 49 && code <= 56) {
          world.selectedSlot = code - 49;
          final name = kItems[world.selectedItemId]?.shortName ?? world.selectedItemId;
          world.lastMessage = 'Selected slot ${code - 48}: $name.';
        }
    }
  }

  void _save() {
    try {
      storage.writeWorldBinary('default', world.encodeBinary());
      world.packets.emit(PacketOpcode.worldSave, world.tick, [0x01], 'Saved default.hwld');
      world.lastMessage = 'Saved world to saves/default.hwld.';
    } catch (e) {
      world.lastMessage = 'Save error: $e';
    }
  }

  void _load() {
    try {
      final decoded = storage.readWorldBinary('default');
      world.loadDecoded(decoded);
    } catch (e) {
      world.lastMessage = 'Load error: $e';
    }
  }
}
