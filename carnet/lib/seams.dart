import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

/// Les pinceaux de couture : (clé, nom, taille, couleur de départ).
const seams = [
  ('piqure', 'Piqûre', 2.2, 0xFF4A3F3C),
  ('surpiqure', 'Surpiqûre', 2.0, 0xFFC9A06A),
  ('zigzag', 'Zigzag', 9.0, 0xFF4A3F3C),
  ('croix', 'Point de croix', 9.0, 0xFFB4584A),
  ('zip', 'Fermeture éclair', 15.0, 0xFF6E7F8E),
  ('dentelle', 'Dentelle', 20.0, 0xFFFFFFFF),
  ('volant', 'Volant', 34.0, 0xFFEBC4C4),
  ('frange', 'Franges', 24.0, 0xFFC9A06A),
  ('croquet', 'Croquet', 11.0, 0xFFB4584A),
  ('perles', 'Perles', 7.0, 0xFFF1E9DB),
  ('boutons', 'Boutons', 16.0, 0xFFB4584A),
];

/// Dessine une finition le long de [line]. Le côté qui pend (dentelle, volant, franges) est à droite du geste.
void drawSeam(Canvas canvas, String kind, Path line, Offset start, double w, Color c) {
  const ink = Color(0xFF4A3F3C);
  final dark = Color.lerp(c, ink, .42)!, edge = Color.lerp(c, ink, .3)!, light = Color.lerp(c, const Color(0xFFFFFFFF), .55)!;
  Paint pen(Color k, double t, {StrokeCap cap = StrokeCap.round}) => Paint()
    ..color = k
    ..style = PaintingStyle.stroke
    ..strokeWidth = t
    ..strokeCap = cap
    ..strokeJoin = StrokeJoin.round;
  final m = line.computeMetrics().firstOrNull;
  final len = m?.length ?? 0;
  (Offset, Offset) at(double d) {
    if (m == null || len < .5) return (start, const Offset(1, 0));
    final t = m.getTangentForOffset(d.clamp(0, len))!;
    return (t.position, t.vector);
  }

  /// Le point à la distance [d] le long du trait, décalé de [o] sur le côté.
  Offset side(double d, double o) {
    final (p, v) = at(d);
    return p + Offset(-v.dy, v.dx) * o;
  }

  Path poly(Iterable<Offset> l) => Path()..addPolygon(l.toList(), false);
  Iterable<double> steps(double a, double b, double s) sync* {
    final n = max(1, ((b - a) / s).ceil());
    for (var i = 0; i <= n; i++) {
      yield a + (b - a) * i / n;
    }
  }

  void dashes(double off, double t, Color k) {
    final n = max(1, (len / (t * 7)).round());
    final s = len / n;
    for (var i = 0; i < n; i++) {
      canvas.drawPath(poly([for (final d in steps(s * i + t * .8, s * i + max(t, s - t * 2.4), 4)) side(d, off)]), pen(k, t));
    }
  }

  // un simple toucher : un bouton, une perle
  if (len < 3 && kind != 'boutons' && kind != 'perles') {
    canvas.drawCircle(start, max(1, w * .12), Paint()..color = c);
    return;
  }
  // de quoi tomber juste d'un bout à l'autre
  (int, double) fit(double s) {
    final n = max(1, (len / s).round());
    return (n, len / n);
  }

  switch (kind) {
    case 'piqure':
      dashes(0, w, c);
    case 'surpiqure':
      dashes(-w * 1.9, w, c);
      dashes(w * 1.9, w, c);
    case 'zigzag':
      final (n, s) = fit(w * .55);
      canvas.drawPath(poly([for (var i = 0; i <= n; i++) side(s * i, i.isEven ? -w / 2 : w / 2)]), pen(c, max(.9, w * .15)));
    case 'croix':
      final (n, s) = fit(w * 1.12);
      final h = min(s, w) * .38;
      for (var i = 0; i < n; i++) {
        final d = s * (i + .5);
        canvas.drawLine(side(d - h, h), side(d + h, -h), pen(dark, max(1, w * .2)));
        canvas.drawLine(side(d - h, -h), side(d + h, h), pen(c, max(1, w * .2)));
      }
    case 'zip':
      canvas.drawPath(line, pen(c, w, cap: StrokeCap.butt));
      for (final o in [-w * .46, w * .46]) {
        canvas.drawPath(poly([for (final d in steps(0, len, 4)) side(d, o)]), pen(edge, max(.7, w * .06), cap: StrokeCap.butt));
      }
      const metal = Color(0xFFE9E4DC), shade = Color(0xFF6A6360);
      canvas.drawPath(line, pen(shade.withValues(alpha: .55), w * .36, cap: StrokeCap.butt));
      final (n, s) = fit(w * .17);
      for (var i = 0; i < n; i++) {
        final d = s * (i + .5), o = i.isEven ? -w * .07 : w * .07;
        canvas.drawLine(side(d, o - w * .13), side(d, o + w * .13), pen(metal, s * .62, cap: StrokeCap.butt));
      }
      final (p, v) = at(max(0, len - w * .5));
      canvas.save();
      canvas.translate(p.dx, p.dy);
      canvas.rotate(atan2(v.dy, v.dx));
      final body = RRect.fromRectAndRadius(Rect.fromCenter(center: Offset.zero, width: w * .72, height: w * .62), Radius.circular(w * .16));
      final pull = RRect.fromRectAndRadius(Rect.fromLTWH(w * .1, -w * .13, w * 1.05, w * .26), Radius.circular(w * .12));
      for (final r in [body, pull]) {
        canvas.drawRRect(r, Paint()..color = metal);
        canvas.drawRRect(r, pen(shade, max(.7, w * .06)));
      }
      canvas.drawCircle(Offset(w * .98, 0), w * .055, Paint()..color = shade);
      canvas.restore();
    case 'dentelle':
      final (n, s) = fit(w * .92);
      final t = max(.7, w * .05);
      for (var i = 0; i < n; i++) {
        final shape = Path()
          ..addPolygon([
            side(s * i, 0),
            for (var k = 0; k <= 14; k++) side(s * (i + .5) - cos(pi * k / 14) * s * .5, w * .22 + sin(pi * k / 14) * w * .72),
            side(s * (i + 1), 0),
          ], true);
        canvas.drawPath(shape, Paint()..color = c.withValues(alpha: .86));
        canvas.drawPath(shape, pen(edge, t));
        // une petite fleur ajourée dans chaque feston
        final o = side(s * (i + .5), w * .46);
        for (var k = 0; k < 6; k++) {
          canvas.drawCircle(o + Offset(cos(k * pi / 3), sin(k * pi / 3)) * w * .17, w * .062, pen(edge, t * .9));
        }
        canvas.drawCircle(o, w * .06, Paint()..color = edge);
        // et des picots au bord
        for (final a in [.22, .5, .78]) {
          canvas.drawCircle(side(s * (i + .5) - cos(pi * a) * s * .54, w * .24 + sin(pi * a) * w * .78), w * .055, pen(edge, t * .8));
        }
      }
      canvas.drawPath(poly([for (final d in steps(0, len, 4)) side(d, w * .07)]), pen(c, w * .16, cap: StrokeCap.butt));
      for (final o in [0.0, w * .15]) {
        canvas.drawPath(poly([for (final d in steps(0, len, 4)) side(d, o)]), pen(edge, t, cap: StrokeCap.butt));
      }
    case 'volant':
      final (n, s) = fit(w * .62);
      final t = max(.9, w * .038);
      double hem(double d) => w * (.92 + .1 * sin(2 * pi * d / s - pi / 2));
      final shape = Path()
        ..addPolygon([
          for (final d in steps(0, len, 4)) side(d, 0),
          for (final d in steps(0, len, s / 12)) side(len - d, hem(len - d)),
        ], true);
      canvas.drawPath(shape, Paint()..color = c);
      canvas.save();
      canvas.clipPath(shape);
      for (var i = 0; i <= n; i++) {
        // le creux de chaque pli, puis sa lumière
        final d = s * i;
        canvas.drawPath(Path()..addPolygon([side(d, 0), side(d + s * .22, w * 1.1), side(d - s * .22, w * 1.1)], true), Paint()..color = ink.withValues(alpha: .15));
        canvas.drawPath(Path()..addPolygon([side(d + s * .5, w * .15), side(d + s * .6, w * 1.1), side(d + s * .4, w * 1.1)], true), Paint()..color = const Color(0x55FFFFFF));
      }
      canvas.restore();
      for (var i = 0; i <= n; i++) {
        final d = s * i;
        if (i > 0 && i < n) canvas.drawPath(poly([side(d, w * .04), side(d + s * .03, w * .4), side(d - s * .02, w * (i.isEven ? .74 : .6))]), pen(dark, t * .8));
        if (i < n) canvas.drawPath(poly([side(d + s * .45, w * .03), side(d + s * .47, w * .26)]), pen(dark, t * .7));
      }
      canvas.drawPath(shape, pen(dark, t));
    case 'frange':
      final (n, s) = fit(max(1.6, w * .11));
      for (var i = 0; i <= n; i++) {
        final l = w * (.9 + .1 * sin(i * 2.4)), b = s * .7 * sin(i * 1.7);
        canvas.drawPath(poly([side(s * i, 0), side(s * i + b * .4, l * .5), side(s * i + b, l)]), pen(i % 3 == 0 ? dark : c, s * .62));
      }
      canvas.drawPath(line, pen(c, w * .16, cap: StrokeCap.butt));
      dashes(0, max(.7, w * .045), dark);
    case 'croquet':
      final (n, s) = fit(w * .95);
      final wave = poly([for (final d in steps(0, len, s / 14)) side(d, w * .32 * sin(2 * pi * d / s))]);
      if (n > 0) {
        canvas.drawPath(wave, pen(dark, w * .46));
        canvas.drawPath(wave, pen(c, w * .46 - max(1, w * .1)));
      }
    case 'perles':
      final (n, s) = fit(w * 1.06);
      for (var i = 0; i <= (len < 3 ? 0 : n); i++) {
        final (o, _) = at(s * i);
        canvas.drawCircle(o, w / 2, Paint()..color = c);
        canvas.drawCircle(o + Offset(w * .1, w * .12), w * .3, Paint()..color = edge.withValues(alpha: .35));
        canvas.drawCircle(o - Offset(w * .13, w * .15), w * .14, Paint()..color = const Color(0xEEFFFFFF));
        canvas.drawCircle(o, w / 2, pen(edge, max(.6, w * .07)));
      }
    case 'boutons':
      final (n, s) = fit(w * 2.6);
      for (var i = 0; i <= (len < w ? 0 : n); i++) {
        final (o, v) = at(s * i);
        canvas.drawCircle(o + Offset(w * .03, w * .06), w * .5, Paint()..color = ink.withValues(alpha: .22));
        canvas.drawCircle(o, w * .48, Paint()..color = c);
        canvas.drawCircle(o, w * .48, pen(dark, max(.8, w * .05)));
        canvas.drawCircle(o, w * .34, pen(light, max(.7, w * .045)));
        canvas.save();
        canvas.translate(o.dx, o.dy);
        canvas.rotate(atan2(v.dy, v.dx));
        for (final h in const [Offset(-1, -1), Offset(1, -1), Offset(-1, 1), Offset(1, 1)]) {
          canvas.drawCircle(h * w * .115, w * .055, Paint()..color = dark);
        }
        canvas.restore();
      }
  }
}

/// Un échantillon, pour le choisir.
class SeamPainter extends CustomPainter {
  final String kind;
  final double w;
  final Color color;
  SeamPainter(this.kind, this.w, this.color);
  @override
  void paint(Canvas canvas, Size size) {
    final hang = const {'dentelle', 'volant', 'frange'}.contains(kind);
    final y = hang ? (size.height - w) / 2 : size.height / 2;
    final p = Path()
      ..moveTo(6, y)
      ..lineTo(size.width - (kind == 'zip' ? 14 : 6), y);
    drawSeam(canvas, kind, p, Offset(6, y), w, color);
  }

  @override
  bool shouldRepaint(SeamPainter o) => o.kind != kind || o.w != w || o.color != color;
}

/// Un trait de couture, dessiné une fois puis rejoué.
ui.Picture seamPicture(String kind, Path line, Offset start, double w, Color c) {
  final rec = ui.PictureRecorder();
  drawSeam(Canvas(rec), kind, line, start, w, c);
  return rec.endRecording();
}
