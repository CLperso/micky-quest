import 'dart:math';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import 'canvas.dart';
import 'model.dart';
import 'store.dart';
import 'theme.dart';

// =====================================================================
// Structures de modèles (« shape ») et stickers dessinés (« kit »)
// Tout est un élément de déco : on le déplace, on l'agrandit, on le recolore, on le supprime.
// =====================================================================

const _ink = Color(0xFF4A3F38);

class ShapePainter extends CustomPainter {
  final String kind;
  final Color c;
  final Map<String, dynamic> s;
  ShapePainter(this.kind, this.c, this.s);

  void _t(Canvas canvas, String t, Offset at, double size, {Color? col, bool center = false, String font = 'hand'}) {
    final st = font == 'caps'
        ? body(size, col ?? c, w: FontWeight.w800).copyWith(letterSpacing: size * .18)
        : hand(size, col ?? c);
    final tp = TextPainter(text: TextSpan(text: t, style: st), textDirection: TextDirection.ltr)..layout();
    tp.paint(canvas, center ? at - Offset(tp.width / 2, tp.height / 2) : at - Offset(0, tp.height / 2));
  }

  @override
  void paint(Canvas canvas, Size z) {
    final p = Paint()
      ..color = c
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round;
    final soft = Paint()
      ..color = c.withValues(alpha: .45)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;
    final labels = (s['labels'] as List?)?.map((e) => '$e').toList() ?? const <String>[];
    final n = (s['n'] as num?)?.toInt() ?? 8;
    switch (kind) {
      case 'lines': // lignes pour écrire
        final gap = (s['gap'] as num?)?.toDouble() ?? 40;
        for (var y = gap; y <= z.height; y += gap) {
          canvas.drawLine(Offset(0, y), Offset(z.width, y), soft);
        }
      case 'numbered': // lignes numérotées (gratitude)
        final gap = z.height / n;
        for (var i = 0; i < n; i++) {
          final y = gap * (i + 1);
          canvas.drawLine(Offset(34, y), Offset(z.width, y), soft);
          _t(canvas, '${i + 1}.', Offset(4, y - gap * .35), gap * .5);
        }
      case 'checks': // liste à cocher
        final gap = z.height / n;
        for (var i = 0; i < n; i++) {
          final y = gap * (i + .65);
          canvas.drawCircle(Offset(10, y), 7, p);
          canvas.drawLine(Offset(28, y + 8), Offset(z.width, y + 8), soft);
        }
      case 'grid': // suivi d'habitudes : lignes × jours
        final rows = max(1, labels.length);
        final cols = (s['cols'] as num?)?.toInt() ?? 7;
        const lw = 130.0;
        final cw = (z.width - lw) / cols, rh = (z.height - 26) / rows;
        final days = (s['days'] as List?)?.map((e) => '$e').toList() ?? ['L', 'M', 'M', 'J', 'V', 'S', 'D'];
        for (var j = 0; j < cols; j++) {
          _t(canvas, days[j % days.length], Offset(lw + cw * j + cw / 2, 10), 16, center: true, font: 'caps');
        }
        for (var i = 0; i < rows; i++) {
          final y = 26 + rh * i;
          _t(canvas, labels[i], Offset(0, y + rh / 2), min(24, rh * .55));
          for (var j = 0; j < cols; j++) {
            final r = Rect.fromLTWH(lw + cw * j + 3, y + 3, cw - 6, rh - 6);
            canvas.drawRRect(RRect.fromRectAndRadius(r, const Radius.circular(4)), p);
          }
        }
      case 'jar': // bocal d'humeur : des ronds vides à colorier
        final neck = Rect.fromLTWH(z.width * .22, 0, z.width * .56, z.height * .08);
        canvas.drawRRect(RRect.fromRectAndRadius(neck, const Radius.circular(8)), Paint()..color = c.withValues(alpha: .25));
        canvas.drawRRect(RRect.fromRectAndRadius(neck, const Radius.circular(8)), p);
        final body0 = RRect.fromRectAndRadius(Rect.fromLTWH(0, z.height * .1, z.width, z.height * .9), Radius.circular(z.width * .16));
        canvas.drawRRect(body0, p..strokeWidth = 2);
        const cols = 6;
        final cell = (z.width - 40) / cols;
        for (var i = 0; i < n; i++) {
          final cx = 20 + cell * (i % cols) + cell / 2;
          final cy = z.height - 26 - cell * (i ~/ cols) - cell / 2 + 10;
          if (cy < z.height * .16) break;
          canvas.drawCircle(Offset(cx, cy), cell * .4, soft..strokeWidth = 1.4);
          _t(canvas, '${i + 1}', Offset(cx, cy), cell * .28, center: true, col: c.withValues(alpha: .5));
        }
      case 'box': // boîte à pensées
        final lid = Rect.fromLTWH(0, 0, z.width, z.height * .14);
        canvas.drawRRect(RRect.fromRectAndRadius(lid, const Radius.circular(10)), Paint()..color = c.withValues(alpha: .22));
        canvas.drawRRect(RRect.fromRectAndRadius(lid, const Radius.circular(10)), p);
        canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(z.width * .04, z.height * .16, z.width * .92, z.height * .84), const Radius.circular(18)), p..strokeWidth = 2);
      case 'bottle': // gourde graduée
        final cap = Rect.fromLTWH(z.width * .3, 0, z.width * .4, z.height * .09);
        canvas.drawRRect(RRect.fromRectAndRadius(cap, const Radius.circular(6)), Paint()..color = c.withValues(alpha: .6));
        final b = RRect.fromRectAndRadius(Rect.fromLTWH(0, z.height * .11, z.width, z.height * .89), Radius.circular(z.width * .2));
        canvas.drawRRect(b, p..strokeWidth = 2);
        final marks = labels.isEmpty ? ['8h', '10h', '12h', '14h', '16h', '18h', '20h'] : labels;
        for (var i = 0; i < marks.length; i++) {
          final y = z.height * .2 + (z.height * .72) * i / max(1, marks.length - 1);
          canvas.drawLine(Offset(z.width * .12, y), Offset(z.width * .4, y), soft);
          _t(canvas, marks[i], Offset(z.width * .46, y), 15);
        }
      case 'bars': // sommeil : un axe d'heures, une ligne par jour
        final hours = (s['hours'] as List?)?.map((e) => '$e').toList() ?? ['4', '5', '6', '7', '8', '9', '10'];
        final rows = n;
        final lw = 34.0;
        final cw = (z.width - lw) / hours.length, rh = (z.height - 26) / rows;
        for (var j = 0; j < hours.length; j++) {
          _t(canvas, hours[j], Offset(lw + cw * j, 10), 15, center: true, font: 'caps');
          canvas.drawLine(Offset(lw + cw * j, 22), Offset(lw + cw * j, z.height), soft);
        }
        for (var i = 0; i < rows; i++) {
          final y = 26 + rh * i;
          _t(canvas, '${i + 1}', Offset(4, y + rh / 2), min(18, rh * .6));
          canvas.drawLine(Offset(lw, y + rh), Offset(z.width, y + rh), soft);
        }
      case 'month': // calendrier
        final days = ['L', 'M', 'M', 'J', 'V', 'S', 'D'];
        final cw = z.width / 7, rh = (z.height - 26) / 6;
        for (var j = 0; j < 7; j++) {
          _t(canvas, days[j], Offset(cw * j + cw / 2, 10), 16, center: true, font: 'caps');
        }
        for (var i = 0; i < 6; i++) {
          for (var j = 0; j < 7; j++) {
            canvas.drawRect(Rect.fromLTWH(cw * j, 26 + rh * i, cw, rh), soft);
          }
        }
      case 'week': // semaine en colonnes de jours
        final days = labels.isEmpty ? ['lundi', 'mardi', 'mercredi', 'jeudi', 'vendredi', 'samedi', 'dimanche'] : labels;
        final rh = z.height / days.length;
        for (var i = 0; i < days.length; i++) {
          final y = rh * i;
          final tag = RRect.fromRectAndRadius(Rect.fromLTWH(0, y + 6, 110, 30), const Radius.circular(6));
          canvas.drawRRect(tag, Paint()..color = c.withValues(alpha: .18 + (i % 3) * .06));
          _t(canvas, days[i], Offset(10, y + 21), 22);
          canvas.drawLine(Offset(0, y + rh - 2), Offset(z.width, y + rh - 2), soft);
        }
      case 'circles': // une rangée de ronds (eau, humeur…)
        final r = min(z.height / 2 - 2, z.width / n / 2 - 3);
        for (var i = 0; i < n; i++) {
          canvas.drawCircle(Offset(z.width / n * (i + .5), z.height / 2), r, p);
        }
      case 'table': // tableau (lectures)
        final cols = labels.isEmpty ? ['titre', 'auteur', 'note'] : labels;
        final rows = n;
        final cw = z.width / cols.length, rh = (z.height - 30) / rows;
        for (var j = 0; j < cols.length; j++) {
          _t(canvas, cols[j], Offset(cw * j + cw / 2, 14), 16, center: true, font: 'caps');
        }
        canvas.drawRect(Rect.fromLTWH(0, 0, z.width, z.height), p);
        canvas.drawLine(Offset(0, 30), Offset(z.width, 30), p);
        for (var j = 1; j < cols.length; j++) {
          canvas.drawLine(Offset(cw * j, 0), Offset(cw * j, z.height), soft);
        }
        for (var i = 1; i < rows; i++) {
          canvas.drawLine(Offset(0, 30 + rh * i), Offset(z.width, 30 + rh * i), soft);
        }
    }
  }

  @override
  bool shouldRepaint(ShapePainter o) => true;
}

/// Stickers dessinés : fanion, nuage, papier déchiré, note quadrillée, to do, icône, dentelle, étiquette, pince, brin, fleur, cœur, feuille, lune, polaroïd.
class KitPainter extends CustomPainter {
  final String kind;
  final Color c;
  final String? glyph;
  KitPainter(this.kind, this.c, {this.glyph});

  Path _torn(Size z, int seed) {
    final r = Random(seed);
    final p = Path()..moveTo(0, r.nextDouble() * 4);
    for (var x = 0.0; x <= z.width; x += 10) {
      p.lineTo(x, r.nextDouble() * 5);
    }
    for (var y = 0.0; y <= z.height; y += 12) {
      p.lineTo(z.width - r.nextDouble() * 4, y);
    }
    for (var x = z.width; x >= 0; x -= 10) {
      p.lineTo(x, z.height - r.nextDouble() * 6);
    }
    for (var y = z.height; y >= 0; y -= 12) {
      p.lineTo(r.nextDouble() * 4, y);
    }
    return p..close();
  }

  @override
  void paint(Canvas canvas, Size z) {
    final fill = Paint()..color = c;
    final line = Paint()
      ..color = _ink.withValues(alpha: .55)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.3
      ..strokeCap = StrokeCap.round;
    final white = Paint()..color = Colors.white.withValues(alpha: .85);
    final shadow = Paint()
      ..color = const Color(0x22000000)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3);
    switch (kind) {
      case 'fanion':
        final p = Path()
          ..moveTo(0, 0)
          ..lineTo(z.width, 0)
          ..lineTo(z.width * .88, z.height / 2)
          ..lineTo(z.width, z.height)
          ..lineTo(0, z.height)
          ..close();
        canvas.drawPath(p.shift(const Offset(1, 2)), shadow);
        canvas.drawPath(p, fill);
      case 'nuage':
        final p = Path()
          ..moveTo(z.width * .18, z.height * .78)
          ..cubicTo(-z.width * .02, z.height * .78, -z.width * .02, z.height * .4, z.width * .2, z.height * .42)
          ..cubicTo(z.width * .2, z.height * .08, z.width * .55, z.height * .02, z.width * .6, z.height * .3)
          ..cubicTo(z.width * .8, z.height * .14, z.width * 1.02, z.height * .38, z.width * .88, z.height * .6)
          ..cubicTo(z.width * 1.0, z.height * .86, z.width * .7, z.height * .95, z.width * .6, z.height * .82)
          ..cubicTo(z.width * .48, z.height * .98, z.width * .24, z.height * .95, z.width * .18, z.height * .78)
          ..close();
        canvas.drawPath(p.shift(const Offset(1, 2)), shadow);
        canvas.drawPath(p, fill);
      case 'papier':
        final p = _torn(z, 3);
        canvas.drawPath(p.shift(const Offset(1, 2)), shadow);
        canvas.drawPath(p, fill);
      case 'quadri':
        final r = RRect.fromRectAndRadius(Offset.zero & z, const Radius.circular(6));
        canvas.drawRRect(r.shift(const Offset(1, 2)), shadow);
        canvas.drawRRect(r, fill);
        final g = Paint()
          ..color = _ink.withValues(alpha: .12)
          ..strokeWidth = 1;
        for (var x = 12.0; x < z.width; x += 14) {
          canvas.drawLine(Offset(x, 4), Offset(x, z.height - 4), g);
        }
        for (var y = 12.0; y < z.height; y += 14) {
          canvas.drawLine(Offset(4, y), Offset(z.width - 4, y), g);
        }
      case 'todo':
        final r = RRect.fromRectAndRadius(Offset.zero & z, const Radius.circular(12));
        canvas.drawRRect(r.shift(const Offset(1, 2)), shadow);
        canvas.drawRRect(r, fill);
        final tp = TextPainter(text: TextSpan(text: 'to do', style: script(z.width * .16, Colors.white)), textDirection: TextDirection.ltr)..layout();
        tp.paint(canvas, Offset(z.width * .1, z.height * .05));
        final w = Paint()
          ..color = Colors.white.withValues(alpha: .9)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6;
        for (var i = 0; i < 5; i++) {
          final y = z.height * (.34 + i * .13);
          canvas.drawCircle(Offset(z.width * .14, y), z.width * .035, w);
          canvas.drawLine(Offset(z.width * .24, y + 4), Offset(z.width * .9, y + 4), w..strokeWidth = 1);
        }
      case 'icone':
        canvas.drawCircle(z.center(Offset.zero).translate(1, 2), z.shortestSide / 2, shadow);
        canvas.drawCircle(z.center(Offset.zero), z.shortestSide / 2, fill);
        if (glyph != null) {
          final tp = TextPainter(text: TextSpan(text: glyph, style: TextStyle(fontSize: z.shortestSide * .5, color: Colors.white)), textDirection: TextDirection.ltr)..layout();
          tp.paint(canvas, z.center(Offset.zero) - Offset(tp.width / 2, tp.height / 2));
        }
      case 'dentelle':
        final r = z.height * .45;
        final p = Path()..moveTo(0, 0);
        p.lineTo(z.width, 0);
        p.lineTo(z.width, z.height * .4);
        for (var x = z.width; x > 0; x -= r * 2) {
          p.arcToPoint(Offset(max(0, x - r * 2), z.height * .4), radius: Radius.circular(r), clockwise: true);
        }
        p.close();
        canvas.drawPath(p.shift(const Offset(0, 1)), shadow);
        canvas.drawPath(p, fill);
        final hole = Paint()..color = Colors.white.withValues(alpha: .7);
        for (var x = r; x < z.width; x += r * 2) {
          canvas.drawCircle(Offset(x, z.height * .42), r * .28, hole);
          canvas.drawCircle(Offset(x, z.height * .14), r * .16, hole);
        }
      case 'etiquette':
        final p = Path()
          ..moveTo(z.width * .22, 0)
          ..lineTo(z.width * .78, 0)
          ..lineTo(z.width, z.height * .16)
          ..lineTo(z.width, z.height)
          ..lineTo(0, z.height)
          ..lineTo(0, z.height * .16)
          ..close();
        canvas.drawPath(p.shift(const Offset(1, 2)), shadow);
        canvas.drawPath(p, fill);
        canvas.drawCircle(Offset(z.width / 2, z.height * .12), z.width * .08, Paint()..color = Colors.white);
        canvas.drawCircle(Offset(z.width / 2, z.height * .12), z.width * .08, line..strokeWidth = 2);
      case 'pince':
        final g = Paint()..color = c;
        canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(z.width * .15, z.height * .38, z.width * .7, z.height * .62), const Radius.circular(4)), g);
        canvas.drawPath(
            Path()
              ..moveTo(z.width * .25, z.height * .42)
              ..cubicTo(z.width * .25, -z.height * .05, z.width * .75, -z.height * .05, z.width * .75, z.height * .42),
            Paint()
              ..color = c
              ..style = PaintingStyle.stroke
              ..strokeWidth = z.width * .07);
        canvas.drawRect(Rect.fromLTWH(z.width * .2, z.height * .5, z.width * .6, z.height * .06), white);
      case 'brin':
        final stem = Paint()
          ..color = _ink.withValues(alpha: .6)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.4;
        canvas.drawPath(
            Path()
              ..moveTo(z.width / 2, z.height)
              ..cubicTo(z.width * .44, z.height * .6, z.width * .58, z.height * .3, z.width / 2, 0),
            stem);
        for (var i = 0; i < 7; i++) {
          final y = z.height * (.88 - i * .12);
          final d = i.isEven ? 1 : -1;
          canvas.save();
          canvas.translate(z.width / 2 + d * z.width * .16, y);
          canvas.rotate(d * -0.6);
          canvas.drawOval(Rect.fromCenter(center: Offset.zero, width: z.width * .34, height: z.width * .16), fill);
          canvas.restore();
        }
      case 'fleur':
        final m = z.center(Offset.zero);
        final r = z.shortestSide * .26;
        for (var i = 0; i < 5; i++) {
          final a = i * 2 * pi / 5 - pi / 2;
          canvas.save();
          canvas.translate(m.dx + cos(a) * r, m.dy + sin(a) * r);
          canvas.rotate(a + pi / 2);
          canvas.drawOval(Rect.fromCenter(center: Offset.zero, width: r * 1.1, height: r * 1.6), fill);
          canvas.restore();
        }
        canvas.drawCircle(m, r * .45, Paint()..color = const Color(0xFFC6A26A));
      case 'coeur':
        final p = Path()
          ..moveTo(z.width / 2, z.height * .9)
          ..cubicTo(-z.width * .1, z.height * .45, z.width * .2, -z.height * .1, z.width / 2, z.height * .28)
          ..cubicTo(z.width * .8, -z.height * .1, z.width * 1.1, z.height * .45, z.width / 2, z.height * .9)
          ..close();
        canvas.drawPath(p, fill);
      case 'feuille':
        final p = Path()
          ..moveTo(z.width / 2, z.height)
          ..cubicTo(-z.width * .1, z.height * .6, z.width * .1, z.height * .1, z.width / 2, 0)
          ..cubicTo(z.width * .9, z.height * .1, z.width * 1.1, z.height * .6, z.width / 2, z.height)
          ..close();
        canvas.drawPath(p, fill);
        canvas.drawLine(Offset(z.width / 2, z.height), Offset(z.width / 2, z.height * .1), Paint()
          ..color = Colors.white.withValues(alpha: .5)
          ..strokeWidth = 1.2);
      case 'lune':
        final m = z.center(Offset.zero);
        final r = z.shortestSide * .45;
        final p = Path.combine(PathOperation.difference, Path()..addOval(Rect.fromCircle(center: m, radius: r)), Path()..addOval(Rect.fromCircle(center: m.translate(r * .45, -r * .2), radius: r * .85)));
        canvas.drawPath(p, fill);
      case 'polaroid':
        final r = Offset.zero & z;
        canvas.drawRect(r.shift(const Offset(2, 3)), shadow);
        canvas.drawRect(r, Paint()..color = Colors.white);
        canvas.drawRect(Rect.fromLTWH(z.width * .07, z.width * .07, z.width * .86, z.height - z.width * .3), fill);
    }
  }

  @override
  bool shouldRepaint(KitPainter o) => o.kind != kind || o.c != c || o.glyph != glyph;
}

// =====================================================================
// Modèles de pages (structures + déco), aux couleurs de la palette
// =====================================================================
class PageModel {
  final String id, name, cat; // cat : journal, agenda, suivis, scrap
  final List<Deco> Function(Pal p) build;
  const PageModel(this.id, this.name, this.cat, this.build);
}

Deco _d(String type, double x, double y, double w, double h, Map<String, dynamic> style, {double rot = 0}) => Deco(page: '', type: type, x: x, y: y, w: w, h: h, rot: rot, style: style);
Deco _title(String t, Pal p, {double y = 70, double w = 360, String over = ''}) => _d('text', 300, y, w, 70, {'text': t, 'font': 'script', 'color': p.ink.toARGB32()});
Deco _over(String t, Pal p, {double y = 28}) => _d('text', 300, y, min(420, 30.0 + t.length * 14), 22, {'text': t, 'font': 'caps', 'color': p.soft.toARGB32()});
Deco _quote(String t, Pal p, {double y = 790, double w = 420}) => _d('frame', 300, y, w, 70, {'pattern': 'rounded', 'color': p.acc2.toARGB32(), 'fill': p.tint.toARGB32()});
Deco _quoteText(String t, Pal p, {double y = 790}) => _d('text', 300, y, min(380, 20.0 + t.length * 11), 30, {'text': t, 'font': 'hand', 'color': p.ink.toARGB32()});
Deco _kit(String k, double x, double y, double w, double h, Color c, {double rot = 0, String? glyph}) => _d('kit', x, y, w, h, {'k': k, 'color': c.toARGB32(), if (glyph != null) 'glyph': glyph}, rot: rot);
Deco _shape(String k, double x, double y, double w, double h, Color c, [Map<String, dynamic> extra = const {}]) => _d('shape', x, y, w, h, {'k': k, 'color': c.toARGB32(), ...extra});
Deco _washi(double x, double y, double w, Color c, {double rot = 0, String pattern = 'stripes'}) => _d('washi', x, y, w, 26, {'color': c.toARGB32(), 'pattern': pattern, 'opacity': .75}, rot: rot);

final pageModels = <PageModel>[
  PageModel('libre', 'Page libre', 'journal', (p) => []),
  PageModel('gratitude', 'Gratitude', 'journal', (p) => [
        _over('aujourd’hui', p),
        _title('Gratitude', p),
        _kit('papier', 260, 150, 400, 46, p.tint, rot: -.01),
        _d('text', 250, 150, 360, 26, {'text': 'je suis reconnaissante pour…', 'font': 'hand', 'color': p.ink.toARGB32()}),
        _shape('numbered', 260, 360, 420, 330, p.soft, {'n': 5}),
        _kit('brin', 520, 340, 70, 200, p.acc2, rot: .1),
        _kit('fleur', 510, 230, 50, 50, p.acc),
        _quote('', p, y: 700),
        _quoteText('il y a toujours une raison de dire merci ♡', p, y: 700),
      ]),
  PageModel('humeur', 'Bocal d’humeur', 'suivis', (p) => [
        _over('ce mois-ci', p),
        _title('Bocal d’humeur', p),
        _shape('jar', 220, 430, 300, 470, p.soft, {'n': 31}),
        _kit('papier', 480, 330, 170, 250, p.card, rot: .04),
        _d('text', 480, 240, 120, 34, {'text': 'légende', 'font': 'script', 'color': p.ink.toARGB32()}),
        for (final (i, c) in [p.acc2, p.acc3, p.acc, p.tint, p.soft, p.cover].indexed) _kit('coeur', 430, 280 + i * 32.0, 22, 22, c),
        for (final (i, t) in ['super', 'bien', 'ça va', 'fatiguée', 'anxieuse', 'triste'].indexed) _d('text', 500, 280 + i * 32.0, 90, 24, {'text': t, 'font': 'hand', 'color': p.ink.toARGB32()}),
        _washi(220, 196, 120, p.acc2, rot: -.05),
        _quoteText('it’s okay to feel all the feelings', p, y: 760),
      ]),
  PageModel('pensees', 'Boîte à pensées', 'journal', (p) => [
        _over('vider sa tête', p),
        _title('Boîte à pensées', p),
        _shape('box', 220, 420, 320, 380, p.soft),
        _d('text', 220, 400, 200, 80, {'text': 'écris · plie · laisse partir', 'font': 'hand', 'color': p.soft.toARGB32()}),
        _kit('papier', 490, 360, 170, 300, p.tint, rot: .03),
        _d('text', 490, 260, 120, 30, {'text': 'mode d’emploi', 'font': 'script', 'color': p.ink.toARGB32()}),
        for (final (i, t) in ['• écris la pensée', '• plie-la', '• mets-la dans la boîte', '• respire'].indexed) _d('text', 490, 310 + i * 40.0, 150, 26, {'text': t, 'font': 'hand', 'color': p.ink.toARGB32()}),
        _kit('nuage', 110, 160, 90, 60, p.tint),
        _quoteText('tu n’es pas tes pensées', p, y: 760),
      ]),
  PageModel('habitudes', 'Habitudes', 'suivis', (p) => [
        _over('cette semaine', p),
        _title('Habitudes', p),
        _shape('grid', 300, 360, 520, 420, p.soft, {'labels': ['eau', 'lecture', 'sport', 'méditation', 'kannada', 'journal', '8 h de sommeil', 'skincare']}),
        _kit('brin', 70, 680, 60, 150, p.acc2, rot: -.2),
        _quote('', p, y: 700, w: 300),
        _quoteText('petites habitudes, grands changements', p, y: 700),
      ]),
  PageModel('eau', 'Hydratation', 'suivis', (p) => [
        _over('suivi', p),
        _title('Hydratation', p),
        _shape('bottle', 240, 450, 190, 470, p.soft),
        _kit('papier', 460, 380, 160, 130, p.tint, rot: -.04),
        _d('text', 460, 380, 120, 60, {'text': 'objectif : 8 verres', 'font': 'hand', 'color': p.ink.toARGB32()}),
        _shape('circles', 300, 740, 420, 46, p.soft, {'n': 8}),
        _kit('feuille', 470, 210, 40, 60, p.acc2, rot: .4),
      ]),
  PageModel('sommeil', 'Sommeil', 'suivis', (p) => [
        _over('ce mois-ci', p),
        _title('Sommeil', p),
        _kit('lune', 470, 70, 50, 50, p.acc3),
        _shape('bars', 270, 450, 400, 600, p.soft, {'n': 31}),
        _kit('papier', 510, 500, 120, 150, p.tint, rot: .05),
        _d('text', 510, 500, 90, 60, {'text': 'le repos aussi, c’est productif', 'font': 'hand', 'color': p.ink.toARGB32()}),
      ]),
  PageModel('journee', 'Journée fleurie', 'agenda', (p) => [
        _title('Ma journée', p, y: 60),
        _d('frame', 300, 300, 560, 600, {'pattern': 'double', 'color': p.acc2.toARGB32()}),
        _d('frame', 160, 190, 230, 120, {'pattern': 'rounded', 'color': p.line.toARGB32()}),
        _d('text', 120, 150, 120, 26, {'text': 'priorités', 'font': 'script', 'color': p.acc.toARGB32()}),
        _d('frame', 430, 190, 230, 120, {'pattern': 'rounded', 'color': p.line.toARGB32()}),
        _d('text', 400, 150, 100, 26, {'text': 'humeur', 'font': 'script', 'color': p.acc.toARGB32()}),
        _shape('circles', 430, 205, 190, 34, p.soft, {'n': 5}),
        _d('frame', 160, 380, 230, 220, {'pattern': 'rounded', 'color': p.line.toARGB32()}),
        _d('text', 110, 290, 100, 26, {'text': 'to do', 'font': 'script', 'color': p.acc.toARGB32()}),
        _shape('checks', 160, 395, 200, 170, p.soft, {'n': 6}),
        _d('frame', 430, 380, 230, 220, {'pattern': 'rounded', 'color': p.line.toARGB32()}),
        _d('text', 400, 290, 100, 26, {'text': 'notes', 'font': 'script', 'color': p.acc.toARGB32()}),
        _d('frame', 160, 540, 230, 80, {'pattern': 'rounded', 'color': p.line.toARGB32()}),
        _d('text', 110, 515, 80, 24, {'text': 'eau', 'font': 'script', 'color': p.acc.toARGB32()}),
        _shape('circles', 160, 555, 200, 30, p.soft, {'n': 8}),
        _d('frame', 430, 540, 230, 80, {'pattern': 'rounded', 'color': p.line.toARGB32()}),
        _d('text', 410, 515, 140, 24, {'text': 'gratitude', 'font': 'script', 'color': p.acc.toARGB32()}),
        _d('frame', 300, 700, 500, 110, {'pattern': 'rounded', 'color': p.line.toARGB32()}),
        _d('text', 140, 662, 100, 24, {'text': 'demain', 'font': 'script', 'color': p.acc.toARGB32()}),
        _kit('fleur', 40, 40, 44, 44, p.acc),
        _kit('brin', 560, 640, 50, 120, p.acc2, rot: .2),
        _kit('fleur', 560, 30, 36, 36, p.tint),
      ]),
  PageModel('semaine', 'Semaine', 'agenda', (p) => [
        _over('semaine', p),
        _title('Ma semaine', p),
        _shape('week', 220, 460, 340, 650, p.soft),
        _kit('papier', 490, 260, 160, 200, p.tint, rot: .03),
        _d('text', 490, 200, 120, 30, {'text': 'focus', 'font': 'script', 'color': p.ink.toARGB32()}),
        _kit('todo', 490, 560, 170, 230, p.acc2, rot: -.03),
        _washi(490, 448, 90, p.acc3, rot: .05),
      ]),
  PageModel('mois', 'Mois', 'agenda', (p) => [
        _over('le mois', p),
        _title('Mon mois', p),
        _shape('month', 300, 380, 530, 440, p.soft),
        _kit('papier', 300, 720, 500, 120, p.tint),
        _d('text', 150, 690, 120, 30, {'text': 'à retenir', 'font': 'script', 'color': p.ink.toARGB32()}),
      ]),
  PageModel('lectures', 'Lectures', 'journal', (p) => [
        _over('mes livres', p),
        _title('Lectures', p),
        _shape('table', 300, 420, 520, 520, p.soft, {'n': 10, 'labels': ['titre', 'auteur', 'note']}),
        _quoteText('un livre est un rêve que l’on tient', p, y: 760),
      ]),
  PageModel('selfcare', 'Self-care', 'journal', (p) => [
        _over('prendre soin de moi', p),
        _title('Self-care', p),
        for (final (i, t) in ['tête', 'corps', 'cœur', 'âme'].indexed) ...[
          _kit('fanion', 120, 200 + i * 140.0, 150, 46, [p.tint, p.acc2, p.acc, p.acc3][i]),
          _d('text', 100, 200 + i * 140.0, 80, 28, {'text': t, 'font': 'hand', 'color': p.ink.toARGB32()}),
          _shape('lines', 400, 210 + i * 140.0, 330, 110, p.soft, {'gap': 36}),
        ],
        _quoteText('prends soin de toi pour continuer à fleurir', p, y: 790),
      ]),
  PageModel('braindump', 'Brain dump', 'journal', (p) => [
        _over('tout ce qui encombre', p),
        _title('Brain dump', p),
        _d('frame', 300, 460, 520, 640, {'pattern': 'dashed', 'color': p.soft.toARGB32()}),
        _kit('nuage', 520, 80, 80, 54, p.tint),
      ]),
  PageModel('scrap', 'Scrapbook', 'scrap', (p) => [
        _kit('papier', 200, 330, 330, 430, p.tint, rot: -.05),
        _kit('polaroid', 340, 330, 260, 320, p.cover, rot: .05),
        _kit('pince', 340, 160, 40, 60, p.acc3),
        _kit('etiquette', 130, 240, 110, 180, p.cover, rot: -.12),
        _kit('papier', 210, 620, 300, 140, p.card, rot: -.03),
        _kit('dentelle', 300, 740, 520, 40, Colors.white),
        _kit('fleur', 480, 560, 90, 90, p.acc),
        _washi(470, 120, 140, p.acc, rot: .25, pattern: 'check'),
      ]),
];

/// Pose un modèle sur une page : chaque élément devient une déco modifiable.
Future<void> applyModel(Store store, String page, List<Deco> items, {bool replace = false}) async {
  store.snapshot(page);
  if (replace) {
    for (final d in store.pageDecos(page)) {
      d.del = true;
      d.mod = nowMs();
    }
  }
  var z = store.topZ(page);
  for (final m in items) {
    final d = m.copyTo(page);
    d.z = z++;
    store.decos[d.id] = d;
  }
  await store.commit();
}

/// Aperçu d'un modèle (ses éléments, en petit).
class ModelPreview extends StatelessWidget {
  final List<Deco> items;
  final Color paper;
  const ModelPreview({super.key, required this.items, required this.paper});
  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    return FittedBox(
      child: Container(
        width: pageW,
        height: pageH,
        color: paper,
        child: Stack(clipBehavior: Clip.hardEdge, children: [
          for (final d in items)
            Positioned(
              left: d.x - d.w / 2,
              top: d.y - d.h / 2,
              width: d.w,
              height: d.h,
              child: Transform.rotate(angle: d.rot, child: renderDeco(d, store)),
            ),
        ]),
      ),
    );
  }
}

/// Choisir un modèle : intégré ou à moi. Renvoie (nom, éléments à poser) — vide = page libre — ou null.
Future<(String, List<Deco>)?> pickModel(BuildContext context, {String title = 'Modèles', String cat = 'tout', bool image = false}) async {
  final store = StoreScope.read(context);
  final pal = Pal.byId(store.theme);
  return showModalBottomSheet<(String, List<Deco>)>(
    context: context,
    isScrollControlled: true,
    backgroundColor: pal.paper,
    builder: (ctx) => StoreScope(store: store, child: _ModelSheet(title: title, cat: cat, image: image)),
  );
}

class _ModelSheet extends StatefulWidget {
  final String title, cat;
  final bool image; // proposer une image à soi, posée en pleine page
  const _ModelSheet({required this.title, this.cat = 'tout', this.image = false});
  @override
  State<_ModelSheet> createState() => _ModelSheetState();
}

class _ModelSheetState extends State<_ModelSheet> {
  late String _cat = widget.cat;

  /// Une image (capture, modèle acheté ou téléchargé…) ajustée à la page, sans la rogner.
  Future<void> _ownImage(Store store) async {
    final x = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 1400, maxHeight: 1800, imageQuality: 85);
    if (x == null) return;
    final bytes = await x.readAsBytes();
    final im = await decodeImageFromList(bytes);
    final k = min(pageW / im.width, pageH / im.height);
    final id = await store.addImage(encodeImage(bytes));
    if (!mounted) return;
    Navigator.pop(context, ('Image', [Deco(page: '', type: 'image', x: pageW / 2, y: pageH / 2, w: im.width * k, h: im.height * k, style: {'img': id, 'shape': 'page'})]));
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final pal = Pal.byId(store.theme);
    final mine = store.pageTemplates;
    final cats = const {'tout': 'tout', 'journal': 'journal', 'agenda': 'agenda', 'suivis': 'suivis', 'scrap': 'scrapbook', 'mine': 'mes modèles'};
    final tiles = <(String, List<Deco>)>[
      if (_cat != 'mine')
        for (final m in pageModels.where((m) => _cat == 'tout' || m.cat == _cat)) (m.name, m.build(pal)),
      if (_cat == 'tout' || _cat == 'mine' || _cat == 'agenda')
        for (final t in mine) (t.name, t.items.map((e) => Deco.fromJson(e)).toList()),
    ];
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: .85,
      builder: (ctx, sc) => ListView(controller: sc, padding: const EdgeInsets.fromLTRB(20, 16, 20, 30), children: [
        Text(widget.title, style: titleFont(34, pal.ink)),
        const SizedBox(height: 8),
        Wrap(spacing: 6, runSpacing: 6, children: [
          for (final e in cats.entries) ChoiceChip(label: Text(e.value), selected: _cat == e.key, onSelected: (_) => setState(() => _cat = e.key)),
        ]),
        const SizedBox(height: 14),
        Wrap(spacing: 14, runSpacing: 16, children: [
          if (widget.image)
            GestureDetector(
              onTap: () => _ownImage(store),
              child: SizedBox(
                width: 120,
                child: Column(children: [
                  Container(
                    width: 120,
                    height: 172,
                    decoration: BoxDecoration(color: pal.card, borderRadius: BorderRadius.circular(8), border: Border.all(color: pal.acc, width: 1.6)),
                    child: Icon(Icons.add_photo_alternate_outlined, size: 34, color: pal.acc),
                  ),
                  const SizedBox(height: 4),
                  Text('Mon image', textAlign: TextAlign.center, style: script(19, pal.ink)),
                ]),
              ),
            ),
          for (final (name, items) in tiles)
            GestureDetector(
              onTap: () => Navigator.pop(context, (name, items)),
              child: SizedBox(
                width: 120,
                child: Column(children: [
                  Container(
                    width: 120,
                    height: 172,
                    decoration: BoxDecoration(borderRadius: BorderRadius.circular(8), border: Border.all(color: pal.line), boxShadow: const [BoxShadow(color: Color(0x14000000), blurRadius: 6, offset: Offset(0, 2))]),
                    child: ClipRRect(borderRadius: BorderRadius.circular(8), child: ModelPreview(items: items, paper: pal.paper)),
                  ),
                  const SizedBox(height: 4),
                  Text(name, textAlign: TextAlign.center, style: script(19, pal.ink)),
                ]),
              ),
            ),
        ]),
        const SizedBox(height: 14),
        Text('Chaque élément posé se déplace, se recolore et se supprime en mode déco. Une page qui te plaît : Atelier › Favoris › « Garder la déco de cette page ».',
            style: body(12, pal.soft, w: FontWeight.w600)),
      ]),
    );
  }
}

// =====================================================================
// Kits de stickers (pour l'atelier)
// =====================================================================
class KitItem {
  final String type; // kit ou shape
  final String k;
  final double w, h;
  final Color Function(Pal) color;
  final String? glyph;
  const KitItem(this.type, this.k, this.w, this.h, this.color, {this.glyph});
}

final stickerKits = <String, List<KitItem>>{
  'Automne cosy': [
    for (final c in const [0xFFE7D7C1, 0xFFF2DFD1, 0xFF9CA88A, 0xFFB79E86, 0xFF7A5A45]) KitItem('kit', 'fanion', 180, 46, (_) => Color(c)),
    KitItem('kit', 'papier', 180, 180, (p) => const Color(0xFFF1E6D6)),
    KitItem('kit', 'quadri', 170, 170, (p) => p.card),
    KitItem('kit', 'nuage', 150, 100, (_) => const Color(0xFFC07A55)),
    KitItem('kit', 'nuage', 150, 100, (_) => const Color(0xFF5A4D45)),
    KitItem('kit', 'feuille', 60, 90, (_) => const Color(0xFFC07A55)),
    KitItem('kit', 'brin', 70, 180, (_) => const Color(0xFF9CA88A)),
    for (final (c, g) in const [(0xFFE7D7C1, '☕'), (0xFFB79E86, '📖'), (0xFF7A5A45, '🌿'), (0xFF9CA88A, '✎'), (0xFFC07A55, '♡'), (0xFF5A4D45, '☾')]) KitItem('kit', 'icone', 64, 64, (_) => Color(c), glyph: g),
    KitItem('kit', 'lune', 70, 70, (_) => const Color(0xFFC6A26A)),
  ],
  'Jardin fleuri': [
    for (final c in const [0xFFD9A9A0, 0xFFE2A397, 0xFFB9A3B0, 0xFFF3E1DC, 0xFFE8C67A]) KitItem('kit', 'fleur', 80, 80, (_) => Color(c)),
    KitItem('kit', 'brin', 70, 180, (_) => const Color(0xFF9CA88A)),
    KitItem('kit', 'brin', 70, 180, (_) => const Color(0xFFB9A3B0)),
    for (final c in const [0xFFD9A9A0, 0xFFC07A55, 0xFF9CA88A]) KitItem('kit', 'coeur', 50, 46, (_) => Color(c)),
    KitItem('kit', 'dentelle', 300, 40, (_) => Colors.white),
    KitItem('kit', 'etiquette', 110, 180, (_) => const Color(0xFFE2C9A6)),
    KitItem('kit', 'pince', 44, 66, (_) => const Color(0xFFC6A26A)),
    KitItem('kit', 'polaroid', 220, 270, (_) => const Color(0xFFE8B48F)),
    KitItem('kit', 'papier', 200, 120, (_) => const Color(0xFFFBF5EA)),
  ],
  'To do': [
    KitItem('kit', 'todo', 200, 270, (_) => const Color(0xFF9CA88A)),
    KitItem('kit', 'todo', 200, 270, (_) => const Color(0xFFC07A55)),
    KitItem('shape', 'checks', 240, 220, (p) => p.soft),
    KitItem('shape', 'lines', 300, 200, (p) => p.soft),
    KitItem('shape', 'circles', 300, 40, (p) => p.soft),
    KitItem('kit', 'quadri', 170, 170, (p) => p.card),
    KitItem('shape', 'week', 300, 520, (p) => p.soft),
    KitItem('shape', 'month', 420, 360, (p) => p.soft),
  ],
};

Deco kitDeco(KitItem it, Pal p, String page) => Deco(
    page: page,
    type: it.type,
    x: 300,
    y: 360,
    w: it.w,
    h: it.h,
    style: {'k': it.k, 'color': it.color(p).toARGB32(), if (it.glyph != null) 'glyph': it.glyph});

Widget kitThumb(KitItem it, Pal p) => SizedBox(
      width: 56,
      height: 56,
      child: FittedBox(
        child: SizedBox(
          width: it.w,
          height: it.h,
          child: CustomPaint(painter: it.type == 'kit' ? KitPainter(it.k, it.color(p), glyph: it.glyph) : ShapePainter(it.k, it.color(p), const {})),
        ),
      ),
    );
