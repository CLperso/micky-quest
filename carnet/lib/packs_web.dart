import 'dart:typed_data';

// Sur PC, les paquets importés ne restent que le temps de la visite ;
// les stickers déjà collés, eux, sont dans le carnet.
Future<Map<String, Map<String, Uint8List>>> readPacks() async => {};
Future<void> writeSticker(String pack, String name, Uint8List bytes) async {}
Future<void> removeSticker(String pack, String name) async {}
Future<void> removePack(String pack) async {}
