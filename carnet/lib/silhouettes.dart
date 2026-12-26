import 'package:flutter/material.dart';

import 'theme.dart';

/// Les silhouettes à poser sous la page pour dessiner dessus.
const silhouettes = [('face', 'Face'), ('dos', 'Dos'), ('profil', 'Profil'), ('buste', 'Buste'), ('micky', 'Micky')];

/// Une courbe douce qui passe par tous les points.
Path splineOf(List<Offset> p, {bool closed = true}) {
  final n = p.length;
  Offset at(int i) => closed ? p[(i + n) % n] : p[i.clamp(0, n - 1)];
  final path = Path()..moveTo(p[0].dx, p[0].dy);
  for (var i = 0; i < (closed ? n : n - 1); i++) {
    final a = at(i - 1), b = at(i), c = at(i + 1), d = at(i + 2);
    final u = b + (c - a) / 6, v = c - (d - b) / 6;
    path.cubicTo(u.dx, u.dy, v.dx, v.dy, c.dx, c.dy);
  }
  return closed ? (path..close()) : path;
}

List<Offset> _o(List<double> l) => [for (var i = 0; i + 1 < l.length; i += 2) Offset(l[i], l[i + 1])];
Offset _m(Offset o) => Offset(-o.dx, o.dy);
List<Offset> _both(List<Offset> half) => [...half, ...half.reversed.where((o) => o.dx != 0).map(_m)];

final Path _head = splineOf(_both(_o(const [0, 2, 16, 7, 24, 24, 23, 42, 15, 58, 5, 67])));
final Path _trunk = () {
  final half = _o(const [
    10, 62, 11, 80, 26, 90, 49, 97, 47, 120, 46, 126, 47, 146, 41, 172, 39, 196, 48, 226, 57, 258, 55, 290, 44, 340, 36, 385, 36, 425, 27, 470, 25, 500, 30, 520, //
    25, 527, 12, 526, 9, 512, 12, 492, 12, 450, 9, 410, 10, 376, 6, 330, 2, 284,
  ]);
  const top = Offset(0, 64);
  return splineOf([top, ...half, ...half.reversed.map(_m)]);
}();
final List<Offset> _armPts = _o(const [46, 100, 58, 104, 65, 122, 68, 150, 72, 178, 77, 206, 82, 236, 86, 254, 87, 272, 81, 284, 76, 276, 76, 258, 69, 232, 62, 206, 56, 176, 51, 150, 46, 128]);
final Path _armR = splineOf(_armPts), _armL = splineOf(_armPts.map(_m).toList());
final Path _side = splineOf(_o(const [
  2, 2, 20, 8, 24, 26, 30, 38, 23, 44, 21, 58, 8, 66, 9, 80, 18, 96, 30, 132, 24, 160, 18, 194, 20, 226, 20, 262, 18, 320, 16, 380, 12, 440, 10, 498, 30, 518, 28, 527, //
  -10, 527, -12, 506, -16, 450, -20, 410, -12, 370, -24, 310, -34, 262, -28, 226, -14, 190, -20, 150, -20, 110, -10, 84, -10, 68, -22, 50, -24, 22,
]));
final Path _catBody = splineOf(_o(const [-14, -52, -26, -30, -32, 0, -34, 30, -22, 42, 10, 42, 34, 40, 36, 14, 26, -14, 16, -34, 12, -52]));
final Path _catHead = splineOf(_o(const [-26, -58, -27, -76, -25, -98, -12, -86, 0, -88, 10, -86, 23, -98, 25, -76, 24, -58, 10, -46, -12, -46]));
final Path _catTail = splineOf(_o(const [30, 36, 56, 36, 66, 16, 56, 0]), closed: false);

/// Le cadre d'une silhouette, dans ses propres unités.
Rect silhouetteBox(String k) => switch (k) {
      'profil' => const Rect.fromLTRB(-36, 0, 34, 530),
      'buste' => const Rect.fromLTRB(-90, 0, 90, 212),
      'micky' => const Rect.fromLTRB(-38, -102, 70, 46),
      _ => const Rect.fromLTRB(-90, 0, 90, 530),
    };

void drawSilhouette(Canvas canvas, String k, Color fill, Color line, double width) {
  final f = Paint()..color = fill;
  final l = Paint()
    ..color = line
    ..style = PaintingStyle.stroke
    ..strokeWidth = width
    ..strokeJoin = StrokeJoin.round
    ..strokeCap = StrokeCap.round;
  void shape(Path p) {
    canvas.drawPath(p, f);
    canvas.drawPath(p, l);
  }

  void help(Path p) {
    final h = Paint()
      ..color = line.withValues(alpha: .8)
      ..style = PaintingStyle.stroke
      ..strokeWidth = width * .6;
    for (final m in p.computeMetrics()) {
      for (var d = 0.0; d < m.length; d += 8) {
        canvas.drawPath(m.extractPath(d, d + 3.5), h);
      }
    }
  }

  switch (k) {
    case 'profil':
      shape(_side);
    case 'micky':
      canvas.drawPath(_catTail, Paint()
        ..color = line
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = 7 + width);
      canvas.drawPath(_catTail, Paint()
        ..color = Color.alphaBlend(fill, const Color(0xFFFFFFFF))
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = 7 - width);
      shape(_catBody);
      shape(_catHead);
    default:
      if (k == 'buste') {
        canvas.save();
        canvas.clipRect(silhouetteBox('buste').inflate(2));
      }
      shape(_armL);
      shape(_armR);
      shape(_trunk);
      if (k == 'dos') {
        canvas.drawPath(_head, Paint()..color = line);
      } else {
        shape(_head);
      }
      help(Path()
        ..moveTo(0, 72)
        ..lineTo(0, 280)
        ..moveTo(-38, 194)
        ..quadraticBezierTo(0, 200, 38, 194));
      if (k != 'dos') {
        help(Path()
          ..moveTo(-44, 143)
          ..quadraticBezierTo(0, 154, 44, 143));
      }
      if (k == 'buste') canvas.restore();
  }
}

/// Une silhouette posée à un endroit de la page ([at] = son milieu), ou en vignette si [at] est absent.
class SilhouettePainter extends CustomPainter {
  final String kind;
  final Pal pal;
  final Offset? at;
  final double height, wide;
  SilhouettePainter(this.kind, this.pal, {this.at, this.height = 0, this.wide = 1});

  @override
  void paint(Canvas canvas, Size size) {
    final b = silhouetteBox(kind);
    final h = at == null ? size.height : height;
    final k = at == null ? (size.height / b.height < size.width / b.width ? size.height / b.height : size.width / b.width) : h / b.height;
    final c = at ?? size.center(Offset.zero);
    canvas.save();
    canvas.translate(c.dx, c.dy);
    canvas.scale(k * wide, k);
    canvas.translate(-b.center.dx, -b.center.dy);
    drawSilhouette(canvas, kind, Color.alphaBlend(pal.tint.withValues(alpha: .35), pal.paper), Color.lerp(pal.soft, pal.paper, .3)!, 1.5 / k);
    canvas.restore();
  }

  @override
  bool shouldRepaint(SilhouettePainter o) => o.kind != kind || o.pal != pal || o.at != at || o.height != height || o.wide != wide;
}
