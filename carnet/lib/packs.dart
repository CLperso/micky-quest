import 'dart:ui' as ui;

import 'package:archive/archive.dart';
import 'package:flutter/foundation.dart';

import 'packs_web.dart' if (dart.library.io) 'packs_io.dart' as disk;

/// Les stickers importés par l'utilisatrice (fichier .zip ou images).
/// Ils restent sur l'appareil, hors de l'enregistrement du carnet ; seul un sticker collé y entre.
class Packs {
  static final Map<String, Map<String, Uint8List>> all = {};
  static bool _loaded = false;
  static const loose = 'Mes stickers';

  static Future<void> load() async {
    if (_loaded) return;
    _loaded = true;
    try {
      _sort(await disk.readPacks());
    } catch (e) {
      debugPrint('Stickers : $e');
    }
  }

  static void _sort(Map<String, Map<String, Uint8List>> more) {
    final m = {...more, ...all};
    final keys = m.keys.toList()..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    final sorted = {for (final k in keys) k: m[k]!};
    all
      ..clear()
      ..addAll(sorted);
  }

  static bool _isImage(String n) => RegExp(r'\.(png|webp|jpe?g|gif)$', caseSensitive: false).hasMatch(n);
  static String _clean(String s) {
    final t = s.replaceAll(RegExp(r'[\\/:*?"<>|\x00-\x1f]'), ' ').replaceAll(RegExp(r'^[.\s]+'), '').trim();
    return t.isEmpty ? loose : t;
  }

  /// (famille, nom) pour chaque image d'un fichier choisi.
  static List<(String, String, Uint8List)> unpack(String fileName, Uint8List bytes) {
    final zip = bytes.length > 3 && bytes[0] == 0x50 && bytes[1] == 0x4B;
    if (!zip) return _isImage(fileName) ? [(loose, _clean(fileName), bytes)] : [];
    final base = _clean(fileName.replaceAll(RegExp(r'\.zip$', caseSensitive: false), ''));
    final out = <(String, String, Uint8List)>[];
    for (final f in ZipDecoder().decodeBytes(bytes).files) {
      final parts = f.name.replaceAll('\\', '/').split('/');
      if (!f.isFile || !_isImage(f.name) || parts.last.startsWith('.') || parts.contains('__MACOSX')) continue;
      out.add((parts.length > 1 ? _clean(parts[parts.length - 2]) : base, _clean(parts.last), Uint8List.fromList(f.content as List<int>)));
    }
    return out;
  }

  /// Une grande image est réduite : collée, elle doit rester légère dans le carnet.
  static Future<Uint8List> _light(Uint8List b) async {
    if (b.length < 200000) return b;
    final buf = await ui.ImmutableBuffer.fromUint8List(b);
    final d = await ui.ImageDescriptor.encoded(buf);
    final wide = d.width >= d.height;
    final big = (wide ? d.width : d.height) > 640;
    final codec = await d.instantiateCodec(targetWidth: big && wide ? 640 : null, targetHeight: big && !wide ? 640 : null);
    final im = (await codec.getNextFrame()).image;
    final data = await im.toByteData(format: ui.ImageByteFormat.png);
    im.dispose();
    final small = data?.buffer.asUint8List();
    return small != null && small.length < b.length ? small : b;
  }

  /// Importe un fichier ; renvoie la première famille touchée et le nombre de stickers ajoutés.
  static Future<(String?, int, Map<String, Map<String, Uint8List>>)> import(String fileName, Uint8List bytes) async {
    String? first;
    var n = 0;
    final more = <String, Map<String, Uint8List>>{};
    final added = <String, Map<String, Uint8List>>{}; // ce que ce fichier apporte
    for (final (pack, name, raw) in unpack(fileName, bytes)) {
      try {
        final b = await _light(raw);
        await disk.writeSticker(pack, name, b);
        (more[pack] ??= {...?all[pack]})[name] = b;
        (added[pack] ??= {})[name] = b;
        first ??= pack;
        n++;
      } catch (e) {
        debugPrint('Sticker $name : $e');
      }
    }
    for (final k in more.keys) {
      all[k] = more[k]!;
    }
    _sort({});
    return (first, n, added);
  }

  static Future<void> remove(String pack, String name) async {
    all[pack]?.remove(name);
    if (all[pack]?.isEmpty ?? false) all.remove(pack);
    await disk.removeSticker(pack, name);
  }

  static Future<void> removeAll(String pack) async {
    all.remove(pack);
    await disk.removePack(pack);
  }
}
