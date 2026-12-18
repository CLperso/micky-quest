import 'dart:io';
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart';

Future<Directory> _root() async => Directory('${(await getApplicationSupportDirectory()).path}/stickers');

/// Tous les stickers importés : famille → nom → octets.
Future<Map<String, Map<String, Uint8List>>> readPacks() async {
  final out = <String, Map<String, Uint8List>>{};
  final root = await _root();
  if (!await root.exists()) return out;
  final dirs = await root.list().where((e) => e is Directory).toList();
  for (final d in dirs) {
    final files = (await (d as Directory).list().where((e) => e is File).toList()).cast<File>()..sort((a, b) => a.path.compareTo(b.path));
    if (files.isEmpty) continue;
    final m = out[d.path.split('/').last] = {};
    for (final f in files) {
      m[f.path.split('/').last] = await f.readAsBytes();
    }
  }
  return out;
}

Future<void> writeSticker(String pack, String name, Uint8List bytes) async {
  final d = Directory('${(await _root()).path}/$pack');
  await d.create(recursive: true);
  await File('${d.path}/$name').writeAsBytes(bytes);
}

Future<void> removeSticker(String pack, String name) async {
  final f = File('${(await _root()).path}/$pack/$name');
  if (await f.exists()) await f.delete();
}

Future<void> removePack(String pack) async {
  final d = Directory('${(await _root()).path}/$pack');
  if (await d.exists()) await d.delete(recursive: true);
}
