import 'package:flutter/material.dart';

import 'theme.dart';

/// Les silhouettes à poser sous la page pour dessiner dessus : (clé, nom, groupe).
const silhouettes = [
  ('face', 'Face', 'Femme'), ('dos', 'Dos', 'Femme'), ('profil', 'Profil', 'Femme'), ('buste', 'Buste', 'Femme'), //
  ('h-face', 'Face', 'Homme'), ('h-dos', 'Dos', 'Homme'), ('h-profil', 'Profil', 'Homme'), ('h-buste', 'Buste', 'Homme'), //
  ('micky', 'Micky', 'Autres'),
];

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

/// Un morceau de silhouette : corps (d'un seul tenant), forme, cheveux, trait fin ou repère en pointillé.
enum _K { body, shape, hair, line, guide }

class _Part {
  final _K k;
  final Path p;
  final bool head; // la tête garde ses proportions quand on élargit le corps
  _Part(this.k, this.p, {this.head = false});
}

final _fh = _o(const [0, 0, 12, 3, 19, 13, 20, 28, 17, 42, 10, 54, 4, 60, 0, 61, -4, 60, -10, 54, -17, 42, -20, 28, -19, 13, -12, 3]);
final _fta = _o(const [0, 44, 9, 46, 9, 60, 10, 69, 15, 77, 26, 83, 37, 88, 43, 94, 41, 106, 36.5, 117, 38, 127, 36.5, 138, 32, 150, 27.5, 166, 25.5, 183, 28, 199, 34, 216, 39.5, 235, 41.5, 254, 41, 275, 38, 305, 33.5, 338, 29, 362, 27.5, 378, 28.5, 394, 29.5, 414, 27, 440, 21, 474, 17, 500, 17.5, 514, 19, 529, 16.5, 543, 11.5, 546, 8, 538, 9, 519, 10, 500, 9.5, 476, 7.5, 448, 6.5, 422, 8.5, 396, 8.5, 376, 6.5, 345, 4, 310, 1.8, 276, -1.8, 276, -4, 310, -6.5, 345, -8.5, 376, -8.5, 396, -6.5, 422, -7.5, 448, -9.5, 476, -10, 500, -9, 519, -8, 538, -11.5, 546, -16.5, 543, -19, 529, -17.5, 514, -17, 500, -21, 474, -27, 440, -29.5, 414, -28.5, 394, -27.5, 378, -29, 362, -33.5, 338, -38, 305, -41, 275, -41.5, 254, -39.5, 235, -34, 216, -28, 199, -25.5, 183, -27.5, 166, -32, 150, -36.5, 138, -38, 127, -36.5, 117, -41, 106, -43, 94, -37, 88, -26, 83, -15, 77, -10, 69, -9, 60, -9, 46]);
final _fa = _o(const [24, 98, 31, 87.5, 39, 89, 46, 95, 50, 108, 52, 126, 54, 148, 57, 168, 62, 190, 68, 214, 73, 238, 78, 252, 81, 266, 80, 282, 76, 295, 72.5, 297, 71.5, 286, 70, 281, 67, 281, 65.5, 270, 66, 256, 65, 243, 59, 218, 53, 194, 47.5, 170, 43.5, 148, 39, 126]);
final _fhair = _o(const [0, -5, 12, -3, 20.5, 6, 22.5, 20, 21, 33, 18.5, 37, 18.5, 26, 15, 16, 8, 9, 0, 5, -8, 9, -15, 16, -18.5, 26, -18.5, 37, -21, 33, -22.5, 20, -20.5, 6, -12, -3]);
final _fbun = _o(const [0, -23, 9, -21, 14, -13, 11, -4, 0, -1, -11, -4, -14, -13, -9, -21]);
final _fhairb = _o(const [0, -5, 12, -3, 21, 6, 23, 22, 20, 38, 14, 50, 6, 56, 0, 57, -6, 56, -14, 50, -20, 38, -23, 22, -21, 6, -12, -3]);
final _fbunb = _o(const [0, 14, 9, 16, 13, 25, 9, 34, 0, 37, -9, 34, -13, 25, -9, 16]);
final _coll = _o(const [7, 81, 17, 84.5, 30, 87]);
final _bust = _o(const [35.5, 132, 31, 139.5, 23.5, 142, 15.5, 139.5]);
final _mh = _o(const [0, 0, 13, 2, 21, 12, 22, 28, 20, 42, 14, 55, 6, 62, 0, 63, -6, 62, -14, 55, -20, 42, -22, 28, -21, 12, -13, 2]);
final _mta = _o(const [0, 42, 13, 44, 13, 60, 15, 68, 24, 75, 40, 81, 53, 87, 59, 96, 55, 112, 49.5, 128, 49.5, 146, 46, 168, 41.5, 194, 39.5, 214, 41, 232, 43, 254, 43.5, 282, 42, 322, 37.5, 360, 34.5, 384, 35.5, 406, 37, 430, 33, 460, 27, 488, 24, 506, 25, 520, 30, 535, 28.5, 545, 16, 547, 12, 537, 12, 520, 12, 500, 11, 478, 9, 446, 9, 420, 12, 396, 11, 376, 9, 346, 5.5, 312, 1.8, 282, -1.8, 282, -5.5, 312, -9, 346, -11, 376, -12, 396, -9, 420, -9, 446, -11, 478, -12, 500, -12, 520, -12, 537, -16, 547, -28.5, 545, -30, 535, -25, 520, -24, 506, -27, 488, -33, 460, -37, 430, -35.5, 406, -34.5, 384, -37.5, 360, -42, 322, -43.5, 282, -43, 254, -41, 232, -39.5, 214, -41.5, 194, -46, 168, -49.5, 146, -49.5, 128, -55, 112, -59, 96, -53, 87, -40, 81, -24, 75, -15, 68, -13, 60, -13, 44]);
final _ma = _o(const [36, 104, 44, 86, 53, 87.5, 63, 95, 70, 112, 73, 136, 77, 162, 82, 188, 86.5, 214, 89, 236, 94, 250, 97, 266, 95.5, 284, 91, 298, 87, 299, 86, 288, 84, 283, 80.5, 283, 78, 271, 78, 256, 76.5, 240, 70, 210, 63, 185, 57.5, 160, 53.5, 138, 49, 116]);
final _mhair = _o(const [0, -7, 14, -5, 23, 5, 24.5, 20, 23, 30, 20.5, 30, 20, 20, 14, 13, 5, 12, 0, 11, -5, 12, -14, 13, -20, 20, -20.5, 30, -23, 30, -24.5, 20, -23, 5, -14, -5]);
final _mhairb = _o(const [0, -7, 14, -5, 23, 5, 24, 24, 21, 42, 13, 50, 0, 52, -13, 50, -21, 42, -24, 24, -23, 5, -14, -5]);
final _mcoll = _o(const [10, 79, 24, 82, 42, 84]);
final _pec = _o(const [46, 132, 38, 139.5, 25, 140.5, 13, 137]);
final _fph = _o(const [0, -1, 11, 1, 17, 9, 18.5, 19, 19, 25, 23, 32.5, 20, 36, 20.5, 40, 19, 43.5, 19.5, 48, 17, 55, 11, 58.5, 4, 55, -4, 57, -16, 46, -21, 27, -14, 7]);
final _fphair = _o(const [-1, -5, 10, -4, 17.5, 5, 17, 13, 9, 18, 6, 28, 2, 36, -5, 43, -9, 56, -17, 49, -24, 33, -23, 12, -13, 0]);
final _fpbun = _o(const [-17, 2, -23, -6, -33, -4, -38, 6, -34, 16, -23, 16]);
final _fps = _o(const [-7, 46, 7, 50, 6, 62, 8, 74, 13, 88, 19, 103, 25, 116, 28.5, 128, 26.5, 138, 20, 146, 16, 159, 13, 182, 14.5, 204, 17, 227, 15, 250, 15.5, 285, 14.5, 325, 11.5, 358, 12, 376, 9, 402, 6, 436, 2.5, 474, 2.5, 500, 8, 513, 17, 527, 22, 540, 14, 545, 4, 536, -5, 522, -8, 505, -7, 486, -11, 455, -17, 420, -15.5, 394, -10.5, 372, -14, 330, -21, 292, -30, 267, -33, 246, -28, 223, -17, 198, -12, 180, -14, 158, -19, 132, -19.5, 108, -15, 89, -10, 75, -11, 58]);
final _fpa = _o(const [-3, 90, 5, 98, 7, 116, 5, 142, 4.5, 164, 8, 190, 12, 216, 14.5, 236, 17, 252, 16.5, 270, 12.5, 284, 9, 285, 8, 275, 3.5, 272, 1.5, 258, 4, 240, -1.5, 214, -7, 188, -9.5, 162, -12, 134, -13, 108, -10, 94]);
final _mph = _o(const [0, -1, 13, 2, 20, 13, 21.5, 25, 28, 36, 24, 40, 24, 46, 22, 50, 22, 59, 14, 64, 4, 60, -6, 64, -20, 48, -24, 27, -16, 7]);
final _mphair = _o(const [-2, -7, 12, -5, 21, 6, 20, 15, 10, 17, 6, 26, 3, 34, 0, 30, -4, 38, -8, 54, -18, 52, -25, 36, -26, 16, -16, 0]);
final _mps = _o(const [-9, 50, 10, 52, 10, 64, 14, 78, 22, 96, 28, 118, 27.5, 138, 22, 164, 18.5, 194, 18.5, 216, 18.5, 240, 17.5, 270, 20, 310, 19, 350, 15.5, 380, 15.5, 396, 11, 426, 8, 464, 6, 500, 14, 521, 29, 534, 33, 544, 18, 547, -4, 547, -13, 542, -12, 523, -8, 502, -12, 472, -20, 436, -18, 406, -12.5, 384, -16, 342, -23, 296, -30, 265, -28, 240, -19.5, 214, -16.5, 192, -21, 162, -28, 130, -27, 102, -19, 83, -13, 70, -14, 56]);
final _mpa = _o(const [-4, 86, 9, 95, 12.5, 119, 10, 145, 10, 169, 13.5, 196, 17.5, 222, 19, 238, 22, 252, 21, 270, 16, 285, 11.5, 286, 10, 275, 5, 271, 3, 256, 5, 240, -2, 216, -10, 188, -13, 162, -18, 133, -18, 106, -13, 91]);

final Map<String, List<_Part>> _figures = {
  'face': [
    _Part(_K.body, splineOf(_fa)),
    _Part(_K.body, splineOf(_fa.map(_m).toList())),
    _Part(_K.body, splineOf(_fta)),
    _Part(_K.hair, splineOf(_fbun), head: true),
    _Part(_K.shape, splineOf(_fh), head: true),
    _Part(_K.hair, splineOf(_fhair), head: true),
    _Part(_K.line, splineOf(_coll, closed: false)),
    _Part(_K.line, splineOf(_coll.map(_m).toList(), closed: false)),
    _Part(_K.line, splineOf(_bust, closed: false)),
    _Part(_K.line, splineOf(_bust.map(_m).toList(), closed: false)),
    _Part(_K.guide, splineOf(_o(const [0, 84, 0, 170, 0, 266]), closed: false)),
    _Part(_K.guide, splineOf(_o(const [-25.5, 183, 0, 188, 25.5, 183]), closed: false)),
  ],
  'dos': [
    _Part(_K.body, splineOf(_fa)),
    _Part(_K.body, splineOf(_fa.map(_m).toList())),
    _Part(_K.body, splineOf(_fta)),
    _Part(_K.hair, splineOf(_fhairb), head: true),
    _Part(_K.hair, splineOf(_fbunb), head: true),
    _Part(_K.guide, splineOf(_o(const [0, 64, 0, 160, 0, 262]), closed: false)),
    _Part(_K.guide, splineOf(_o(const [-25.5, 183, 0, 188, 25.5, 183]), closed: false)),
  ],
  'profil': [
    _Part(_K.shape, splineOf(_fps)),
    _Part(_K.shape, splineOf(_fpa)),
    _Part(_K.hair, splineOf(_fpbun), head: true),
    _Part(_K.shape, splineOf(_fph), head: true),
    _Part(_K.hair, splineOf(_fphair), head: true),
  ],
  'h-face': [
    _Part(_K.body, splineOf(_ma)),
    _Part(_K.body, splineOf(_ma.map(_m).toList())),
    _Part(_K.body, splineOf(_mta)),
    _Part(_K.shape, splineOf(_mh), head: true),
    _Part(_K.hair, splineOf(_mhair), head: true),
    _Part(_K.line, splineOf(_mcoll, closed: false)),
    _Part(_K.line, splineOf(_mcoll.map(_m).toList(), closed: false)),
    _Part(_K.line, splineOf(_pec, closed: false)),
    _Part(_K.line, splineOf(_pec.map(_m).toList(), closed: false)),
    _Part(_K.guide, splineOf(_o(const [0, 82, 0, 180, 0, 272]), closed: false)),
    _Part(_K.guide, splineOf(_o(const [-39.5, 212, 0, 217, 39.5, 212]), closed: false)),
  ],
  'h-dos': [
    _Part(_K.body, splineOf(_ma)),
    _Part(_K.body, splineOf(_ma.map(_m).toList())),
    _Part(_K.body, splineOf(_mta)),
    _Part(_K.hair, splineOf(_mhairb), head: true),
    _Part(_K.guide, splineOf(_o(const [0, 58, 0, 160, 0, 264]), closed: false)),
    _Part(_K.guide, splineOf(_o(const [-39.5, 212, 0, 217, 39.5, 212]), closed: false)),
  ],
  'h-profil': [
    _Part(_K.shape, splineOf(_mps)),
    _Part(_K.shape, splineOf(_mpa)),
    _Part(_K.shape, splineOf(_mph), head: true),
    _Part(_K.hair, splineOf(_mphair), head: true),
  ],
};

final Path _catBody = splineOf(_o(const [-14, -52, -26, -30, -32, 0, -34, 30, -22, 42, 10, 42, 34, 40, 36, 14, 26, -14, 16, -34, 12, -52]));
final Path _catHead = splineOf(_o(const [-26, -58, -27, -76, -25, -98, -12, -86, 0, -88, 10, -86, 23, -98, 25, -76, 24, -58, 10, -46, -12, -46]));
final Path _catTail = splineOf(_o(const [30, 36, 56, 36, 66, 16, 56, 0]), closed: false);

/// Le cadre d'une silhouette, dans ses propres unités.
Rect silhouetteBox(String k) => switch (k) {
      'profil' || 'h-profil' => const Rect.fromLTRB(-44, -24, 38, 556),
      'buste' => const Rect.fromLTRB(-92, -24, 92, 238),
      'h-buste' => const Rect.fromLTRB(-100, -24, 100, 238),
      'micky' => const Rect.fromLTRB(-38, -102, 70, 46),
      _ => const Rect.fromLTRB(-100, -24, 100, 556),
    };

/// [wide] élargit le corps sans déformer la tête.
void drawSilhouette(Canvas canvas, String k, Color fill, Color line, double width, {double wide = 1}) {
  Paint pen(Color c, double w) => Paint()
    ..color = c
    ..style = PaintingStyle.stroke
    ..strokeWidth = w
    ..strokeJoin = StrokeJoin.round
    ..strokeCap = StrokeCap.round;
  final f = Paint()..color = fill, l = pen(line, width);
  if (k == 'micky') {
    canvas.scale(wide, 1);
    canvas.drawPath(_catTail, pen(line, 7 + width));
    canvas.drawPath(_catTail, pen(Color.alphaBlend(fill, const Color(0xFFFFFFFF)), 7 - width));
    for (final p in [_catBody, _catHead]) {
      canvas.drawPath(p, f);
      canvas.drawPath(p, l);
    }
    return;
  }
  final bust = k.endsWith('buste');
  final parts = _figures[bust ? (k == 'buste' ? 'face' : 'h-face') : k] ?? _figures['face']!;
  final stretch = Matrix4.diagonal3Values(wide, 1, 1).storage;
  Path at(_Part p) => p.head || wide == 1 ? p.p : p.p.transform(stretch);
  canvas.save();
  if (bust) {
    final b = silhouetteBox(k);
    canvas.clipRect(Rect.fromLTRB(b.left * wide - 2, b.top - 2, b.right * wide + 2, b.bottom));
  }
  // le corps et les bras ne font qu'un : un seul contour autour
  for (final p in parts.where((p) => p.k == _K.body)) {
    canvas.drawPath(at(p), pen(line, width * 2));
  }
  for (final p in parts.where((p) => p.k == _K.body)) {
    canvas.drawPath(at(p), f);
  }
  final hair = Paint()..color = Color.lerp(fill, line, .45)!;
  for (final p in parts) {
    switch (p.k) {
      case _K.body:
        break;
      case _K.shape:
        canvas.drawPath(at(p), f);
        canvas.drawPath(at(p), l);
      case _K.hair:
        canvas.drawPath(at(p), hair);
        canvas.drawPath(at(p), pen(line, width * .8));
      case _K.line:
        canvas.drawPath(at(p), pen(line.withValues(alpha: .7), width * .7));
      case _K.guide:
        final h = pen(line.withValues(alpha: .7), width * .6);
        for (final m in at(p).computeMetrics()) {
          for (var d = 0.0; d < m.length; d += 8) {
            canvas.drawPath(m.extractPath(d, d + 3.5), h);
          }
        }
    }
  }
  canvas.restore();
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
    canvas.scale(k, k);
    canvas.translate(-b.center.dx * wide, -b.center.dy);
    drawSilhouette(canvas, kind, Color.alphaBlend(pal.tint.withValues(alpha: .35), pal.paper), Color.lerp(pal.soft, pal.paper, .3)!, 1.5 / k, wide: wide);
    canvas.restore();
  }

  @override
  bool shouldRepaint(SilhouettePainter o) => o.kind != kind || o.pal != pal || o.at != at || o.height != height || o.wide != wide;
}
