import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'model.dart';
import 'stickers.dart';
import 'theme.dart';

/// Dessine les stickers de lib/stickers.dart (générés par tool/stickers.py).

Path parseArt(String d) {
  final t = d.split(' ');
  final p = Path();
  var i = 0;
  double n() => double.parse(t[i++]);
  while (i < t.length) {
    switch (t[i++]) {
      case 'M':
        p.moveTo(n(), n());
      case 'L':
        p.lineTo(n(), n());
      case 'Q':
        p.quadraticBezierTo(n(), n(), n(), n());
      case 'C':
        p.cubicTo(n(), n(), n(), n(), n(), n());
      case 'Z':
        p.close();
    }
  }
  return p;
}

Color _tone(String t, Color c) => switch (t) {
      'c' => c,
      'd' => Color.lerp(c, const Color(0xFF3A2A20), .3)!,
      'l' => Color.lerp(c, Colors.white, .5)!,
      'w' => Colors.white,
      'k' => const Color(0xFF4A3F38),
      _ => Color(0xFF000000 | int.parse(t, radix: 16)),
    };

/// Ce sticker a-t-il un texte à soi ?
bool artHasText(String? k) => stickerArt[k]?.$4.any((l) => l.startsWith('T|')) ?? false;

final _pictures = <String, ui.Picture>{};

ui.Picture _picture(String kind, Color c, String text) {
  final key = '$kind|${c.toARGB32()}|$text';
  final hit = _pictures[key];
  if (hit != null) return hit;
  if (_pictures.length > 600) _pictures.clear();
  final (w, _, cut, raw) = stickerArt[kind]!;
  final layers = [for (final l in raw) l.split('|')];
  final paths = [for (final l in layers) l[0].toLowerCase() == 't' ? null : parseArt(l[4])];
  final rec = ui.PictureRecorder();
  final canvas = Canvas(rec);
  if (cut) {
    // bord blanc de sticker découpé, avec une petite ombre
    void silhouette(Color col) {
      for (final (i, l) in layers.indexed) {
        final p = paths[i];
        if (p == null) continue;
        final stroke = Paint()
          ..color = col
          ..style = PaintingStyle.stroke
          ..strokeJoin = StrokeJoin.round
          ..strokeCap = StrokeCap.round
          ..strokeWidth = double.parse(l[3]) + 9;
        canvas.drawPath(p, stroke);
        if (l[0] == 'f') canvas.drawPath(p, Paint()..color = col);
      }
    }

    canvas.saveLayer(null, Paint()..color = const Color(0x2E000000));
    canvas.translate(0, 1.6);
    silhouette(Colors.black);
    canvas.restore();
    silhouette(Colors.white);
  }
  for (final (i, l) in layers.indexed) {
    final col = _tone(l[1], c).withValues(alpha: double.parse(l[2]));
    final size = double.parse(l[3]);
    switch (l[0]) {
      case 'f':
        canvas.drawPath(paths[i]!, Paint()..color = col);
      case 's':
        canvas.drawPath(
            paths[i]!,
            Paint()
              ..color = col
              ..style = PaintingStyle.stroke
              ..strokeWidth = size
              ..strokeCap = StrokeCap.round
              ..strokeJoin = StrokeJoin.round);
      default:
        final parts = l[4].split(' ');
        final at = Offset(double.parse(parts[0]), double.parse(parts[1]));
        final t = l[0] == 'T' && text.isNotEmpty ? text : parts.skip(3).join(' ');
        final style = switch (parts[2]) {
          'script' => script(size, col),
          'title' => TextStyle(fontFamily: 'Cormorant', fontSize: size, color: col, fontWeight: FontWeight.w500, fontStyle: FontStyle.italic, height: 1),
          'caps' => body(size, col, w: FontWeight.w800),
          _ => TextStyle(fontFamily: 'PatrickHand', fontSize: size, color: col, height: 1.1),
        };
        final tp = TextPainter(text: TextSpan(text: t, style: style), textDirection: TextDirection.ltr)..layout();
        final k = l[0] == 'T' ? min(1.0, w * .8 / max(tp.width, 1)) : 1.0;
        canvas.save();
        canvas.translate(at.dx, at.dy);
        canvas.scale(k);
        tp.paint(canvas, Offset(-tp.width / 2, -tp.height / 2));
        canvas.restore();
        tp.dispose();
    }
  }
  return _pictures[key] = rec.endRecording();
}

class ArtPainter extends CustomPainter {
  final String kind, text;
  final Color c;
  ArtPainter(this.kind, this.c, this.text);
  @override
  void paint(Canvas canvas, Size size) {
    final (w, h, _, _) = stickerArt[kind]!;
    canvas.save();
    canvas.scale(size.width / w, size.height / h);
    canvas.drawPicture(_picture(kind, c, text));
    canvas.restore();
  }

  @override
  bool shouldRepaint(ArtPainter o) => o.kind != kind || o.c != c || o.text != text;
}

Deco artDeco((String, double, int, String) it, String page) {
  final (w, h, _, _) = stickerArt[it.$1]!;
  return Deco(page: page, type: 'kit', x: 300, y: 360, w: it.$2, h: it.$2 * h / w, style: {'k': it.$1, 'color': it.$3, if (it.$4.isNotEmpty) 'text': it.$4});
}

/// Vignette d'un sticker dans l'atelier.
Widget artThumb((String, double, int, String) it) {
  final (w, h, _, _) = stickerArt[it.$1]!;
  final k = min(78 / w, 66 / h);
  return SizedBox(width: 84, height: 72, child: Center(child: CustomPaint(size: Size(w * k, h * k), painter: ArtPainter(it.$1, Color(it.$3), it.$4))));
}
