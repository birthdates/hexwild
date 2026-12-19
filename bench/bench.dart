import 'dart:io';
import 'package:hexwild/src/binary_codec.dart';
import 'package:hexwild/src/world.dart';

void main() {
  final world = HexWorld(seed: 1337);
  final rawTileBytes = world.tiles.length * 2;
  final encoded = world.encodeBinary();

  final encodeSw = Stopwatch()..start();
  const iterations = 500;
  for (var i = 0; i < iterations; i++) {
    world.encodeBinary();
  }
  encodeSw.stop();

  final decodeSw = Stopwatch()..start();
  for (var i = 0; i < iterations; i++) {
    BinaryWorldCodec.decode(encoded);
  }
  decodeSw.stop();

  final ratio = (rawTileBytes / encoded.length).toStringAsFixed(2);
  stdout.writeln('=== Hexwild Benchmark (${iterations}x encode/decode on ${world.width}x${world.height} world) ===');
  stdout.writeln('Raw tile grid:   $rawTileBytes bytes');
  stdout.writeln('HWLD RLE+CRC32:  ${encoded.length} bytes (${ratio}x compression)');
  stdout.writeln('Encode total:    ${encodeSw.elapsedMilliseconds} ms (${(encodeSw.elapsedMicroseconds / iterations).toStringAsFixed(1)} us/op)');
  stdout.writeln('Decode total:    ${decodeSw.elapsedMilliseconds} ms (${(decodeSw.elapsedMicroseconds / iterations).toStringAsFixed(1)} us/op)');
}
