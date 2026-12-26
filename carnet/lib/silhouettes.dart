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
List<Offset> _both(List<Offset> half) => [...half, ...half.reversed.where((o) => o.dx != 0).map(_m)];

/// Un morceau de silhouette : corps (d'un seul tenant), forme, cheveux, trait fin ou repère en pointillé.
enum _K { body, shape, hair, line, guide }

class _Part {
  final _K k;
  final Path p;
  final bool head; // la tête garde ses proportions quand on élargit le corps
  _Part(this.k, this.p, {this.head = false});
}

final _fh = _o(const [0, 0, 12, 3, 19, 13, 20, 28, 17, 42, 10, 54, 4, 60, 0, 61, -4, 60, -10, 54, -17, 42, -20, 28, -19, 13, -12, 3]);
final _fta = _o(const [0, 48, 7, 50, 7.5, 70, 9, 82, 20, 89, 36, 94, 43, 100, 42, 114, 36, 130, 37, 142, 36, 154, 30, 172, 26, 194, 26, 208, 31, 226, 40, 246, 45, 268, 44, 296, 39, 336, 32, 376, 29, 396, 30, 414, 31, 436, 27, 466, 21, 496, 18, 516, 19, 530, 21, 546, 18, 562, 12, 565, 8, 556, 9, 536, 10, 516, 9, 492, 8, 462, 7, 434, 9, 410, 8, 390, 7, 360, 5, 324, 2, 290, -2, 290, -5, 324, -7, 360, -8, 390, -9, 410, -7, 434, -8, 462, -9, 492, -10, 516, -9, 536, -8, 556, -12, 565, -18, 562, -21, 546, -19, 530, -18, 516, -21, 496, -27, 466, -31, 436, -30, 414, -29, 396, -32, 376, -39, 336, -44, 296, -45, 268, -40, 246, -31, 226, -26, 208, -26, 194, -30, 172, -36, 154, -37, 142, -36, 130, -42, 114, -43, 100, -36, 94, -20, 89, -9, 82, -7.5, 70, -7, 50]);
final _fa = _o(const [26, 104, 34, 96, 43, 98, 50, 106, 54, 122, 56, 142, 59, 164, 63, 186, 68, 210, 73, 232, 77, 246, 81, 260, 82, 274, 80, 288, 76, 294, 74, 284, 72, 271, 70, 277, 66, 275, 65, 262, 66, 246, 61, 216, 55, 191, 50, 166, 45, 142, 38, 124]);
final _fhair = _o(const [0, -5, 12, -3, 21, 6, 23, 20, 21.5, 32, 19, 34, 18, 24, 13, 15, 5, 10, 0, 8, -5, 10, -13, 15, -18, 24, -19, 34, -21.5, 32, -23, 20, -21, 6, -12, -3]);
final _fbun = _o(const [0, -22, 8, -20, 12, -13, 9, -5, 0, -3, -9, -5, -12, -13, -8, -20]);
final _fhairb = _o(const [0, -5, 12, -3, 21, 6, 23, 22, 20, 38, 14, 50, 6, 56, 0, 57, -6, 56, -14, 50, -20, 38, -23, 22, -21, 6, -12, -3]);
final _fbunb = _o(const [0, 14, 9, 16, 13, 25, 9, 34, 0, 37, -9, 34, -13, 25, -9, 16]);
final _coll = _o(const [8, 88, 18, 92, 32, 95]);
final _bust = _o(const [33, 146, 25, 154, 14, 154, 6, 146]);
final _mh = _o(const [0, 0, 13, 2, 21, 12, 22, 28, 20, 42, 14, 55, 6, 62, 0, 63, -6, 62, -14, 55, -20, 42, -22, 28, -21, 12, -13, 2]);
final _mta = _o(const [0, 40, 11, 42, 12, 68, 14, 78, 28, 85, 48, 91, 57, 99, 56, 116, 49, 136, 49, 152, 45, 176, 40, 202, 38, 222, 40, 240, 43, 262, 44, 290, 42, 330, 37, 370, 34, 394, 35, 416, 37, 440, 33, 470, 27, 498, 24, 516, 25, 530, 31, 546, 29, 556, 16, 558, 12, 548, 12, 530, 12, 510, 11, 488, 9, 456, 9, 430, 12, 406, 11, 386, 9, 356, 6, 322, 2, 292, -2, 292, -6, 322, -9, 356, -11, 386, -12, 406, -9, 430, -9, 456, -11, 488, -12, 510, -12, 530, -12, 548, -16, 558, -29, 556, -31, 546, -25, 530, -24, 516, -27, 498, -33, 470, -37, 440, -35, 416, -34, 394, -37, 370, -42, 330, -44, 290, -43, 262, -40, 240, -38, 222, -40, 202, -45, 176, -49, 152, -49, 136, -56, 116, -57, 99, -48, 91, -28, 85, -14, 78, -12, 68, -11, 42]);
final _ma = _o(const [36, 102, 45, 92, 57, 95.5, 66, 106, 71, 126, 73, 152, 77, 178, 83, 204, 87, 230, 90, 246, 95, 260, 97, 276, 94, 292, 89, 298, 87, 286, 85, 274, 82, 281, 77, 279, 76, 264, 77, 246, 70, 216, 63, 191, 58, 166, 53, 142, 46, 120]);
final _mhair = _o(const [0, -7, 14, -5, 23, 5, 24.5, 20, 23, 30, 20.5, 30, 20, 20, 14, 13, 5, 12, 0, 11, -5, 12, -14, 13, -20, 20, -20.5, 30, -23, 30, -24.5, 20, -23, 5, -14, -5]);
final _mhairb = _o(const [0, -7, 14, -5, 23, 5, 24, 24, 21, 42, 13, 50, 0, 52, -13, 50, -21, 42, -24, 24, -23, 5, -14, -5]);
final _mcoll = _o(const [10, 87, 24, 91, 42, 95]);
final _pec = _o(const [44, 142, 34, 152, 18, 152, 4, 146]);
final _fph = _o(const [0, -1, 12, 2, 18, 12, 19.5, 23, 25, 33, 21, 37, 21.5, 42, 19, 46, 19, 54, 12, 59, 3, 56, -6, 60, -18, 46, -22, 26, -15, 7]);
final _fphair = _o(const [-2, -5, 11, -3, 18.5, 8, 17, 16, 8, 20, 5, 30, 2, 38, -6, 48, -10, 58, -19, 50, -25, 32, -23, 12, -14, 0]);
final _fpbun = _o(const [-17, 2, -23, -6, -33, -4, -38, 6, -34, 16, -23, 16]);
final _fps = _o(const [-6, 50, 6, 52, 6, 72, 8, 88, 15, 108, 22, 126, 28, 142, 24, 156, 17, 170, 12, 192, 11, 206, 14, 228, 16, 250, 14, 276, 16, 312, 15, 350, 12, 382, 12, 398, 8, 424, 5, 460, 2, 496, 2, 516, 8, 530, 17, 543, 22, 555, 14, 560, 4, 550, -5, 536, -8, 520, -7, 502, -11, 474, -18, 440, -16, 412, -10, 392, -14, 350, -22, 308, -30, 280, -33, 260, -28, 238, -16, 214, -13, 196, -15, 172, -20, 142, -19, 114, -13, 94, -9, 78, -10, 62]);
final _fpa = _o(const [-3, 97, 5, 106, 6, 126, 3, 152, 3, 176, 7, 204, 12, 232, 14, 248, 17, 262, 16, 278, 12, 291, 8, 292, 6, 278, 1, 266, 3, 248, -3, 224, -9, 196, -11, 170, -13, 140, -13, 114, -10, 101]);
final _mph = _o(const [0, -1, 13, 2, 20, 13, 21.5, 25, 28, 36, 24, 40, 24, 46, 22, 50, 22, 59, 14, 64, 4, 60, -6, 64, -20, 48, -24, 27, -16, 7]);
final _mphair = _o(const [-2, -7, 12, -5, 21, 6, 20, 15, 10, 17, 6, 26, 3, 34, 0, 30, -4, 38, -8, 54, -18, 52, -25, 36, -26, 16, -16, 0]);
final _mps = _o(const [-8, 52, 9, 56, 9, 72, 13, 86, 22, 106, 28, 130, 27, 150, 21, 176, 18, 204, 18, 226, 18, 250, 17, 280, 20, 320, 19, 360, 15, 390, 15, 406, 11, 436, 8, 474, 6, 510, 14, 532, 30, 546, 34, 556, 18, 559, -4, 559, -13, 554, -12, 534, -8, 512, -12, 482, -20, 446, -18, 416, -12, 394, -16, 352, -23, 306, -30, 274, -28, 248, -19, 222, -16, 200, -21, 170, -28, 138, -27, 110, -18, 90, -12, 76, -13, 60]);
final _mpa = _o(const [-4, 94, 9, 104, 12, 128, 9, 154, 9, 178, 13, 206, 17, 232, 18, 248, 22, 262, 21, 280, 16, 295, 11, 296, 9, 282, 3, 270, 5, 248, -2, 226, -10, 198, -13, 172, -18, 142, -18, 114, -13, 99]);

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
    _Part(_K.guide, splineOf(_o(const [0, 96, 0, 190, 0, 280]), closed: false)),
    _Part(_K.guide, splineOf(_o(const [-26, 204, 0, 209, 26, 204]), closed: false)),
  ],
  'dos': [
    _Part(_K.body, splineOf(_fa)),
    _Part(_K.body, splineOf(_fa.map(_m).toList())),
    _Part(_K.body, splineOf(_fta)),
    _Part(_K.hair, splineOf(_fhairb), head: true),
    _Part(_K.hair, splineOf(_fbunb), head: true),
    _Part(_K.guide, splineOf(_o(const [0, 66, 0, 170, 0, 268]), closed: false)),
    _Part(_K.guide, splineOf(_o(const [-26, 204, 0, 209, 26, 204]), closed: false)),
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
    _Part(_K.guide, splineOf(_o(const [0, 92, 0, 190, 0, 284]), closed: false)),
    _Part(_K.guide, splineOf(_o(const [-38, 218, 0, 223, 38, 218]), closed: false)),
  ],
  'h-dos': [
    _Part(_K.body, splineOf(_ma)),
    _Part(_K.body, splineOf(_ma.map(_m).toList())),
    _Part(_K.body, splineOf(_mta)),
    _Part(_K.hair, splineOf(_mhairb), head: true),
    _Part(_K.guide, splineOf(_o(const [0, 62, 0, 170, 0, 274]), closed: false)),
    _Part(_K.guide, splineOf(_o(const [-38, 218, 0, 223, 38, 218]), closed: false)),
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
      'profil' || 'h-profil' => const Rect.fromLTRB(-44, -24, 38, 568),
      'buste' => const Rect.fromLTRB(-92, -24, 92, 238),
      'h-buste' => const Rect.fromLTRB(-100, -24, 100, 238),
      'micky' => const Rect.fromLTRB(-38, -102, 70, 46),
      _ => const Rect.fromLTRB(-100, -24, 100, 568),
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
