import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'binary_codec.dart';
import 'models.dart';

class StorageManager {
  StorageManager({String? baseDir})
      : baseDir = baseDir ?? '${Directory.current.path}/saves';

  final String baseDir;

  File saveFile(String name) {
    final safe = name.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
    return File('$baseDir/$safe.hwld');
  }

  void writeWorldBinary(String name, Uint8List bytes) {
    final dir = Directory(baseDir);
    if (!dir.existsSync()) {
      dir.createSync(recursive: true);
    }
    saveFile(name).writeAsBytesSync(bytes, flush: true);
  }

  DecodedWorld readWorldBinary(String name) {
    final file = saveFile(name);
    if (!file.existsSync()) {
      throw FileSystemException('Save file not found.', file.path);
    }
    final bytes = file.readAsBytesSync();
    return BinaryWorldCodec.decode(bytes);
  }

  List<Recipe> loadModRecipes(String modPath) {
    final file = File(modPath);
    if (!file.existsSync()) return const [];
    final raw = jsonDecode(file.readAsStringSync());
    if (raw is! Map<String, dynamic> || raw['recipes'] is! List) {
      throw FormatException('Invalid mod format in $modPath: expected {"recipes": [...]}.');
    }
    final list = <Recipe>[];
    for (final entry in raw['recipes'] as List) {
      if (entry is! Map<String, dynamic>) continue;
      final ing = <String, int>{};
      final rawIng = entry['ingredients'];
      if (rawIng is Map) {
        for (final kv in rawIng.entries) {
          ing[kv.key.toString()] = (kv.value as num).toInt();
        }
      }
      list.add(Recipe(
        id: entry['id'].toString(),
        outputItem: entry['outputItem'].toString(),
        outputCount: (entry['outputCount'] as num?)?.toInt() ?? 1,
        ingredients: ing,
        label: entry['label']?.toString() ?? entry['id'].toString(),
      ));
    }
    return list;
  }
}
