# hexwild

[![CI & Release](https://github.com/liamkubicki/hexwild/actions/workflows/ci.yml/badge.svg)](https://github.com/liamkubicki/hexwild/actions/workflows/ci.yml)
[![License: GPL v3](https://img.shields.io/badge/License-GPLv3-blue.svg)](LICENSE)
[![Dart](https://img.shields.io/badge/Dart-3.2%2B-0175C2.svg)](https://dart.dev)

A terminal **survival & crafting sandbox** built in **Dart** where the world itself is a live **binary container, packet stream, and memory arena** you can inspect in real time.

## Live Preview

```text
┌──────────────────────────────────────────────────────────────────────────────────────────────────┐
│ HEXWILD v0.1.0  |  07:48 DAY  |  Biome: Meadow  |  HP:100 EN:92  |  HWLD:1130B  |  Pkts:1        │
├──────────────────────────────────────────────────────────────────────────────────────────────────┤
│ TTTTTT.TT,*,T,T,,,T,,,,#,,T##%.##..#%%%#%#  │  INSPECTOR: [HEX] PKT MEM                          │
│ T,,T*TT,TT,,T,.,,,T,,.,,T,%##.%.*%...%%..%  │ ────────────────────────────────────────────────   │
│ ,*,T,,,T,,,.,,.,,.~,,,,,,..%%...#..*%.....  │ Magic: HWLD  v1  1130B  CRC:0x7c4e2a11             │
│ ...         [Meadow / Signal Forest / Core  │ 0000: 48 57 4c 44 01 00 2c 00  HWLD..,.            │
│  i   @   i   Vault / Ash Flats / Abyssal    │ 0008: 12 00 39 05 00 00 4e 00  ..9...N.            │
│ =         B  Heap + dynamic torch lighting] │ 0010: 16 00 09 00 64 5c 85 01  ....d\..            │
├──────────────────────────────────────────────────────────────────────────────────────────────────┤
│ *[1:Wood=6]* [2:Stone=5] [3:Crystal=3] [4:Shard=2] [5:Torch=3] [6:Wall=2] [7:Beacon=1] [8:Rat=2] │
│ Status: Welcome to Hexwild! Press ? for help, Tab for inspector.   |   Undo:0 Redo:0             │
│ C:Torch x2  V:Cipher Wall x2  B:Hex Beacon x1  N:Ration x1  |  WASD E F Tab ? S L Q              │
└──────────────────────────────────────────────────────────────────────────────────────────────────┘
```

## Why I built this

Most terminal games hide their state behind opaque objects. **hexwild** flips that inside out: every step, mined tile, crafted torch, and save file updates a real `HWLD` binary image (RLE-compressed with CRC32 integrity), emits an `HWP1` binary sync packet into a ring buffer, and tracks virtual slab memory utilization—right next to your camp.

## Features

| Feature | Details |
| :--- | :--- |
| **5 Biomes** | Meadow, Signal Forest, Core Vault, Ash Flats, Abyssal Heap |
| **Day-Night & Lighting** | Smooth ambient light curve + dynamic torch, beacon, and crystal falloff |
| **Crafting & Inventory** | 8-slot hotbar, resource harvesting, placement, rations, moddable JSON recipes |
| **Undo / Redo** | Full reversible history stack for mining, placing, and crafting |
| **Binary Codec (`HWLD`)** | Custom 24-byte header + RLE tile payload + CRC32 validation |
| **Packet Inspector (`HWP1`)** | Live ring buffer of framed sync packets with opcode & payload summaries |
| **Memory Arena View** | Live slab map (`ChunkBuf`, `LightMap`, `Entities`, `InvSlab`, `PktRing`, `UndoLog`) |
| **Cross-Platform Builds** | Native executables for Linux, macOS, and Windows via GitHub Actions |

## Quick Start

```bash
# Run interactively (preloaded demo world)
make run

# Run headless snapshot for any inspector tab
dart run bin/hexwild.dart --snapshot
dart run bin/hexwild.dart --snapshot --packets
dart run bin/hexwild.dart --snapshot --memory

# Run tests & benchmarks
make test
make bench
```

## Benchmarks

Measured with `dart run bench/bench.dart` (500 iterations on a `44x18` world, macOS arm64, Dart 3.14.4):

| Metric | Result |
| :--- | :--- |
| Raw tile grid | `1584 bytes` |
| `HWLD` RLE + CRC32 | `1130 bytes` (`1.40x` compression) |
| Encode speed | `31.3 us/op` (`15 ms` / 500 ops) |
| Decode speed | `31.8 us/op` (`15 ms` / 500 ops) |

## Extensibility (Mods)

Drop custom crafting recipes into `mods/starter_pack.json` and they are automatically loaded at startup.

## License

GNU General Public License v3.0 — see [LICENSE](LICENSE).
