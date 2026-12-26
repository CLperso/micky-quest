import 'dart:io';
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart';

Future<Directory> _dir(String name) async => Directory('${(await getApplicationSupportDirectory()).path}/$name').create(recursive: true);

/// Les photos du bac (nom → octets).
Future<Map<String, Uint8List>> readBac() async {
  final out = <String, Uint8List>{};
  await for (final f in (await _dir('bac')).list()) {
    if (f is File) out[f.path.split('/').last] = await f.readAsBytes();
  }
  return out;
}

Future<void> writeBac(String name, Uint8List b) async => File('${(await _dir('bac')).path}/$name').writeAsBytes(b, flush: true);
Future<void> removeBac(String name) async {
  final f = File('${(await _dir('bac')).path}/$name');
  if (await f.exists()) await f.delete();
}

/// Ce que d'autres applis ont partagé vers le carnet, en attente d'être rangé (voir ShareActivity).
Future<Map<String, Uint8List>> readInbox() async {
  final out = <String, Uint8List>{};
  await for (final f in (await _dir('bac_inbox')).list()) {
    if (f is File && !f.path.endsWith('.part')) out[f.path.split('/').last] = await f.readAsBytes();
  }
  return out;
}

Future<void> removeInbox(String name) async {
  final f = File('${(await _dir('bac_inbox')).path}/$name');
  if (await f.exists()) await f.delete();
}

/// Une petite note gardée sur l'appareil (épingles déjà reçues).
Future<String> readNote(String name) async {
  final f = File('${(await _dir('bac_notes')).path}/$name');
  return await f.exists() ? f.readAsString() : '';
}

Future<void> writeNote(String name, String t) async => File('${(await _dir('bac_notes')).path}/$name').writeAsString(t, flush: true);
