import 'dart:io';
import 'package:hexwild/src/storage.dart';
import 'package:hexwild/src/tui.dart';
import 'package:hexwild/src/world.dart';

void main(List<String> args) {
  final storage = StorageManager();
  final modFile = File('mods/starter_pack.json');
  final extraRecipes = modFile.existsSync() ? storage.loadModRecipes(modFile.path) : null;

  final world = HexWorld(extraRecipes: extraRecipes);
  final tui = HexwildTui(world, storage: storage);

  if (args.contains('--snapshot') || args.contains('--headless-snapshot')) {
    if (args.contains('--packets')) {
      tui.inspectorTab = InspectorTab.packets;
    } else if (args.contains('--memory')) {
      tui.inspectorTab = InspectorTab.memory;
    }
    stdout.write(tui.renderFrame(ansi: false));
    return;
  }

  if (args.contains('--help') || args.contains('-h')) {
    stdout.writeln('hexwild v0.1.0 - Terminal survival/crafting sandbox with binary/packet/memory inspection');
    stdout.writeln('Usage: hexwild [--demo] [--snapshot] [--packets|--memory] [--help]');
    return;
  }

  tui.runInteractive();
}
