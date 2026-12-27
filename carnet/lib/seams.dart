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

/// La forme d'une finition qui pend : le haut suit le trait, le bas tombe bien droit, même si le trait tremble.
class Hang {
  final double len, drop;
  late final double flare;
  late final Offset down, along; // vers la droite du trait, et dans le sens du trait
  late final List<Offset> _top, _dir;
  Hang._(ui.PathMetric m, this.drop, double fl) : len = m.length {
    final n = (len / 3).round().clamp(2, 400);
    _top = [for (var i = 0; i <= n; i++) m.getTangentForOffset(len * i / n)!.position];
    final closed = len > 60 && (_top.first - _top.last).distance < 8;
    flare = closed ? 0 : fl;
    final h = drop.abs();
    final int r = min(max(1, n ~/ 4), max(1, (max(6, h * .35) / len * n).round()));
    Offset p(int i) => closed ? _top[(i % n + n) % n] : _top[i.clamp(0, n)];
    final normal = <Offset>[];
    var mean = Offset.zero;
    for (var i = 0; i <= n; i++) {
      final v = p(i + r) - p(i - r);
      final l = v.distance;
      final o = l < .01 ? (normal.isEmpty ? const Offset(0, 1) : normal.last) : Offset(-v.dy, v.dx) / l;
      normal.add(o);
      mean += o / (n + 1.0);
    }
    final ml = mean.distance;
    down = ml > .05 ? mean / ml : normal[n ~/ 2];
    along = Offset(down.dy, -down.dx);
    // plus la pièce est haute, plus elle tombe d'un seul mouvement au lieu de suivre chaque courbe
    final k = closed ? 0.0 : (h / (len * .6)).clamp(0.0, 1.0) * ((ml - .3) / .5).clamp(0.0, 1.0);
    _dir = [
      for (final o in normal)
        () {
          final v = Offset.lerp(o, down, k)!;
          return v / max(.01, v.distance) * drop;
        }(),
    ];
  }

  static Hang? of(Path line, double drop, double flare) {
    final m = line.computeMetrics().firstOrNull;
    return m == null || m.length < 3 ? null : Hang._(m, drop, flare);
  }

  /// Le point à la distance [d] le long du trait ; [f] = 0 en haut, 1 au bord du bas.
  Offset at(double d, double f) {
    final n = _top.length - 1;
    final u = (d / len).clamp(0.0, 1.0) * n;
    final i = min(u.floor(), n - 1), t = u - i;
    return Offset.lerp(_top[i], _top[i + 1], t)! + Offset.lerp(_dir[i], _dir[i + 1], t)! * f + along * (flare * (2 * u / n - 1) * f);
  }

  /// Le côté où une finition pend d'elle-même : vers le bas, vers l'extérieur d'un rond ou de la page.
  static double side(List<Offset> l) {
    if (l.length < 3) return 1;
    var area = 0.0, len = 0.0, x = 0.0;
    for (var i = 0; i < l.length; i++) {
      final a = l[i], b = l[(i + 1) % l.length];
      area += a.dx * b.dy - b.dx * a.dy;
      if (i + 1 < l.length) len += (b - a).distance;
      x += a.dx / l.length;
    }
    final v = l.last - l.first;
    if (len > 60 && v.distance < len * .12) return area > 0 ? -1 : 1;
    if (v.dx.abs() > v.distance * .3) return v.dx > 0 ? 1 : -1;
    return (v.dy > 0) == (x > 300) ? -1 : 1;
  }
}

/// Dessine une finition le long de [line]. Le côté qui pend (dentelle, volant, franges) est à droite du geste.
void drawSeam(Canvas canvas, String kind, Path line, Offset start, double w, Color c, {double drop = 0, double flare = 0}) {
  if (drop != 0) w = drop.abs();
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

  final hang = const {'dentelle', 'volant', 'frange'}.contains(kind) ? Hang.of(line, drop == 0 ? w : drop, flare) : null;

  /// Le point à la distance [d] le long du trait, décalé de [o] sur le côté.
  Offset side(double d, double o) {
    if (hang != null) return hang.at(d, o / w);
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
      final teeth = Path();
      for (var i = 0; i < n; i++) {
        final d = s * (i + .5), o = i.isEven ? -w * .07 : w * .07;
        teeth.addPolygon([side(d, o - w * .13), side(d, o + w * .13)], false);
      }
      canvas.drawPath(teeth, pen(metal, s * .62, cap: StrokeCap.butt));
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
      // une grande dentelle garde de petits festons, avec des rangs de fleurs au-dessus
      final q = w <= 22 ? w : 22 + (w - 22) * .12, o0 = w - q;
      final (n, s) = fit(q * .92);
      final t = max(.7, min(1.6, q * .05));
      final body = Path(), rings = Path(), hearts = Path();
      if (o0 > 0) body.addPolygon([for (final d in steps(0, len, 4)) side(d, 0), for (final d in steps(0, len, 4)) side(len - d, o0 + q * .1)], true);
      final edges = Path();
      void flower(double d, double y, double k) {
        final o = side(d, y);
        for (var i = 0; i < 6; i++) {
          rings.addOval(Rect.fromCircle(center: o + Offset(cos(i * pi / 3), sin(i * pi / 3)) * q * .17 * k, radius: q * .062 * k));
        }
        hearts.addOval(Rect.fromCircle(center: o, radius: q * .06 * k));
      }

      for (var i = 0; i < n; i++) {
        final arc = [for (var k = 0; k <= 14; k++) side(s * (i + .5) - cos(pi * k / 14) * s * .5, o0 + q * .22 + sin(pi * k / 14) * q * .72)];
        body.addPolygon([side(s * (i + 1), o0), ...arc.reversed, side(s * i, o0)], true); // dans le même sens que le reste : aucun jour entre les deux
        edges.addPolygon([side(s * i, o0), ...arc, side(s * (i + 1), o0)], false);
        flower(s * (i + .5), o0 + q * .46, 1);
        for (final a in [.22, .5, .78]) {
          rings.addOval(Rect.fromCircle(center: side(s * (i + .5) - cos(pi * a) * s * .54, o0 + q * .24 + sin(pi * a) * q * .78), radius: q * .055));
        }
      }
      final rows = o0 <= q * .5 ? 0 : max(1, (o0 / (q * .8)).round());
      for (var r = 0; r < rows; r++) {
        for (var i = 0; i < (r.isEven ? n : n - 1); i++) {
          flower(s * (i + (r.isEven ? .5 : 1)), q * .2 + (o0 - q * .1) * (r + .5) / rows, r.isEven ? 1 : .8);
        }
      }
      canvas.drawPath(body, Paint()..color = c.withValues(alpha: .86));
      canvas.drawPath(edges, pen(edge, t));
      canvas.drawPath(rings, pen(edge, t * .85));
      canvas.drawPath(hearts, Paint()..color = edge);
      if (o0 > 0) {
        for (final d in [0.0, len]) {
          canvas.drawPath(poly([side(d, 0), side(d, o0 + q * .2)]), pen(edge, t));
        }
      }
      canvas.drawPath(poly([for (final d in steps(0, len, 4)) side(d, q * .07)]), pen(c, q * .16, cap: StrokeCap.butt));
      for (final o in [0.0, q * .15]) {
        canvas.drawPath(poly([for (final d in steps(0, len, 4)) side(d, o)]), pen(edge, t, cap: StrokeCap.butt));
      }
    case 'volant':
      // les plis grandissent moins vite que la hauteur : une jupe garde beaucoup de plis
      final (n, s) = fit(max(4, min(3.6 * sqrt(w), max(16, len / 7))));
      final t = max(.9, min(1.8, w * .038));
      final amp = min(w * .1, s * .17);
      double hem(double d) => w - amp + amp * sin(2 * pi * d / s - pi / 2);
      final shape = Path()
        ..addPolygon([
          for (final d in steps(0, len, 4)) side(d, 0),
          for (final d in steps(0, len, s / 12)) side(len - d, hem(len - d)),
        ], true);
      canvas.drawPath(shape, Paint()..color = c);
      final wide = Path(), shade = Path(), glow = Path(), folds = Path(), gathers = Path();
      final tall = w > 60;
      Path wedge(double d, double from, double half, [double lean = 0]) =>
          Path()..addPolygon([side(d, from), side(d + half + lean, w * 1.1), side(d - half + lean, w * 1.1)], true);
      // un pli souple, de [from] à [to]
      Path fold(double d, double from, double to, double bow) =>
          poly([for (var k = 0; k <= 10; k++) side(d + bow * sin(pi * k / 10), from + (to - from) * k / 10)]);
      for (var i = 0; i <= n; i++) {
        final d = s * i, r = sin(i * 2.7 + 1), q = cos(i * 4.1); // chaque pli un peu différent
        wide.addPath(wedge(d, 0, s * (.26 + .05 * r)), Offset.zero);
        shade.addPath(wedge(d, w * (tall ? .12 + .1 * q.abs() : 0), s * .12, s * .03 * q), Offset.zero);
        if (i < n) glow.addPath(wedge(d + s * (.5 + .06 * r), w * (.15 + .1 * q.abs()), s * (.09 + .03 * r)), Offset.zero);
        if (i > 0 && i < n) {
          // du creux de l'ourlet vers le haut
          folds.addPath(fold(d, w - amp * 2, w * (tall ? .34 + .2 * r : .15), s * .05 * q), Offset.zero);
        }
        if (i < n) {
          for (final (a, l) in [(.45, 1.0), if (tall) (.12, .7), if (tall) (.28, .45), if (tall) (.76, .85)]) {
            final deep = min(w * .26, tall ? 24 + w * .06 : 34) * l * (1 + .3 * q);
            gathers.addPath(fold(d + s * a, min(w * .03, 2), deep, s * .03 * r), Offset.zero);
          }
        }
      }
      canvas.save();
      canvas.clipPath(shape);
      canvas.drawPath(wide, Paint()..color = ink.withValues(alpha: .09));
      canvas.drawPath(shade, Paint()..color = ink.withValues(alpha: .1));
      canvas.drawPath(glow, Paint()..color = const Color(0x4DFFFFFF));
      canvas.restore();
      canvas.drawPath(folds, pen(dark, t * .75));
      canvas.drawPath(gathers, pen(dark, t * .65));
      canvas.drawPath(shape, pen(dark, t));
    case 'frange':
      final (n, s) = fit(max(1.6, min(3.6, w * .11)));
      final light = Path(), deep = Path();
      for (var i = 0; i <= n; i++) {
        final l = w * (.9 + .1 * sin(i * 2.4)), b = s * .7 * sin(i * 1.7);
        (i % 3 == 0 ? deep : light).addPolygon([side(s * i, 0), side(s * i + b * .4, l * .5), side(s * i + b, l)], false);
      }
      canvas.drawPath(light, pen(c, s * .62));
      canvas.drawPath(deep, pen(dark, s * .62));
      canvas.drawPath(line, pen(c, min(7, w * .16), cap: StrokeCap.butt));
      final k = max(.7, min(1.6, w * .045));
      final sew = Path();
      final m2 = max(1, (len / (k * 7)).round());
      for (var i = 0; i < m2; i++) {
        final a = len / m2 * i;
        sew.addPolygon([side(a + k, 0), side(a + len / m2 - k * 2, 0)], false);
      }
      canvas.drawPath(sew, pen(dark, k));
    case 'croquet':
      final (n, s) = fit(w * .95);
      final wave = poly([for (final d in steps(0, len, s / 14)) side(d, w * .32 * sin(2 * pi * d / s))]);
      if (n > 0) {
        canvas.drawPath(wave, pen(dark, w * .46));
        canvas.drawPath(wave, pen(c, w * .46 - max(1, w * .1)));
      }
    case 'perles':
      final (n, s) = fit(w * 1.06);
      final balls = Path(), under = Path(), shine = Path();
      for (var i = 0; i <= (len < 3 ? 0 : n); i++) {
        final (o, _) = at(s * i);
        balls.addOval(Rect.fromCircle(center: o, radius: w / 2));
        under.addOval(Rect.fromCircle(center: o + Offset(w * .1, w * .12), radius: w * .3));
        shine.addOval(Rect.fromCircle(center: o - Offset(w * .13, w * .15), radius: w * .14));
      }
      canvas.drawPath(balls, Paint()..color = c);
      canvas.drawPath(under, Paint()..color = edge.withValues(alpha: .35));
      canvas.drawPath(shine, Paint()..color = const Color(0xEEFFFFFF));
      canvas.drawPath(balls, pen(edge, max(.6, w * .07)));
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
ui.Picture seamPicture(String kind, Path line, Offset start, double w, Color c, {double drop = 0, double flare = 0}) {
  final rec = ui.PictureRecorder();
  drawSeam(Canvas(rec), kind, line, start, w, c, drop: drop, flare: flare);
  return rec.endRecording();
}
