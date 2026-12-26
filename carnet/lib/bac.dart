import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:image/image.dart' as img;

import 'bac_web.dart' if (dart.library.io) 'bac_io.dart' as disk;
import 'model.dart' show newId, nowMs;

/// Une photo du bac d'inspirations.
class BacItem {
  final String id;
  final int w, h;
  final bool png; // détourée : fond transparent
  final Uint8List bytes;
  const BacItem(this.id, this.w, this.h, this.png, this.bytes);
  double get ratio => w / max(1, h);
  String get file => '${id}_${w}x$h.${png ? 'png' : 'jpg'}';

  static BacItem? of(String file, Uint8List b) {
    final m = RegExp(r'^(.+)_(\d+)x(\d+)\.(jpg|png)$').firstMatch(file);
    return m == null ? null : BacItem(m[1]!, int.parse(m[2]!), int.parse(m[3]!), m[4] == 'png', b);
  }
}

/// Le détourage automatique n'est pas encore prêt (la tablette le télécharge la première fois).
class CutNotReady implements Exception {}

/// Le bac : les photos partagées depuis Pinterest, la galerie ou l'appareil photo.
/// Elles restent sur l'appareil ; seules celles qu'on pose sur une page entrent dans le carnet.
class Bac extends ChangeNotifier {
  static final it = Bac();
  final List<BacItem> items = []; // la plus récente d'abord
  int busy = 0;
  int missed = 0; // liens partagés dont on n'a pas trouvé l'image
  bool _loaded = false;
  Future<void>? _sweeping;

  BacItem? byId(String id) {
    for (final i in items) {
      if (i.id == id) return i;
    }
    return null;
  }

  Future<void> load() async {
    if (!_loaded) {
      _loaded = true;
      try {
        final m = await disk.readBac();
        items.addAll([for (final e in m.entries) BacItem.of(e.key, e.value)].whereType<BacItem>());
        items.sort((a, b) => b.id.compareTo(a.id));
        notifyListeners();
      } catch (e) {
        debugPrint('Bac : $e');
      }
    }
    await sweep();
  }

  /// Range ce qui a été partagé vers le carnet depuis la dernière fois.
  Future<void> sweep() => _sweeping ??= _sweep().whenComplete(() => _sweeping = null);

  Future<void> _sweep() async {
    if (!_loaded) return;
    Map<String, Uint8List> inbox;
    try {
      inbox = await disk.readInbox();
    } catch (e) {
      debugPrint('Partage : $e');
      return;
    }
    if (inbox.isEmpty) return;
    busy += inbox.length;
    notifyListeners();
    for (final e in (inbox.entries.toList()..sort((a, b) => a.key.compareTo(b.key)))) {
      try {
        var b = e.value;
        if (e.key.endsWith('.url')) {
          final got = await imageFromLink(utf8.decode(b, allowMalformed: true)); // sans réseau : on réessaiera
          if (got == null) {
            missed++;
            await disk.removeInbox(e.key);
            continue;
          }
          b = got;
        }
        await add(b);
        await disk.removeInbox(e.key);
      } on http.ClientException catch (x) {
        debugPrint('Partage ${e.key} : $x');
      } on TimeoutException catch (x) {
        debugPrint('Partage ${e.key} : $x');
      } catch (x) {
        debugPrint('Partage ${e.key} : $x');
        missed++;
        await disk.removeInbox(e.key); // illisible : inutile de réessayer
      } finally {
        busy--;
        notifyListeners();
      }
    }
  }

  Future<BacItem> add(Uint8List raw, {bool png = false}) async {
    final (b, w, h) = await lighten(raw, 1400, png: png);
    final it = BacItem('${nowMs()}-${newId()}', w, h, png, b);
    await disk.writeBac(it.file, b);
    items.insert(0, it);
    notifyListeners();
    return it;
  }

  Future<void> remove(BacItem i) async {
    items.remove(i);
    notifyListeners();
    await disk.removeBac(i.file);
  }

  // ---------------------------------------------------------------- tableaux Pinterest
  String boardNote = ''; // ce qui n'a pas marché, à dire dans le tiroir
  bool boarding = false;
  DateTime? _boardAt;
  Set<String>? _pins; // épingles déjà arrivées une fois : une photo enlevée ne revient pas

  /// Va chercher les nouvelles épingles des tableaux reliés, au plus toutes les [every] minutes.
  Future<void> syncBoards(Iterable<String> boards, {int every = 5, http.Client? client}) async {
    final l = boards.where((b) => b.isNotEmpty).toSet();
    if (l.isEmpty || boarding || kIsWeb && client == null) return;
    if (_boardAt != null && DateTime.now().difference(_boardAt!).inMinutes < every) return;
    boarding = true;
    _boardAt = DateTime.now();
    notifyListeners();
    final c = client ?? http.Client();
    var note = '';
    try {
      await load();
      final seen = _pins ??= (await disk.readNote('pins.txt')).split('\n').where((t) => t.isNotEmpty).toSet();
      for (final b in l) {
        try {
          final pins = [for (final p in await fetchBoard(b, client: c)) if (!seen.contains(p.$1)) p];
          final now = nowMs();
          // par petits paquets, la plus récente devant
          for (var k = 0; k < pins.length; k += 4) {
            await Future.wait([for (var i = k; i < min(k + 4, pins.length); i++) _addPin(pins[i], now - i, seen, c)]);
            items.sort((a, b) => b.id.compareTo(a.id));
            notifyListeners();
            await disk.writeNote('pins.txt', seen.join('\n'));
          }
        } on BoardMissing {
          note = 'Tableau introuvable. Vérifie sur Pinterest qu’il n’est pas secret.';
        } catch (e) {
          debugPrint('Tableau $b : $e');
          note = 'Pinterest ne répond pas pour l’instant.';
        }
      }
    } finally {
      if (client == null) c.close();
      boarding = false;
      boardNote = note;
      notifyListeners();
    }
  }

  Future<void> _addPin((String, String) p, int at, Set<String> seen, http.Client c) async {
    try {
      Future<http.Response> get(String u) => c.get(Uri.parse(u), headers: _agent).timeout(const Duration(seconds: 25));
      var r = await get(bigPin(p.$2));
      if (!_isImage(r)) r = await get(p.$2);
      if (!_isImage(r)) return;
      final (b, w, h) = await lighten(r.bodyBytes, 1000);
      final it = BacItem('$at-p${p.$1}', w, h, false, b);
      await disk.writeBac(it.file, b);
      items.add(it);
      seen.add(p.$1);
    } catch (e) {
      debugPrint('Épingle ${p.$1} : $e'); // on réessaiera la prochaine fois
    }
  }

  static const _ch = MethodChannel('carnet/cut');

  /// Isole le sujet d'une photo (Android). Renvoie un PNG à fond transparent, ou null si rien n'est trouvé.
  static Future<Uint8List?> autoCut(Uint8List b) async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return null;
    try {
      final out = await _ch.invokeMethod<Uint8List>('cut', b);
      return out == null ? null : await trim(out);
    } on PlatformException catch (e) {
      if (e.code == 'wait') throw CutNotReady();
      debugPrint('Détourage : $e');
      return null;
    }
  }
}

Future<ui.Image> decodeImage(Uint8List b, {int? side}) async {
  final buf = await ui.ImmutableBuffer.fromUint8List(b);
  final c = await ui.instantiateImageCodecWithSize(buf, getTargetSize: (w, h) {
    if (side == null || max(w, h) <= side) return ui.TargetImageSize(width: w, height: h);
    final k = side / max(w, h);
    return ui.TargetImageSize(width: max(1, (w * k).round()), height: max(1, (h * k).round()));
  });
  return (await c.getNextFrame()).image;
}

Uint8List _jpg((int, int, Uint8List, int) a) {
  final px = a.$3;
  for (var i = 0; i + 3 < px.length; i += 4) {
    final t = 255 - px[i + 3]; // transparent : sur fond blanc
    if (t == 0) continue;
    for (var k = 0; k < 3; k++) {
      px[i + k] = min(255, px[i + k] + t);
    }
    px[i + 3] = 255;
  }
  return img.encodeJpg(img.Image.fromBytes(width: a.$1, height: a.$2, bytes: px.buffer, bytesOffset: px.offsetInBytes, numChannels: 4), quality: a.$4);
}

/// Réduit une image à [side] pixels de côté au plus, en JPEG (ou en PNG pour garder la transparence).
Future<(Uint8List, int, int)> lighten(Uint8List raw, int side, {bool png = false, int quality = 84}) async {
  final im = await decodeImage(raw, side: side);
  final w = im.width, h = im.height;
  try {
    if (png) return ((await im.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List(), w, h);
    final px = Uint8List.fromList((await im.toByteData(format: ui.ImageByteFormat.rawRgba))!.buffer.asUint8List());
    return (await compute(_jpg, (w, h, px, quality)), w, h);
  } finally {
    im.dispose();
  }
}

/// La couleur moyenne d'une image.
Future<int> averageColor(Uint8List b) async {
  final im = await decodeImage(b, side: 24);
  final px = (await im.toByteData(format: ui.ImageByteFormat.rawRgba))!.buffer.asUint8List();
  im.dispose();
  var r = 0, g = 0, l = 0;
  final n = max(1, px.length ~/ 4);
  for (var i = 0; i + 3 < px.length; i += 4) {
    r += px[i];
    g += px[i + 1];
    l += px[i + 2];
  }
  return 0xFF000000 | ((r ~/ n) << 16) | ((g ~/ n) << 8) | (l ~/ n);
}

/// Enlève les bords transparents d'un PNG. Null s'il ne reste rien.
Future<Uint8List?> trim(Uint8List b) async {
  final im = await decodeImage(b, side: 1000);
  final px = (await im.toByteData(format: ui.ImageByteFormat.rawRgba))!.buffer.asUint8List();
  var x0 = im.width, y0 = im.height, x1 = -1, y1 = -1;
  for (var y = 0; y < im.height; y++) {
    for (var x = 0; x < im.width; x++) {
      if (px[(y * im.width + x) * 4 + 3] < 24) continue;
      x0 = min(x0, x);
      x1 = max(x1, x);
      y0 = min(y0, y);
      y1 = max(y1, y);
    }
  }
  if (x1 - x0 < 8 || y1 - y0 < 8) {
    im.dispose();
    return null;
  }
  return _crop(im, ui.Rect.fromLTRB(x0.toDouble(), y0.toDouble(), x1 + 1.0, y1 + 1.0));
}

/// Enlève quelques pixels de bord (à moitié transparents après une capture).
Future<Uint8List> shave(Uint8List b, double px) async {
  final im = await decodeImage(b);
  return _crop(im, ui.Rect.fromLTWH(px, px, im.width - px * 2, im.height - px * 2));
}

Future<Uint8List> _crop(ui.Image im, ui.Rect r, {ui.Path? clip}) async {
  final rec = ui.PictureRecorder();
  final c = ui.Canvas(rec)..translate(-r.left, -r.top);
  if (clip != null) c.clipPath(clip);
  c.drawImage(im, ui.Offset.zero, ui.Paint());
  final out = await rec.endRecording().toImage(max(1, r.width.ceil()), max(1, r.height.ceil()));
  final d = (await out.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List();
  out.dispose();
  im.dispose();
  return d;
}

/// Garde l'intérieur du contour tracé ([poly] : positions de 0 à 1 dans l'image).
Future<Uint8List?> cutOut(Uint8List b, List<ui.Offset> poly) async {
  if (poly.length < 3) return null;
  final im = await decodeImage(b, side: 1000);
  final p = [for (final o in poly) ui.Offset(o.dx.clamp(0.0, 1.0) * im.width, o.dy.clamp(0.0, 1.0) * im.height)];
  final path = ui.Path()..moveTo((p.first.dx + p.last.dx) / 2, (p.first.dy + p.last.dy) / 2);
  for (var i = 0; i < p.length; i++) {
    final n = p[(i + 1) % p.length];
    path.quadraticBezierTo(p[i].dx, p[i].dy, (p[i].dx + n.dx) / 2, (p[i].dy + n.dy) / 2);
  }
  path.close();
  final r = path.getBounds().intersect(ui.Rect.fromLTWH(0, 0, im.width.toDouble(), im.height.toDouble()));
  if (r.width < 8 || r.height < 8) {
    im.dispose();
    return null;
  }
  return _crop(im, r, clip: path);
}

// ---------------------------------------------------------------- liens partagés

const _agent = {'User-Agent': 'Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0 Safari/537.36', 'Accept-Language': 'fr,en;q=0.8'};

/// L'adresse contenue dans un texte partagé.
String? linkIn(String text) => RegExp(r'https?://[^\s<>"]+').firstMatch(text)?[0];

/// La même image Pinterest, en grand.
String bigPin(String url) => url.replaceFirst(RegExp(r'pinimg\.com/\d+x\d*(_RS)?/'), 'pinimg.com/736x/');

/// L'image principale annoncée par une page web (c'est celle des aperçus de liens).
String? imageInHtml(String html) {
  String clean(String s) => s.replaceAll('&amp;', '&').replaceAll(r'\u002F', '/').replaceAll(r'\/', '/');
  for (final key in const ['og:image', 'twitter:image']) {
    for (final m in RegExp(r'<meta[^>]+>', caseSensitive: false).allMatches(html)) {
      final tag = m[0]!;
      if (!RegExp('["\']$key(:src|:secure_url)?["\']').hasMatch(tag)) continue;
      final u = RegExp('content=["\']([^"\']+)["\']').firstMatch(tag)?[1];
      if (u != null && u.startsWith('http')) return bigPin(clean(u));
    }
  }
  final pin = RegExp(r'https:(?:\\?/|\\u002F){2}i\.pinimg\.com[^"\s\)]+?\.(?:jpg|png|webp)').firstMatch(html)?[0];
  return pin == null ? null : bigPin(clean(pin));
}

bool _isImage(http.Response r) => r.statusCode == 200 && (r.headers['content-type'] ?? '').startsWith('image/') && r.bodyBytes.length > 500;

/// Va chercher l'image d'un lien partagé (épingle, page, image). Null s'il n'y en a pas.
Future<Uint8List?> imageFromLink(String text, {http.Client? client}) async {
  final url = linkIn(text);
  if (url == null) return null;
  final c = client ?? http.Client();
  Future<http.Response> get(String u) => c.get(Uri.parse(u), headers: _agent).timeout(const Duration(seconds: 25));
  try {
    final r = await get(url);
    if (_isImage(r)) return r.bodyBytes;
    var found = imageInHtml(utf8.decode(r.bodyBytes, allowMalformed: true));
    if (found == null && RegExp(r'//(pin\.it|[^/]*pinterest\.)').hasMatch(url)) {
      final o = await get('https://www.pinterest.com/oembed.json?url=${Uri.encodeComponent('${r.request?.url ?? url}')}');
      if (o.statusCode == 200) {
        final j = jsonDecode(o.body);
        if (j is Map && j['thumbnail_url'] is String) found = imageInHtml('<meta property="og:image" content="${j['thumbnail_url']}">');
      }
    }
    if (found == null) return null;
    final i = await get(found);
    return _isImage(i) ? i.bodyBytes : null;
  } on FormatException {
    return null;
  } finally {
    if (client == null) c.close();
  }
}

// ---------------------------------------------------------------- tableaux Pinterest

class BoardMissing implements Exception {}

/// « pseudo/tableau » d'après l'adresse d'un tableau. Null si c'est autre chose (épingle, profil, recherche…).
String? boardPath(String url) {
  final u = Uri.tryParse(url);
  if (u == null || !RegExp(r'^([a-z]+\.)?pinterest(\.[a-z]+)+$').hasMatch(u.host) || u.host.startsWith('api.')) return null;
  final s = u.pathSegments.where((t) => t.isNotEmpty).toList();
  if (s.length < 2 || s[0].startsWith('_') || s[1].startsWith('_')) return null;
  if (const {'pin', 'ideas', 'search', 'today', 'explore', 'topics', 'business', 'settings', 'url_shortener', 'login', 'signup'}.contains(s[0])) return null;
  return '${s[0]}/${s[1]}';
}

/// Retrouve un tableau d'après ce qu'on a collé : adresse, lien court pin.it, ou « pseudo/nom du tableau ».
Future<String?> findBoard(String text, {http.Client? client}) async {
  final t = text.trim();
  var url = linkIn(t);
  if (url == null) {
    final bare = RegExp(r'((?:[a-z]+\.)?pinterest\.[a-z.]+|pin\.it)/\S+').firstMatch(t)?[0];
    if (bare == null) {
      final m = RegExp(r'^@?([^\s/@]+)/([^/]+?)/?$').firstMatch(t);
      return m == null ? null : '${m[1]}/${m[2]!.trim().toLowerCase().replaceAll(RegExp(r'\s+'), '-')}';
    }
    url = 'https://$bare';
  }
  final c = client ?? http.Client();
  try {
    for (var hop = 0; hop < 7; hop++) {
      final b = boardPath(url!);
      if (b != null) return b;
      final at = Uri.parse(url);
      if (!RegExp(r'(^|\.)(pin\.it|pinterest(\.[a-z]+)+)$').hasMatch(at.host)) return null;
      final q = http.Request('GET', at)
        ..followRedirects = false
        ..headers.addAll(_agent);
      final r = await http.Response.fromStream(await c.send(q).timeout(const Duration(seconds: 20)));
      final to = r.headers['location'];
      if (to != null) {
        final web = to.startsWith('http') || to.startsWith('/') ? to : linkIn(Uri.decodeFull(to));
        if (web == null) return null;
        url = at.resolve(web).toString();
        continue;
      }
      // pas de redirection : l'adresse est écrite dans la page
      final html = utf8.decode(r.bodyBytes, allowMalformed: true);
      for (final m in RegExp('(?:og:url|canonical)["\'][^>]*?(?:content|href)=["\']([^"\']+)|(?:content|href)=["\'](https?://[^"\']+)["\'][^>]*?(?:og:url|canonical)').allMatches(html)) {
        final b = boardPath(m[1] ?? m[2] ?? '');
        if (b != null) return b;
      }
      return null;
    }
    return null;
  } finally {
    if (client == null) c.close();
  }
}

/// Les dernières épingles d'un tableau public (numéro, image), la plus récente d'abord.
Future<List<(String, String)>> fetchBoard(String board, {http.Client? client}) async {
  final c = client ?? http.Client();
  final path = board.split('/').map(Uri.encodeComponent).join('/');
  Future<http.Response> get(String u) => c.get(Uri.parse(u), headers: _agent).timeout(const Duration(seconds: 25));
  try {
    final r = await get('https://widgets.pinterest.com/v3/pidgets/boards/$path/pins/');
    if (r.statusCode == 200) {
      final j = jsonDecode(utf8.decode(r.bodyBytes, allowMalformed: true));
      final pins = j is Map && j['data'] is Map ? (j['data'] as Map)['pins'] : null;
      if (pins is List) {
        return [
          for (final p in pins)
            if (p is Map && p['images'] is Map)
              if ((p['images'] as Map)['564x'] ?? (p['images'] as Map)['236x'] case {'url': final String u}) ('${p['id']}', u),
        ];
      }
    }
    // l'autre porte d'entrée : le flux du tableau
    final f = await get('https://www.pinterest.com/$path.rss');
    if (f.statusCode == 404) throw BoardMissing();
    if (f.statusCode != 200) throw http.ClientException('tableau : ${f.statusCode}');
    final out = <(String, String)>[];
    for (final m in RegExp(r'<item>.*?</item>', dotAll: true).allMatches(utf8.decode(f.bodyBytes, allowMalformed: true))) {
      final id = RegExp(r'/pin/(\d+)').firstMatch(m[0]!)?[1], u = RegExp(r'https://i\.pinimg\.com/[^"&\s<]+').firstMatch(m[0]!)?[0];
      if (id != null && u != null) out.add((id, u));
    }
    return out;
  } finally {
    if (client == null) c.close();
  }
}
