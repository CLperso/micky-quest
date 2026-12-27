import 'dart:async';
import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show HapticFeedback, rootBundle;

import 'canvas.dart';
import 'guides.dart';
import 'model.dart';
import 'seams.dart';
import 'store.dart';
import 'theme.dart';
import 'tidy.dart';
import 'tissus.dart';

/// Une pointe de stylo et son comportement.
/// L'épaisseur ne dépend jamais de la vitesse. Elle ne suit la pression que pour le pinceau.
class Nib {
  final String id, name;
  final double width; // épaisseur par défaut
  final double flat; // 1 = pointe ronde ; moins = bec biseauté (petit côté / grand côté)
  final double pressure; // part de la pression dans l'épaisseur (0 = aucune)
  final double alpha;
  final bool multiply; // repasser dessus fonce la couleur
  const Nib(this.id, this.name, {required this.width, this.flat = 1, this.pressure = 0, this.alpha = 1, this.multiply = false});
  bool get beveled => flat < 1;
}

const nibs = [
  Nib('bille', 'Stylo bille', width: 2.6),
  Nib('gel', 'Stylo gel', width: 3.4),
  Nib('stylo', 'Fineliner', width: 1.7),
  Nib('plume', 'Plume', width: 3.4, flat: 0.68),
  Nib('calligraphie', 'Plume large', width: 8, flat: 0.2),
  Nib('feutre', 'Feutre', width: 5, multiply: true),
  Nib('pinceau', 'Pinceau', width: 10, pressure: 0.35, alpha: 0.9, multiply: true),
  Nib('aquarelle', 'Aquarelle', width: 16, alpha: 0.42, multiply: true),
  Nib('crayon', 'Crayon', width: 2.2, alpha: 0.72),
  Nib('surligneur', 'Surligneur', width: 18, alpha: 0.38, multiply: true),
];

/// Ces pinceaux ne posent pas d'encre : ils adoucissent ce qui est déjà là.
const softNibs = [Nib('flou', 'Flou', width: 34), Nib('estompe', 'Estompe', width: 30)];

final _seamNibs = [for (final (id, name, w, _) in seams) Nib(id, name, width: w)];

Nib nibOf(String id) => nibs.followedBy(softNibs).followedBy(_seamNibs).firstWhere((n) => n.id == id, orElse: () => nibs.first);

// ---------------------------------------------------------------- tissus
/// Les photos de tissu, décodées une fois pour servir de motif aux remplissages.
class Tex {
  static Uint8List? Function(String id)? source; // branché sur les images du carnet
  static final rev = ValueNotifier<int>(0); // change quand une image vient d'arriver
  static final Map<String, ui.Image> _img = {};
  static final Set<String> _busy = {};

  /// « t:… » une matière, « m:… » un motif (livrés avec l'appli), sinon une photo du carnet.
  static ui.Image? of(String id) {
    final hit = _img[id];
    if (hit != null || _busy.contains(id)) return hit;
    final asset = id.startsWith('t:') || id.startsWith('m:');
    final b = asset ? null : source?.call(id);
    if (b == null && !asset) return null;
    _busy.add(id);
    () async {
      try {
        final d = b ?? (await rootBundle.load('assets/tissus/${id.startsWith('m:') ? 'm_' : ''}${id.substring(2)}.webp')).buffer.asUint8List();
        final c = await ui.instantiateImageCodec(d);
        _img[id] = (await c.getNextFrame()).image;
        rev.value++;
      } catch (e) {
        debugPrint('Tissu $id : $e');
      }
    }();
    return null;
  }

  static const tile = 110.0; // largeur d'une photo de tissu sur la page, à la taille 1
  static const weave = 200.0; // largeur d'une matière ou d'un motif livré avec l'appli

  static Paint? _shader(String id, double width, TileMode mode) {
    final im = of(id);
    if (im == null) return null;
    final k = width / im.width;
    return Paint()..shader = ui.ImageShader(im, mode, mode, Matrix4.diagonal3Values(k, k, 1).storage, filterQuality: FilterQuality.medium);
  }
}

/// Une zone remplie : couleur unie, ou tissu.
void paintFill(Canvas canvas, Fill f) {
  final path = fillPath(f);
  if (f.tex.isEmpty) {
    canvas.drawPath(path, Paint()..color = Color(f.color));
    return;
  }
  final c = Cloth.of(f.tex);
  final plain = Paint()..color = Color(f.color).withValues(alpha: 1);
  // une photo se répète en miroir, pour qu'on ne voie pas les raccords
  final base = c.base == 'uni'
      ? null
      : c.photo ? Tex._shader(c.base, Tex.tile * f.scale, TileMode.mirror) : Tex._shader('t:${c.base}', Tex.weave * f.scale, TileMode.repeated);
  if (c.plainPhoto) {
    canvas.drawPath(path, base ?? plain);
    return;
  }
  final r = path.getBounds();
  canvas.saveLayer(r, Paint()..color = Color.fromRGBO(0, 0, 0, c.opacity));
  if (c.photo) {
    canvas.drawRect(r, base ?? plain);
    if (c.color != 0) {
      canvas.drawRect(r, Paint()
        ..color = Color(c.color)
        ..blendMode = BlendMode.color);
    }
  } else {
    canvas.drawRect(r, Paint()..color = Color(c.color));
  }
  // le motif a jusqu'à trois encres, une par canal de son image : feuillage, puis fleurs, puis cœurs
  void pattern(double alpha) {
    if (c.pat.isEmpty) return;
    final n = patternInks[c.pat]?.length ?? 1;
    for (final (ch, col) in [(1, c.leaf), (0, c.patColor), (2, c.heart)]) {
      if (ch >= n) continue;
      final p = Tex._shader('m:${c.pat}', Tex.weave * f.scale * c.patScale, TileMode.repeated);
      if (p == null) return;
      final k = Color(col);
      canvas.drawRect(
          r,
          p
            ..colorFilter = ColorFilter.matrix([
              0, 0, 0, 0, k.r * 255, //
              0, 0, 0, 0, k.g * 255,
              0, 0, 0, 0, k.b * 255,
              for (var i = 0; i < 3; i++) i == ch ? alpha : 0.0, 0, 0,
            ]));
    }
  }

  pattern(1);
  if (!c.photo && base != null) {
    // la matière éclaire ou assombrit la couleur ; les trous du tulle restent des trous
    canvas.drawRect(r, base..blendMode = BlendMode.hardLight);
    if (c.holed) canvas.drawRect(r, base..blendMode = BlendMode.dstIn);
    if (c.stitched) pattern(.88);
  }
  canvas.saveLayer(r, Paint()..blendMode = BlendMode.dstIn);
  canvas.drawPath(path, Paint()..color = const Color(0xFF000000));
  canvas.restore();
  canvas.restore();
}

/// Le reflet d'un trait de part et d'autre d'un axe vertical.
Stroke mirrored(Stroke s, double axis) => s.like([
      // une dentelle pend du même côté que son modèle : son reflet se parcourt à l'envers
      for (var k = 0; k < s.pts.length ~/ 3; k++)
        ...() {
          final i = (s.seam && s.drop == 0 ? s.pts.length ~/ 3 - 1 - k : k) * 3;
          return [2 * axis - s.pts[i], s.pts[i + 1], s.pts[i + 2]];
        }(),
    ])
      ..drop = -s.drop
      ..angle = s.soft ? s.angle : (s.angle == 45 && !nibOf(s.tool).beveled ? 45 : 180 - s.angle)
      ..moveClip(-1, 2 * axis, 1, 0);

// ---------------------------------------------------------------- tracé
final _cache = Expando<Path>();

final _rev = Expando<int>(); // combien de fois un trait a été modifié

void invalidateStroke(Stroke s) {
  _cache[s] = null;
  _leads[s] = null;
  _sewn[s] = null;
  _clips[s] = null;
  _rev[s] = (_rev[s] ?? 0) + 1;
}

/// L'encre déjà posée, gardée en image : une page pleine s'affiche alors aussi vite qu'une page vide.
/// Les derniers traits restent dessinés à part ; on les ajoute à l'image par paquets.
class InkCache {
  static const pack = 24;
  ui.Image? image;
  int count = 0;
  List<int> _sig = [];
  int _fills = -1;
  double _ratio = 0;
  bool _dark = false;

  static int _sigOf(Stroke s) => Object.hash(identityHashCode(s), _rev[s] ?? 0, s.color, s.width);

  void clear() {
    image?.dispose();
    image = null;
    count = 0;
    _sig = [];
  }

  /// Met l'image à jour si besoin. Ensuite, il ne reste à dessiner que les traits à partir de [count].
  /// [all] : tout mettre dans l'image, pour pouvoir l'adoucir.
  void update(List<Stroke> strokes, List<Fill> fills, Size size, double ratio, bool dark, {bool all = false, int loose = 0}) {
    final f = Object.hash(Tex.rev.value, Object.hashAll(fills.map((x) => Object.hash(identityHashCode(x), x.color, x.tex, x.scale))));
    var ok = ratio == _ratio && dark == _dark && f == _fills && strokes.length >= count;
    for (var i = 0; ok && i < count; i++) {
      if (_sigOf(strokes[i]) != _sig[i]) ok = false;
    }
    if (!ok) clear();
    _ratio = ratio;
    _dark = dark;
    _fills = f;
    // un flou agit sur tout ce qui est avant lui : jusque-là, tout passe dans l'image
    // les finitions et les traits retenus dans une forme coûtent cher à redessiner : ils y passent aussi, sauf les
    // [loose] derniers, qu'on est en train d'étirer
    final n = strokes.length - loose;
    final upto = all
        ? strokes.length
        : n - count >= pack
            ? n
            : (n <= 0 ? -1 : strokes.lastIndexWhere((s) => s.soft || s.seam || s.clip != null, n - 1)) + 1;
    if (image == null ? upto == 0 && !all : upto <= count) return;
    var im = image;
    final w = (size.width * ratio).ceil(), h = (size.height * ratio).ceil();
    void bake(void Function(Canvas c) draw) {
      final rec = ui.PictureRecorder();
      final c = Canvas(rec);
      if (im != null) c.drawImage(im!, Offset.zero, Paint()..blendMode = BlendMode.src);
      c.scale(ratio);
      draw(c);
      final pic = rec.endRecording();
      final n = pic.toImageSync(w, h);
      pic.dispose();
      im?.dispose();
      im = n;
    }

    void lay(int a, int b) {
      final first = im == null;
      bake((c) {
        if (first) {
          for (final x in fills) {
            paintFill(c, x);
          }
          for (final s in strokes.sublist(a, b)) {
            if (s.hl) paintStroke(c, s, dark: dark);
          }
        }
        for (final s in strokes.sublist(a, b)) {
          if (!first || !s.hl) paintStroke(c, s, dark: dark);
        }
      });
    }

    var a = count;
    for (var i = count; i < upto; i++) {
      if (!strokes[i].soft) continue;
      if (i > a || im == null) lay(a, i);
      final src = im!;
      bake((c) => softenUnder(c, src, strokes[i], ratio));
      a = i + 1;
    }
    if (a < upto || im == null) lay(a, upto);
    image = im;
    _sig = [for (final s in strokes.take(upto)) _sigOf(s)];
    count = upto;
  }
}

/// Adoucit les petits tremblements. Chaque point est pondéré par ses deux voisins (avant et après) :
/// le trait n'a donc aucun retard sur la pointe, et ne rentre pas à l'intérieur des boucles.
List<Offset> _soften(List<Offset> p) => [
      for (var i = 0; i < p.length; i++) i == 0 || i == p.length - 1 ? p[i] : p[i] * 0.6 + (p[i - 1] + p[i + 1]) * 0.2,
    ];

/// La ligne centrale du trait.
List<Offset> centerLine(Stroke s) {
  final n = s.pts.length;
  final pts = <Offset>[Offset(s.pts[0], s.pts[1])];
  for (var i = 3; i + 2 < n; i += 3) {
    final q = Offset(s.pts[i], s.pts[i + 1]);
    if ((q - pts.last).distance >= 0.8) pts.add(q);
  }
  // le trait finit toujours exactement sous la pointe
  final end = Offset(s.pts[n - 3], s.pts[n - 2]);
  if (n >= 6 && pts.last != end) pts.add(end);
  return _soften(pts);
}

Path _smoothLine(List<Offset> pts) {
  final path = Path()..moveTo(pts.first.dx, pts.first.dy);
  for (var i = 1; i < pts.length - 1; i++) {
    final m = (pts[i] + pts[i + 1]) / 2;
    path.quadraticBezierTo(pts[i].dx, pts[i].dy, m.dx, m.dy);
  }
  path.lineTo(pts.last.dx, pts.last.dy);
  return path;
}

/// Dessine la forme d'un trait.
///
/// Pointe ronde : une ligne de même épaisseur partout.
/// Bec biseauté : la même ligne, tracée par une pointe plate tenue à un angle fixe. On la dessine dans
/// un repère tourné et aplati : l'épaisseur ne dépend donc que de la direction, toujours de la même façon.
void drawStrokeShape(Canvas canvas, Stroke s, Paint paint) {
  if (s.pts.length < 3) return;
  final nib = nibOf(s.tool);
  if (nib.pressure > 0) {
    canvas.drawPath(_cache[s] ??= _brush(s, nib), paint);
    return;
  }
  final a = nib.beveled ? -s.angle * pi / 180 : 0.0;
  final k = nib.beveled ? nib.flat : 1.0;
  final ca = cos(a), sa = sin(a);
  final path = _cache[s] ??= () {
    final c = centerLine(s);
    return _smoothLine(nib.beveled ? [for (final o in c) Offset(o.dx * ca + o.dy * sa, (o.dy * ca - o.dx * sa) / k)] : c);
  }();
  canvas.save();
  if (nib.beveled) {
    canvas.rotate(a);
    canvas.scale(1, k);
  }
  final b = path.getBounds();
  if (b.width < 0.3 && b.height < 0.3) {
    canvas.drawCircle(b.center, s.width / 2, paint); // un point
  } else {
    canvas.drawPath(
      path,
      paint
        ..style = PaintingStyle.stroke
        ..strokeWidth = s.width
        ..strokeCap = s.hl ? StrokeCap.butt : StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }
  canvas.restore();
}

/// Le pinceau, seul à suivre la pression : très lissée, pour que le trait gonfle doucement et sans à-coups.
Path _brush(Stroke s, Nib nib) {
  final raw = <Offset>[], rr = <double>[];
  var p = s.pts[2];
  for (var i = 0; i + 2 < s.pts.length; i += 3) {
    p += (s.pts[i + 2] - p) * 0.12;
    final q = Offset(s.pts[i], s.pts[i + 1]);
    if (raw.isNotEmpty && (q - raw.last).distance < 0.8) continue;
    raw.add(q);
    rr.add(s.width * (0.5 - nib.pressure * (0.5 - p)));
  }
  final pts = _soften(raw);
  if (pts.length < 2) return Path()..addOval(Rect.fromCircle(center: pts.first, radius: s.width / 2));
  final left = <Offset>[], right = <Offset>[];
  for (var i = 0; i < pts.length; i++) {
    final d = pts[min(pts.length - 1, i + 1)] - pts[max(0, i - 1)];
    final u = d.distance == 0 ? const Offset(1, 0) : d / d.distance;
    final n = Offset(-u.dy, u.dx) * rr[i];
    left.add(pts[i] + n);
    right.add(pts[i] - n);
  }
  final path = Path()..fillType = PathFillType.nonZero;
  path.moveTo(left.first.dx, left.first.dy);
  void side(List<Offset> l) {
    for (var i = 1; i < l.length - 1; i++) {
      final m = (l[i] + l[i + 1]) / 2;
      path.quadraticBezierTo(l[i].dx, l[i].dy, m.dx, m.dy);
    }
    path.lineTo(l.last.dx, l.last.dy);
  }

  side(left);
  path.arcToPoint(right.last, radius: Radius.circular(rr.last), clockwise: false);
  side(right.reversed.toList());
  path.arcToPoint(left.first, radius: Radius.circular(rr.first), clockwise: false);
  return path..close();
}

/// Adoucit, sous le trait [s], l'image [src] déjà dessinée sur [c] : flou sur place, ou estompe dans le sens du geste.
void softenUnder(Canvas c, ui.Image src, Stroke s, double ratio) => _kept(c, s, () => _softenUnder(c, src, s, ratio));

void _softenUnder(Canvas c, ui.Image src, Stroke s, double ratio) {
  if (s.pts.length < 3) return;
  final w = s.width, force = (s.angle / 100).clamp(.05, 1.0);
  final from = Rect.fromLTWH(0, 0, src.width.toDouble(), src.height.toDouble());
  final to = Rect.fromLTWH(0, 0, src.width / ratio, src.height / ratio);

  /// Remplace, le long de [line], l'image par ce que dessine [inner], avec des bords fondus.
  void patch(Path line, void Function(Rect area) inner) {
    final area = line.getBounds().inflate(w * .9).intersect(to);
    if (area.width <= 0 || area.height <= 0) return;
    Paint mask() => Paint()
      ..color = const Color(0xFF000000)
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * .72
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, w * .13);
    c.save();
    c.clipRect(area);
    c.drawPath(line, mask()..blendMode = BlendMode.dstOut);
    c.saveLayer(area, Paint()..blendMode = BlendMode.plus);
    inner(area);
    c.saveLayer(area, Paint()..blendMode = BlendMode.dstIn);
    c.drawPath(line, mask());
    c.restore();
    c.restore();
    c.restore();
  }

  Path through(List<Offset> l) {
    final p = Path()..moveTo(l.first.dx, l.first.dy);
    for (final o in l.skip(1)) {
      p.lineTo(o.dx, o.dy);
    }
    if (l.length == 1) p.lineTo(l.first.dx + .1, l.first.dy); // un simple toucher
    return p;
  }

  final pts = centerLine(s);
  if (s.tool == 'flou') {
    final sigma = w * (.03 + .2 * force);
    patch(through(pts), (area) {
      c.saveLayer(area.inflate(sigma * 3), Paint()..imageFilter = ui.ImageFilter.blur(sigmaX: sigma, sigmaY: sigma, tileMode: TileMode.decal));
      c.drawImageRect(src, from, to, Paint()..filterQuality = FilterQuality.low);
      c.restore();
    });
    return;
  }
  // estompe : par petits morceaux, l'encre est tirée dans le sens du geste
  final reach = w * (.45 + 1.9 * force);
  const n = 9;
  final sigma = reach / n * .75;
  void smear(List<Offset> l, Offset dir) => patch(through(l), (area) {
        c.saveLayer(area.inflate(sigma * 3), Paint()..imageFilter = ui.ImageFilter.blur(sigmaX: sigma, sigmaY: sigma, tileMode: TileMode.decal));
        for (var k = 0; k < n; k++) {
          c.drawImageRect(
              src,
              from,
              to.shift(dir * (reach * k / (n - 1))),
              Paint()
                ..color = Color.fromRGBO(0, 0, 0, (n - k) * 2 / (n * (n + 1))) // la traînée s'efface peu à peu
                ..blendMode = BlendMode.plus);
        }
        c.restore();
      });
  final step = max(w * .55, 6.0);
  var part = <Offset>[pts.first];
  var len = 0.0;
  Offset? last;
  for (var i = 1; i < pts.length; i++) {
    len += (pts[i] - part.last).distance;
    part.add(pts[i]);
    if (len < step && i < pts.length - 1) continue;
    final d = part.last - part.first;
    final dir = d.distance < 1 ? last ?? Offset.zero : d / d.distance;
    smear(part, dir);
    last = dir;
    part = [pts[i]];
    len = 0;
  }
  if (last == null) smear(part, Offset.zero);
}

/// Un trait de crayon : des centaines de petites touches de mine, la pointe d'un côté, le méplat de l'autre.
class _Lead {
  final int color;
  final double width;
  final Rect box;
  final (Float32List, Int32List) tip, flat;
  _Lead(this.color, this.width, this.box, this.tip, this.flat);
}

final _leads = Expando<_Lead>();
Float32List _cells = Float32List(0); // toutes les touches utilisent la même image entière

/// Appuyer fonce et épaissit un peu. Coucher le stylet élargit et adoucit, jusqu'à l'ombrage.
_Lead _leadStamps(Stroke s) {
  final rgb = s.color & 0xFFFFFF;
  final tt = <double>[], ft = <double>[];
  final tc = <int>[], fc = <int>[];
  var x0 = double.infinity, y0 = double.infinity, x1 = double.negativeInfinity, y1 = double.negativeInfinity;
  // la pression et l'inclinaison sont lissées : la main tremble, pas la mine
  final at = <Offset>[];
  final press = <double>[], lean = <double>[];
  var (p, t) = leadOf(s.pts[2]);
  for (var i = 0; i + 2 < s.pts.length; i += 3) {
    final (np, nt) = leadOf(s.pts[i + 2]);
    p += (np - p) * .35;
    t += (nt - t) * .22;
    final q = Offset(s.pts[i], s.pts[i + 1]);
    if (at.isNotEmpty && (q - at.last).distance < .6 && i + 5 < s.pts.length) continue;
    at.add(q);
    press.add(p);
    final k = ((t - 38) / 28).clamp(0.0, 1.0);
    lean.add(k * k * (3 - 2 * k));
  }
  final line = _soften(at);
  var left = 0.0; // distance jusqu'à la prochaine touche
  var n = 0;
  void dab(Offset o, double p, double t) {
    final d = s.width * ((.8 + .35 * p) * (1 - t) + 11 * t);
    final dark = min(.98, .20 + .95 * pow(p, .85)) * (1 - t) + min(.92, .17 + .72 * p) * t;
    final step = max(.35, d * (.2 - .08 * t));
    final a = (1 - pow(1 - dark, step / (d * .75))) * (.85 + .3 * ((n * .618) % 1));
    n++;
    left += step;
    void put(List<double> tr, List<int> c, double part) {
      final v = (a * part * 255).round();
      if (v <= 0) return;
      final k = d / 64;
      tr.addAll([k, 0, o.dx - d / 2, o.dy - d / 2]);
      c.add(min(v, 255) << 24 | rgb);
    }

    put(tt, tc, 1 - t);
    put(ft, fc, t);
    x0 = min(x0, o.dx - d / 2);
    y0 = min(y0, o.dy - d / 2);
    x1 = max(x1, o.dx + d / 2);
    y1 = max(y1, o.dy + d / 2);
  }

  if (line.length == 1) {
    for (var i = 0; i < 6; i++) {
      dab(line.first, press.first, lean.first); // un simple point
    }
  }
  var last = line.first;
  void go(Offset q, double p0, double t0, double p1, double t1) {
    final len = (q - last).distance;
    final from = last;
    while (left < len) {
      final f = left / len;
      dab(Offset.lerp(from, q, f)!, p0 + (p1 - p0) * f, t0 + (t1 - t0) * f);
    }
    left -= len;
    last = q;
  }

  for (var i = 1; i < line.length; i++) {
    if (i == line.length - 1) {
      go(line[i], press[i - 1], lean[i - 1], press[i], lean[i]);
      break;
    }
    // courbe douce d'un milieu à l'autre
    final a = last, b = line[i], c = (line[i] + line[i + 1]) / 2;
    final parts = max(1, ((c - a).distance / 3).ceil());
    for (var k = 1; k <= parts; k++) {
      final u0 = (k - 1) / parts, u = k / parts;
      double mix(List<double> l, double u) => l[i - 1] + (l[i] - l[i - 1]) * u;
      go(a * ((1 - u) * (1 - u)) + b * (2 * u * (1 - u)) + c * (u * u), mix(press, u0), mix(lean, u0), mix(press, u), mix(lean, u));
    }
  }
  return _Lead(s.color, s.width, Rect.fromLTRB(x0, y0, x1, y1).inflate(1), (Float32List.fromList(tt), Int32List.fromList(tc)), (Float32List.fromList(ft), Int32List.fromList(fc)));
}

/// Dessine un trait de crayon sur le grain du papier. Faux si les images de la mine ne sont pas encore là.
bool _paintLead(Canvas canvas, Stroke s) {
  final tip = Tex.of('t:mine'), flat = Tex.of('t:meplat');
  final grain = Tex._shader('t:grain', 165, TileMode.repeated);
  if (tip == null || flat == null || grain == null) return false;
  if (s.pts.length < 3) return true;
  var l = _leads[s];
  if (l == null || l.color != s.color || l.width != s.width) l = _leads[s] = _leadStamps(s);
  final full = (s.color >> 24 & 0xFF) / 255;
  // la mine n'accroche que le relief du papier ; en appuyant, elle descend dans les creux
  canvas.saveLayer(l.box, Paint()..colorFilter = ColorFilter.matrix([1, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 1.45 * full, -31]));
  for (final (im, (tr, c)) in [(tip, l.tip), (flat, l.flat)]) {
    if (c.isEmpty) continue;
    if (_cells.length < c.length * 4) {
      _cells = Float32List(c.length * 8);
      for (var i = 0; i < _cells.length; i += 4) {
        _cells[i + 2] = 64;
        _cells[i + 3] = 64;
      }
    }
    canvas.drawRawAtlas(im, tr, Float32List.sublistView(_cells, 0, c.length * 4), c, BlendMode.modulate, null, Paint()..filterQuality = FilterQuality.medium);
  }
  canvas.drawRect(l.box, grain..blendMode = BlendMode.dstIn);
  canvas.restore();
  return true;
}

void paintStroke(Canvas canvas, Stroke s, {bool dark = false}) {
  if (s.soft) return; // voir softenUnder
  _kept(canvas, s, () => _paintStroke(canvas, s, dark));
}

/// La forme d'un volant, d'une dentelle ou de franges. Null pour un simple point.
Hang? hangOf(Stroke s) => s.pts.length < 6 ? null : Hang.of(_smoothLine(centerLine(s)), s.drop == 0 ? s.width : s.drop, s.flare);

final _sewn = Expando<(int, double, ui.Picture)>();
final _clips = Expando<Path>();

final _cores = Expando<Path>(), _edges = Expando<Path>();

/// Le contour d'une zone, sans ses marches d'escalier : bien plus rapide à suivre que ses centaines de lignes.
Path outlineOf(Fill f) {
  const w = 1 << 12;
  final on = <int>{};
  for (var i = 0; i + 2 < f.runs.length; i += 3) {
    for (var x = f.runs[i + 1]; x <= f.runs[i + 2]; x++) {
      on.add((f.runs[i] + 1) * w + x + 1);
    }
  }
  final next = <int, List<int>>{};
  void edge(int a, int b) => (next[a] ??= []).add(b);
  for (final p in on) {
    if (!on.contains(p - w)) edge(p, p + 1);
    if (!on.contains(p + 1)) edge(p + 1, p + w + 1);
    if (!on.contains(p + w)) edge(p + w + 1, p + w);
    if (!on.contains(p - 1)) edge(p + w, p);
  }
  final path = Path();
  while (next.isNotEmpty) {
    final start = next.keys.first;
    final loop = <Offset>[];
    var at = start;
    do {
      loop.add(Offset(at % w - 1.0, at ~/ w - 1.0));
      final l = next[at]!;
      final to = l.removeLast();
      if (l.isEmpty) next.remove(at);
      at = to;
    } while (at != start && next.containsKey(at));
    if (loop.length < 4) continue;
    // on ne garde que les points utiles (à moins d'une unité du vrai bord)
    final keep = List.filled(loop.length, false);
    var far = 0;
    for (var i = 1; i < loop.length; i++) {
      if ((loop[i] - loop[0]).distanceSquared > (loop[far] - loop[0]).distanceSquared) far = i;
    }
    keep[0] = keep[far] = true;
    final todo = [(0, far), (far, loop.length)];
    while (todo.isNotEmpty) {
      final (a, b) = todo.removeLast();
      final p = loop[a], q = loop[b % loop.length], d = q - p, l = max(.001, d.distance);
      var top = .8, k = -1;
      for (var i = a + 1; i < b; i++) {
        final v = loop[i] - p;
        final e = (v.dx * d.dy - v.dy * d.dx).abs() / l;
        if (e > top) {
          top = e;
          k = i;
        }
      }
      if (k < 0) continue;
      keep[k] = true;
      todo
        ..add((a, k))
        ..add((k, b));
    }
    path.addPolygon([for (var i = 0; i < loop.length; i++) if (keep[i]) loop[i]], true);
  }
  return path;
}

/// La même forme, rétrécie de [k] : le flou et l'estompe ne touchent pas au contour.
Fill coreOf(Fill f, int k) {
  final w = pageW.ceil(), h = pageH.ceil();
  final m = Uint8List(w * h);
  for (var i = 0; i + 2 < f.runs.length; i += 3) {
    final y = f.runs[i];
    if (y < 0 || y >= h) continue;
    final a = f.runs[i + 1] + k, b = f.runs[i + 2] - k;
    for (var x = max(0, a); x <= min(w - 1, b); x++) {
      m[y * w + x] = 1;
    }
  }
  final runs = <int>[];
  for (var y = k; y < h - k; y++) {
    for (var x = 0; x < w; x++) {
      bool on(int x) {
        for (var d = -k; d <= k; d++) {
          if (m[(y + d) * w + x] == 0) return false;
        }
        return true;
      }

      if (m[y * w + x] == 0 || !on(x)) continue;
      final a = x;
      while (x + 1 < w && m[y * w + x + 1] == 1 && on(x + 1)) {
        x++;
      }
      runs.addAll([y, a, x]);
    }
  }
  return Fill(color: f.color, runs: runs);
}

/// Dessine sans sortir de la forme qui retient ce trait, s'il y en a une.
void _kept(Canvas canvas, Stroke s, VoidCallback draw) {
  final f = s.clip;
  if (f == null) return draw();
  final t = s.ct;
  final shape = s.soft ? _cores[f] ??= outlineOf(coreOf(f, 4)) : _edges[f] ??= outlineOf(f);
  final path = _clips[s] ??= t == Stroke.still
      ? shape
      : shape.transform((Matrix4.identity()
            ..translate(t[1], t[3])
            ..scale(t[0], t[2]))
          .storage);
  canvas.save();
  canvas.clipPath(path);
  draw();
  canvas.restore();
}

void _paintStroke(Canvas canvas, Stroke s, bool dark) {
  if (s.seam) {
    if (s.pts.length < 3) return;
    var p = _sewn[s];
    if (p == null || p.$1 != s.color || p.$2 != s.width) {
      final l = centerLine(s);
      p = _sewn[s] = (s.color, s.width, seamPicture(s.tool, _smoothLine(l), l.first, s.width, Color(s.color), drop: s.drop, flare: s.flare));
    }
    canvas.drawPicture(p.$3);
    return;
  }
  final nib = nibOf(s.tool);
  final c = Color(s.color);
  final paint = Paint()
    ..isAntiAlias = true
    ..style = PaintingStyle.fill
    ..color = c.withValues(alpha: c.a * nib.alpha);
  if (nib.multiply) paint.blendMode = dark ? BlendMode.screen : BlendMode.multiply;
  if (s.tool == 'crayon') {
    if (_paintLead(canvas, s)) return;
    paint.maskFilter = const MaskFilter.blur(BlurStyle.normal, 0.45); // le temps que le grain du papier arrive
  }
  if (s.tool == 'aquarelle') paint.maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.6);
  drawStrokeShape(canvas, s, paint);
}

final _fillCache = Expando<Path>();
Path fillPath(Fill f) {
  final c = _fillCache[f];
  if (c != null) return c;
  final p = Path();
  for (var i = 0; i + 2 < f.runs.length; i += 3) {
    p.addRect(Rect.fromLTRB(f.runs[i + 1].toDouble(), f.runs[i].toDouble(), f.runs[i + 2] + 1.0, f.runs[i] + 1.0));
  }
  _fillCache[f] = p;
  return p;
}

/// Remplit depuis [start] sans franchir les murs. Avec [gap], les ouvertures plus petites que 2 × gap sont
/// considérées comme fermées. Renvoie la zone, et si elle touche le bord de la page (dessin ouvert).
(Uint8List, bool)? _flood(Uint8List wall, int w, int h, int start, int gap) {
  var block = wall;
  if (gap > 0) {
    // murs épaissis : distance de Manhattan au trait le plus proche
    block = Uint8List.fromList(wall);
    var edge = [for (var i = 0; i < w * h; i++) if (wall[i] != 0) i];
    for (var g = 0; g < gap; g++) {
      final next = <int>[];
      for (final i in edge) {
        final x = i % w, y = i ~/ w;
        void put(int n) {
          if (block[n] == 0) {
            block[n] = 1;
            next.add(n);
          }
        }

        if (x > 0) put(i - 1);
        if (x < w - 1) put(i + 1);
        if (y > 0) put(i - w);
        if (y < h - 1) put(i + w);
      }
      edge = next;
    }
  }
  if (block[start] != 0) return null;
  final mark = Uint8List(w * h);
  final q = Int32List(w * h);
  var head = 0, tail = 0, open = false;
  void push(int n) {
    if (mark[n] == 0 && block[n] == 0) {
      mark[n] = 1;
      q[tail++] = n;
    }
  }

  push(start);
  while (head < tail) {
    final i = q[head++];
    final x = i % w, y = i ~/ w;
    if (x == 0 || y == 0 || x == w - 1 || y == h - 1) open = true;
    if (x > 0) push(i - 1);
    if (x < w - 1) push(i + 1);
    if (y > 0) push(i - w);
    if (y < h - 1) push(i + w);
  }
  // on regagne la place prise par les murs épaissis, sans passer sur les vrais traits
  var from = 0;
  for (var g = 0; g < gap; g++) {
    final end = tail;
    for (var k = from; k < end; k++) {
      final i = q[k];
      final x = i % w, y = i ~/ w;
      for (final n in [if (x > 0) i - 1, if (x < w - 1) i + 1, if (y > 0) i - w, if (y < h - 1) i + w]) {
        if (mark[n] == 0 && wall[n] == 0) {
          mark[n] = 1;
          q[tail++] = n;
        }
      }
    }
    from = end;
  }
  return (mark, open);
}

/// Pot de peinture : remplit la zone fermée autour de [at], en s'arrêtant sur les traits.
/// Un dessin qui n'est pas tout à fait fermé est rempli quand même, sans déborder sur la page.
Future<Fill?> computeFill(List<Stroke> strokes, Size size, Offset at, int color, {String tex = '', double scale = 1}) async {
  final w = size.width.ceil(), h = size.height.ceil();
  if (w <= 0 || h <= 0) return null;
  final rec = ui.PictureRecorder();
  final c = Canvas(rec);
  for (final s in strokes) {
    if (s.wall) _kept(c, s, () => drawStrokeShape(c, s, Paint()..color = const Color(0xFF000000)));
  }
  final img = await rec.endRecording().toImage(w, h);
  final bd = await img.toByteData(format: ui.ImageByteFormat.rawRgba);
  img.dispose();
  if (bd == null) return null;
  final px = bd.buffer.asUint8List();
  final x0 = at.dx.floor(), y0 = at.dy.floor();
  if (x0 < 0 || y0 < 0 || x0 >= w || y0 >= h) return null;
  final wall = Uint8List(w * h);
  for (var i = 0; i < w * h; i++) {
    if (px[i * 4 + 3] > 90) wall[i] = 1;
  }
  final start = y0 * w + x0;
  if (wall[start] != 0) return null;
  var res = _flood(wall, w, h, start, 0)!;
  if (res.$2) {
    for (final gap in const [3, 6, 11]) {
      final r = _flood(wall, w, h, start, gap);
      if (r != null && !r.$2) {
        res = r;
        break;
      }
    }
  }
  final mark = res.$1;
  // on déborde un peu sous les traits pour ne laisser aucun liseré blanc
  for (var pass = 0; pass < 2; pass++) {
    final add = <int>[];
    for (var i = 0; i < w * h; i++) {
      if (mark[i] != 0) continue;
      final x = i % w, y = i ~/ w;
      if ((x > 0 && mark[i - 1] == 1) || (x < w - 1 && mark[i + 1] == 1) || (y > 0 && mark[i - w] == 1) || (y < h - 1 && mark[i + w] == 1)) add.add(i);
    }
    for (final i in add) {
      mark[i] = 1;
    }
  }
  final runs = <int>[];
  for (var y = 0; y < h; y++) {
    var x = 0;
    while (x < w) {
      if (mark[y * w + x] == 1) {
        final s = x;
        while (x < w && mark[y * w + x] == 1) {
          x++;
        }
        runs.addAll([y, s, x - 1]);
      } else {
        x++;
      }
    }
  }
  return runs.isEmpty ? null : Fill(color: color, runs: runs, tex: tex, scale: scale);
}

/// Verse le tissu ou la couleur choisis dans la forme touchée (et dans sa jumelle si le miroir est allumé).
Future<bool> pourAt(Store store, Desk desk, String page, Offset pos) async {
  const size = Size(pageW, pageH);
  final ink = store.ink(page);
  final f = desk.look;
  final axis = desk.mirror ? store.mirrorAxis(page) : null;
  final spots = [pos, if (axis != null) Offset(2 * axis - pos.dx, pos.dy)];
  if (desk.fabric == 'none') {
    if (!ink.fills.any((x) => spots.any(x.contains))) return false;
    store.snapshot(page);
    ink.fills.removeWhere((x) => spots.any(x.contains));
    await store.touchInk(page);
    return true;
  }
  final top = ink.fills.where((x) => x.contains(pos)).lastOrNull;
  if (f != null && top != null && top.tex == f.look && top.scale == f.scale) return desk.pick(store, page, pos); // déjà ce tissu : on le reprend
  final out = <Fill>[];
  for (final at in spots) {
    if (out.any((x) => x.contains(at))) continue; // les deux côtés forment une seule zone
    final n = await computeFill(ink.strokes, size, at, f?.color ?? desk.penColor, tex: f?.look ?? '', scale: f?.scale ?? 1);
    if (n == null) continue;
    if (out.isEmpty) store.snapshot(page);
    if (!desk.over || f == null) ink.fills.removeWhere((x) => x.contains(at)); // sinon : une couche de plus
    ink.fills.add(n);
    out.add(n);
  }
  if (out.isEmpty) return false;
  desk.pouredOn = page;
  desk.spots = spots;
  desk.poured = out;
  await store.touchInk(page);
  return true;
}

int _shapesSig = 0;
List<(Fill, bool)> _shapes = []; // les zones déjà trouvées (et si elles sont fermées), tant que les contours ne changent pas

/// La forme fermée autour de [at], pour ne pas en sortir. Null : [at] est sur un trait, ou hors de toute forme.
Future<Fill?> shapeAt(Store store, String page, Offset at) async {
  final all = store.ink(page).strokes;
  bool loop(Stroke s) => s.pts.length > 30 && (Offset(s.pts[0], s.pts[1]) - Offset(s.pts[s.pts.length - 3], s.pts[s.pts.length - 2])).distance < 12;
  // des hachures faites à l'intérieur ne découpent pas la forme ; une poche ou un rond, si
  final walls = [for (final s in all) if (s.wall && (s.clip == null || loop(s))) s];
  if (walls.isEmpty) return null;
  final sig = Object.hash(page, Object.hashAll(walls.map((s) => Object.hash(identityHashCode(s), _rev[s] ?? 0))));
  if (sig != _shapesSig) {
    _shapesSig = sig;
    _shapes = [];
  }
  final known = _shapes.where((f) => f.$1.contains(at)).firstOrNull;
  if (known != null) return known.$2 ? known.$1 : null;
  var f = await computeFill(walls, const Size(pageW, pageH), at, 0);
  if (f == null) return null;
  var closed = true;
  for (var i = 0; i + 2 < f.runs.length && closed; i += 3) {
    if (f.runs[i] <= 0 || f.runs[i] >= pageH - 1 || f.runs[i + 1] <= 0 || f.runs[i + 2] >= pageW - 1) closed = false;
  }
  if (closed) {
    // la même forme qu'avant la fermeture de l'appli : on ne la garde pas en double
    for (final s in all) {
      if (s.clip != null && listEquals(s.clip!.runs, f!.runs)) f = s.clip;
    }
  }
  if (sig == _shapesSig) _shapes.add((f!, closed));
  return closed ? f : null;
}

class InkPainter extends CustomPainter {
  final List<Stroke> strokes;
  final List<Fill> fills;
  final Stroke? cur, twin; // le trait en cours, et son reflet
  final int version;
  final Rect? selBox;
  final List<Offset>? lasso;
  final Color accent;
  final bool dark;
  final InkCache? cache;
  final double ratio; // pixels de l'image par unité de page
  final int loose; // les derniers traits, encore en réglage
  final List<Offset> grips; // les poignées d'un volant
  InkPainter(this.strokes, this.cur, this.version, {this.fills = const [], this.selBox, this.lasso, this.accent = const Color(0xFFB0707A), this.dark = false, this.cache, this.ratio = 2, this.twin, this.loose = 0, this.grips = const []}) : super(repaint: Tex.rev);

  @override
  void paint(Canvas canvas, Size size) {
    final soft = cur?.soft ?? false;
    final own = cache == null && (soft || strokes.any((s) => s.soft)) ? InkCache() : null;
    final k = cache ?? own;
    k?.update(strokes, fills, size, ratio, dark, all: soft, loose: loose);
    final img = k?.image;
    final rest = img == null ? strokes : strokes.sublist(k!.count);
    canvas.saveLayer(Offset.zero & size, Paint());
    if (img != null) {
      canvas.drawImageRect(img, Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()), Rect.fromLTWH(0, 0, img.width / ratio, img.height / ratio), Paint()..filterQuality = FilterQuality.medium);
    } else {
      for (final f in fills) {
        paintFill(canvas, f);
      }
    }
    for (final s in rest) {
      if (s.hl) paintStroke(canvas, s, dark: dark);
    }
    for (final c in [cur, twin]) {
      if (c != null && c.hl) paintStroke(canvas, c, dark: dark);
    }
    for (final s in rest) {
      if (!s.hl) paintStroke(canvas, s, dark: dark);
    }
    for (final c in [cur, twin]) {
      if (c != null && !c.hl) paintStroke(canvas, c, dark: dark);
      if (c != null && c.soft && img != null) softenUnder(canvas, img, c, ratio);
    }
    canvas.restore();
    own?.clear();
    final dash = Paint()
      ..color = accent
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6;
    if (lasso != null && lasso!.length > 1) {
      final p = Path()..moveTo(lasso!.first.dx, lasso!.first.dy);
      for (final o in lasso!.skip(1)) {
        p.lineTo(o.dx, o.dy);
      }
      _dashed(canvas, p, dash);
    }
    for (final (i, o) in grips.indexed) {
      canvas.drawCircle(o, 11, Paint()..color = i == 0 ? Colors.white : accent);
      canvas.drawCircle(
          o,
          11,
          Paint()
            ..color = i == 0 ? accent : Colors.white
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.4);
    }
    if (selBox != null) {
      _dashed(canvas, Path()..addRRect(RRect.fromRectAndRadius(selBox!.inflate(8), const Radius.circular(10))), dash);
      final h = selBox!.inflate(8).bottomRight;
      canvas.drawCircle(h, 11, Paint()..color = Colors.white);
      canvas.drawCircle(h, 11, dash..strokeWidth = 2.4);
    }
  }

  void _dashed(Canvas canvas, Path p, Paint paint) {
    for (final m in p.computeMetrics()) {
      var d = 0.0;
      while (d < m.length) {
        canvas.drawPath(m.extractPath(d, min(d + 7, m.length)), paint);
        d += 12;
      }
    }
  }

  @override
  bool shouldRepaint(InkPainter o) => true;
}

// ---------------------------------------------------------------- géométrie
bool _inPoly(Offset p, List<Offset> poly) {
  var inside = false;
  for (var i = 0, j = poly.length - 1; i < poly.length; j = i++) {
    final a = poly[i], b = poly[j];
    if ((a.dy > p.dy) != (b.dy > p.dy) && p.dx < (b.dx - a.dx) * (p.dy - a.dy) / (b.dy - a.dy) + a.dx) inside = !inside;
  }
  return inside;
}

Rect strokesBounds(List<Stroke> l) {
  var r = Rect.zero;
  var first = true;
  for (final s in l) {
    for (var i = 0; i + 1 < s.pts.length; i += 3) {
      final o = Offset(s.pts[i], s.pts[i + 1]);
      final sq = Rect.fromCircle(center: o, radius: s.hangs ? 2 : s.seam ? s.width : s.width / 2);
      r = first ? sq : r.expandToInclude(sq);
      first = false;
    }
  }
  for (final s in l) {
    final h = s.hangs ? hangOf(s) : null;
    for (var i = 0; h != null && i <= 12; i++) {
      final o = h.at(h.len * i / 12, 1);
      r = r.expandToInclude(Rect.fromCircle(center: o, radius: 3));
    }
  }
  return r;
}

/// Des points le long d'une forme (ligne, rectangle, ovale, flèche).
List<List<Offset>> shapePoints(String shape, Offset a, Offset b) {
  List<Offset> seg(Offset p, Offset q) {
    final n = max(2, ((q - p).distance / 4).ceil());
    return [for (var i = 0; i <= n; i++) Offset.lerp(p, q, i / n)!];
  }

  switch (shape) {
    case 'rect':
      final r = Rect.fromPoints(a, b);
      return [
        [...seg(r.topLeft, r.topRight), ...seg(r.topRight, r.bottomRight).skip(1), ...seg(r.bottomRight, r.bottomLeft).skip(1), ...seg(r.bottomLeft, r.topLeft).skip(1)]
      ];
    case 'ovale':
      final r = Rect.fromPoints(a, b);
      const n = 72;
      return [
        [for (var i = 0; i <= n; i++) Offset(r.center.dx + r.width / 2 * cos(2 * pi * i / n), r.center.dy + r.height / 2 * sin(2 * pi * i / n))]
      ];
    case 'fleche':
      final d = b - a;
      if (d.distance < 2) return [seg(a, b)];
      final u = d / d.distance;
      final n = Offset(-u.dy, u.dx);
      final h = min(18.0, d.distance / 3);
      return [seg(a, b), seg(b - u * h + n * h * 0.6, b) + seg(b, b - u * h - n * h * 0.6).skip(1).toList()];
    default:
      return [seg(a, b)];
  }
}

// ---------------------------------------------------------------- la couche d'encre d'une page
class InkLayer extends StatefulWidget {
  final String pageKey;
  const InkLayer({super.key, required this.pageKey});
  @override
  State<InkLayer> createState() => _InkLayerState();
}

bool isPen(PointerEvent e) => e.kind == PointerDeviceKind.stylus || e.kind == PointerDeviceKind.invertedStylus;

/// Le stylet est-il posé ou tout près de l'écran ? Partagé entre toutes les pages.
class PenGuard {
  static bool down = false;
  static DateTime _at = DateTime(2000);
  static void seen() => _at = DateTime.now();
  static bool get near => down || DateTime.now().difference(_at).inMilliseconds < 600;

  /// Pas de stylet depuis un moment : on peut lancer les travaux lourds (synchro, lecture) sans gêner l'écriture.
  static bool idle(int seconds) => !down && DateTime.now().difference(_at).inSeconds >= seconds;
}

/// Le trait en cours, sur sa propre couche : seul lui est redessiné pendant qu'on écrit,
/// donc il suit la pointe aussi vite sur une page pleine que sur une page vide.
class _LivePainter extends CustomPainter {
  final Stroke? Function() stroke;
  final Offset? Function() ahead;
  final bool dark;
  final double? axis; // miroir
  _LivePainter(this.stroke, this.ahead, this.dark, this.axis, Listenable repaint) : super(repaint: repaint);
  @override
  void paint(Canvas canvas, Size size) {
    final s = stroke();
    if (s == null || s.soft || nibOf(s.tool).multiply) return;
    canvas.clipRect(Offset.zero & size);
    final a = ahead();
    final now = a == null ? s : s.like([...s.pts, a.dx, a.dy, s.tool == 'crayon' ? s.pts.last : .5]);
    paintStroke(canvas, now, dark: dark);
    if (axis != null) paintStroke(canvas, mirrored(now, axis!), dark: dark);
  }

  @override
  bool shouldRepaint(_LivePainter o) => o.dark != dark || o.axis != axis;
}

/// Où sera la pointe dans quelques millisecondes, le temps que l'écran affiche le trait.
/// Rien si elle ralentit ou tourne : mieux vaut un trait juste qu'un trait qui dépasse.
Offset? aheadOf(List<(Duration, Offset)> tail) {
  if (tail.length < 3) return null;
  final (t2, p2) = tail.last;
  (Duration, Offset)? mid, old;
  for (final e in tail.reversed) {
    final ms = (t2 - e.$1).inMicroseconds / 1000;
    if (mid == null && ms >= 6) mid = e;
    if (ms >= 14) {
      old = e;
      break;
    }
  }
  if (mid == null || old == null) return null;
  final v1 = (p2 - mid.$2) / ((t2 - mid.$1).inMicroseconds / 1000);
  final v0 = (mid.$2 - old.$2) / max(.5, (mid.$1 - old.$1).inMicroseconds / 1000);
  if (v1.distance < .12 || v0.distance < .12) return null;
  final same = (v1.dx * v0.dx + v1.dy * v0.dy) / (v1.distance * v0.distance);
  if (same < .8 || v1.distance < v0.distance * .7) return null;
  final d = v1 * 12 * same;
  return p2 + (d.distance > 14 ? d * (14 / d.distance) : d);
}

class _InkLayerState extends State<InkLayer> with WidgetsBindingObserver {
  final _img = InkCache();
  final List<(Duration, Offset)> _tail = []; // les derniers points, avec leur heure

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    for (final t in ['t:grain', 't:mine', 't:meplat']) {
      Tex.of(t); // le crayon est prêt avant le premier trait
    }
  }

  /// En revenant dans l'appli, Android peut avoir vidé la mémoire graphique : on refait l'image.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _img.clear();
    if (mounted) setState(() => _version++);
  }

  Stroke? _cur;
  final _live = ValueNotifier<int>(0);
  int? _pointer;
  bool _penDown = false; // le trait en cours vient du stylet
  final Set<int> _touches = {};
  bool _erasing = false;
  List<Offset>? _lasso;
  Offset? _shapeA, _shapeB;
  String _drag = ''; // move, scale
  Offset _dragLast = Offset.zero;
  Rect _dragBox0 = Rect.zero;
  List<List<double>> _dragPts0 = [], _dragCt0 = [];
  List<(double, double)> _dragHang0 = [];
  int _version = 0;
  final List<Stroke> _fresh = [];
  Timer? _convert, _hold;
  Offset _still = Offset.zero;
  int _grip = -1; // la poignée tenue
  bool _shut = false; // ce toucher range les poignées
  String _snap = ''; // le trait vient d'être redressé : line, oval, curve
  Future<void>? _shaping; // on cherche la forme où il a commencé
  bool _converting = false;

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _img.clear();
    _convert?.cancel();
    _hold?.cancel();
    _live.dispose();
    super.dispose();
  }

  /// Écriture → texte : les traits posés sur une liste ou une case deviennent des lignes.
  Future<void> _autoConvert(Store store, Desk desk) async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    if (!mounted || _converting || _pointer != null) return;
    final layer = context.findRenderObject();
    if (layer is! RenderBox || !layer.attached) return;
    final page = widget.pageKey;
    final ink = store.ink(page);
    final fresh = _fresh.where((s) => ink.strokes.contains(s)).toList();
    _fresh.clear();
    if (fresh.isEmpty) return;
    // les zones de cette page, la plus petite d'abord (une case dans une liste…)
    final zones = <(InkTargetState, Rect)>[];
    for (final t in InkTargetState.live) {
      if (t.page != page || !t.mounted) continue;
      final r = t.rectIn(layer);
      if (r != null) zones.add((t, r));
    }
    if (zones.isEmpty) return;
    final grown = <(InkTargetState, Rect)>[];
    for (final (t, r) in zones) {
      var rr = r.inflate(10);
      if (t.widget.growDown) {
        var bottom = r.bottom + 150;
        for (final (o, q) in zones) {
          if (o != t && q.top > r.bottom - 4 && q.top < bottom && q.left < r.right && q.right > r.left) bottom = q.top - 4;
        }
        rr = Rect.fromLTRB(rr.left, rr.top, rr.right, max(rr.bottom, bottom));
      }
      grown.add((t, rr));
    }
    grown.sort((a, b) => (a.$2.width * a.$2.height).compareTo(b.$2.width * b.$2.height));
    final byZone = <InkTargetState, List<Stroke>>{};
    for (final s in fresh) {
      final c = strokeCenter(s);
      for (final (t, r) in grown) {
        if (r.contains(c)) {
          (byZone[t] ??= []).add(s);
          break;
        }
      }
    }
    if (byZone.isEmpty) return;
    _converting = true;
    try {
      for (final e in byZone.entries) {
        final groups = groupLines(e.value);
        final texts = await recognizeLines(groups);
        if (texts == null) {
          if (mounted) {
            ScaffoldMessenger.maybeOf(context)?.showSnackBar(const SnackBar(content: Text('Reconnaissance d’écriture indisponible (la première fois, il faut internet pour la télécharger).')));
          }
          return;
        }
        final lines = texts.where((t) => t.isNotEmpty).toList();
        if (lines.isEmpty) continue;
        store.snapshot(page);
        ink.strokes.removeWhere((s) => e.value.contains(s));
        await store.touchInk(page);
        await e.key.deliver(lines);
      }
    } finally {
      _converting = false;
      if (mounted) setState(() => _version++);
    }
  }
  Offset? _guideStart;
  double _guideX0 = 0.5, _guideY0 = 0.3;

  bool _accept(PointerEvent e, Store store) {
    if (isPen(e) || e.kind == PointerDeviceKind.mouse) return true;
    // jamais une paume reconnue comme telle par la tablette (type « unknown »)
    return e.kind == PointerDeviceKind.touch && !store.settings.stylusOnly;
  }

  List<Stroke> _strokes(Store store) => store.ink(widget.pageKey).strokes;
  double? _axis(Store store, Desk desk) => desk.mirror ? store.mirrorAxis(widget.pageKey) : null;

  void _down(PointerDownEvent e, Store store, Desk desk) {
    if (e.kind == PointerDeviceKind.touch) {
      // la main posée ne compte pas : ni quand seul le stylet écrit, ni quand il est près de l'écran
      if (store.settings.stylusOnly || PenGuard.near) return;
      _touches.add(e.pointer);
      if (_touches.length > 1) {
        // deux doigts : c'est un zoom, pas un trait
        _hold?.cancel();
        setState(() {
          _cur = null;
          _pointer = null;
          _lasso = null;
          _shapeA = null;
        });
        _live.value++;
        return;
      }
    }
    if (isPen(e) && _pointer != null && !_penDown && _cur != null) {
      // la main s'est posée juste avant le stylet : c'est lui qui écrit
      _cur = null;
      _pointer = null;
    }
    if (!_accept(e, store) || _pointer != null) return;
    _pointer = e.pointer;
    _penDown = isPen(e);
    desk.focus(widget.pageKey);
    final pos = e.localPosition;
    final erase = desk.tool == 'gomme' || e.kind == PointerDeviceKind.invertedStylus || (e.buttons & kSecondaryButton) != 0;
    if (erase) {
      store.snapshot(widget.pageKey);
      _erasing = true;
      _eraseAt(pos, store, desk);
      return;
    }
    if (desk.tool == 'lasso') {
      final box = desk.selBox(widget.pageKey);
      if (box != null) {
        final b = box.inflate(8);
        if ((pos - b.bottomRight).distance < 26) {
          _startDrag('scale', pos, desk, store);
          return;
        }
        if (b.contains(pos)) {
          _startDrag('move', pos, desk, store);
          return;
        }
        desk.clearSel();
      }
      setState(() => _lasso = [pos]);
      return;
    }
    if (desk.tool == 'placer') {
      final g = store.guide('${widget.pageKey}${desk.placing}');
      if (g == null) return;
      _guideStart = pos;
      _guideX0 = g.x;
      _guideY0 = g.y;
      return;
    }
    if (desk.tool == 'pick') {
      _pointer = null;
      desk.pick(store, widget.pageKey, pos);
      return;
    }
    if (desk.tool == 'pot') {
      _pointer = null;
      pourAt(store, desk, widget.pageKey, pos);
      return;
    }
    if (desk.tool == 'forme') {
      setState(() {
        _shapeA = pos;
        _shapeB = pos;
      });
      return;
    }
    final trim = _trim(desk, _strokes(store));
    if (trim.isNotEmpty) {
      final g = _grips(trim.first);
      // le coin d'abord : sur une petite pièce, les deux poignées se touchent
      _grip = [1, 0].firstWhere((i) => i < g.length && (g[i] - pos).distance < 20, orElse: () => -1);
      if (_grip >= 0) return;
    }
    _shut = trim.isNotEmpty;
    desk.trim = null;
    if (_shut) setState(() {});
    final nib = nibOf(desk.tool);
    final c = Desk.isSeam(nib.id) ? desk.seamColor(nib.id) : desk.penColor;
    _cur = Stroke(color: c, width: desk.widthOf(nib.id), tool: nib.id, angle: softNibs.contains(nib) ? desk.force : desk.nibAngle);
    _tail.clear();
    _snap = '';
    _shaping = null;
    if (_cur!.tool == 'volant') _cur!.flare = _cur!.width * .12;
    if (desk.inside) _seek(store, pos);
    _add(e);
  }

  /// Le volant qu'on vient de poser, tant qu'il est au bout de la page (avec son reflet).
  List<Stroke> _trim(Desk desk, List<Stroke> strokes) {
    final t = desk.trim;
    if (t == null || t.$1 != widget.pageKey || strokes.length < t.$2.length) return const [];
    for (var i = 0; i < t.$2.length; i++) {
      if (!identical(strokes[strokes.length - t.$2.length + i], t.$2[i])) return const [];
    }
    return t.$2;
  }

  /// Ses poignées : au milieu du bas (la hauteur), et au coin (l'évasement).
  List<Offset> _grips(Stroke s) {
    final h = hangOf(s);
    if (h == null) return const [];
    Offset inPage(Offset o) => Offset(o.dx.clamp(12, pageW - 12), o.dy.clamp(12, pageH - 12));
    return [inPage(h.at(h.len / 2, 1)), inPage(h.at(h.len, 1))];
  }

  void _pull(Offset pos, Desk desk, Stroke s) {
    final h = hangOf(s);
    if (h == null) return;
    double dot(Offset a, Offset b) => a.dx * b.dx + a.dy * b.dy;
    final v = dot(pos - h.at(_grip == 0 ? h.len / 2 : h.len, 0), h.down);
    final drop = (v < 0 ? -1 : 1) * v.abs().clamp(8.0, 700.0);
    var flare = s.flare;
    if (_grip == 1) {
      final flat = Hang.of(_smoothLine(centerLine(s)), drop, 0)!;
      flare = dot(pos - flat.at(h.len, 1), flat.along).clamp(-h.len * .45, 400.0);
    }
    desk.stretch(drop, flare);
  }

  /// Une dentelle ou un volant pend du bon côté, quel que soit le sens du geste.
  void _hang(Stroke c) {
    if (c.hangs) c.drop = c.width * Hang.side([for (var i = 0; i + 1 < c.pts.length; i += 3) Offset(c.pts[i], c.pts[i + 1])]);
  }

  /// Cherche la forme où le trait commence. Parti du contour ou de dehors, il est retenu par la première où il entre.
  void _seek(Store store, Offset at) {
    final me = _cur!;
    _shaping = shapeAt(store, widget.pageKey, at).then((f) {
      if (_cur == me) _shaping = null;
      if (f == null || me.clip != null) return;
      me.clip = f;
      invalidateStroke(me);
      if (mounted) _redraw();
    });
  }

  /// Le trait en cours a changé.
  void _redraw() {
    final c = _cur;
    if (c != null && (c.soft || nibOf(c.tool).multiply)) {
      setState(() {});
    } else {
      _live.value++;
    }
  }

  /// Stylet immobile à la fin du trait : on le redresse. Une droite suit ensuite la pointe.
  void _straighten() {
    final c = _cur;
    if (!mounted || c == null || _pointer == null || c.soft || c.shading || c.pts.length < 9) return;
    final r = tidy([for (var i = 0; i + 1 < c.pts.length; i += 3) Offset(c.pts[i], c.pts[i + 1])]);
    if (r == null) return;
    _snap = r.$1;
    _tail.clear();
    _reshape(c, r.$2);
    HapticFeedback.selectionClick();
  }

  /// Nouveaux points, en gardant la pression du trait d'un bout à l'autre.
  void _reshape(Stroke c, List<Offset> l) {
    final n = c.pts.length ~/ 3;
    c.pts = [
      for (var i = 0; i < l.length; i++) ...[l[i].dx, l[i].dy, c.pts[(i * (n - 1) / max(1, l.length - 1)).round() * 3 + 2]],
    ];
    _hang(c);
    invalidateStroke(c);
    _redraw();
  }

  void _startDrag(String kind, Offset pos, Desk desk, Store store) {
    store.snapshot(widget.pageKey);
    _drag = kind;
    _dragLast = pos;
    _dragBox0 = desk.selBox(widget.pageKey)!;
    _dragPts0 = [for (final s in desk.sel) [...s.pts]];
    _dragCt0 = [for (final s in desk.sel) s.ct];
    _dragHang0 = [for (final s in desk.sel) (s.drop, s.flare)];
  }

  void _add(PointerEvent e) {
    final p = isPen(e) && e.pressure > 0 ? e.pressure.clamp(0.05, 1.0) : 0.5;
    _cur!.pts.addAll([e.localPosition.dx, e.localPosition.dy, _cur!.tool == 'crayon' ? packLead(p.toDouble(), isPen(e) ? e.tilt * 180 / pi : 0) : p.toDouble()]);
    _hang(_cur!);
    invalidateStroke(_cur!);
    if (_hold?.isActive != true || (e.localPosition - _still).distance > 3) {
      _still = e.localPosition;
      _hold?.cancel();
      _hold = Timer(const Duration(milliseconds: 550), _straighten);
    }
    if (isPen(e)) {
      _tail.add((e.timeStamp, e.localPosition));
      if (_tail.length > 24) _tail.removeAt(0);
    }
    _redraw(); // certaines encres se mélangent à ce qui est dessous : la page est alors redessinée
  }

  void _move(PointerMoveEvent e, Store store, Desk desk) {
    if (e.pointer != _pointer) return;
    final pos = e.localPosition;
    if (_guideStart != null) {
      final g = store.guide('${widget.pageKey}${desk.placing}');
      final sz = context.size;
      if (g != null && sz != null) {
        g.x = (_guideX0 + (pos.dx - _guideStart!.dx) / sz.width).clamp(-0.5, 1.5);
        g.y = (_guideY0 + (pos.dy - _guideStart!.dy) / sz.height).clamp(-0.5, 1.5);
        store.refresh();
      }
      return;
    }
    if (_erasing) {
      _eraseAt(pos, store, desk);
      return;
    }
    if (_grip >= 0) {
      final t = _trim(desk, _strokes(store));
      if (t.isNotEmpty) _pull(pos, desk, t.first);
      return;
    }
    if (_drag.isNotEmpty) {
      if (_drag == 'move') {
        final d = pos - _dragLast;
        for (final s in desk.sel) {
          s.moveClip(1, d.dx, 1, d.dy);
          for (var i = 0; i + 1 < s.pts.length; i += 3) {
            s.pts[i] += d.dx;
            s.pts[i + 1] += d.dy;
          }
          invalidateStroke(s);
        }
        _dragLast = pos;
      } else {
        final o = _dragBox0.topLeft;
        final k = max(0.15, min((pos.dx - o.dx) / max(_dragBox0.width + 8, 1), (pos.dy - o.dy) / max(_dragBox0.height + 8, 1)));
        for (var j = 0; j < desk.sel.length; j++) {
          final s = desk.sel[j];
          final p0 = _dragPts0[j];
          for (var i = 0; i + 1 < s.pts.length; i += 3) {
            s.pts[i] = o.dx + (p0[i] - o.dx) * k;
            s.pts[i + 1] = o.dy + (p0[i + 1] - o.dy) * k;
          }
          s.drop = _dragHang0[j].$1 * k;
          s.flare = _dragHang0[j].$2 * k;
          s.ct = _dragCt0[j];
          s.moveClip(k, o.dx * (1 - k), k, o.dy * (1 - k));
          invalidateStroke(s);
        }
      }
      desk.refreshSel();
      setState(() => _version++);
      return;
    }
    if (_lasso != null) {
      setState(() => _lasso!.add(pos));
      return;
    }
    if (_shapeA != null) {
      setState(() => _shapeB = pos);
      return;
    }
    if (_cur != null && _snap.isNotEmpty) {
      if (_snap == 'line') _reshape(_cur!, straight(Offset(_cur!.pts[0], _cur!.pts[1]), pos));
      return;
    }
    if (_cur != null) {
      _add(e);
      if (desk.inside && _cur!.clip == null && _shaping == null) _seek(store, pos);
    }
  }

  Future<void> _up(PointerEvent e, Store store, Desk desk) async {
    _touches.remove(e.pointer);
    if (e.pointer != _pointer) return;
    _pointer = null;
    _penDown = false;
    final page = widget.pageKey;
    if (_guideStart != null) {
      _guideStart = null;
      final g = store.guide('$page${desk.placing}');
      if (g != null) await store.touchGuide(g);
      return;
    }
    if (_erasing) {
      _erasing = false;
      await store.touchInk(page);
      return;
    }
    if (_grip >= 0) {
      _grip = -1;
      await store.touchInk(page);
      return;
    }
    if (_drag.isNotEmpty) {
      _drag = '';
      await store.touchInk(page);
      return;
    }
    if (_lasso != null) {
      final poly = _lasso!;
      setState(() => _lasso = null);
      if (poly.length < 3) return;
      final sel = _strokes(store).where((s) {
        var inside = 0, n = 0;
        for (var i = 0; i + 1 < s.pts.length; i += 3) {
          n++;
          if (_inPoly(Offset(s.pts[i], s.pts[i + 1]), poly)) inside++;
        }
        return n > 0 && inside / n > 0.6;
      }).toList();
      desk.setSel(page, sel);
      return;
    }
    if (_shapeA != null) {
      final a = _shapeA!, b = _shapeB ?? a;
      setState(() {
        _shapeA = null;
        _shapeB = null;
      });
      if ((b - a).distance < 4) return;
      store.snapshot(page);
      for (final part in shapePoints(desk.shape, a, b)) {
        final s = Stroke(color: desk.penColor, width: desk.widthOf('feutre'), tool: 'feutre', pts: [for (final o in part) ...[o.dx, o.dy, 0.5]]);
        final axis = _axis(store, desk);
        _strokes(store).addAll([s, if (axis != null) mirrored(s, axis)]);
      }
      await store.touchInk(page);
      return;
    }
    _hold?.cancel();
    final c = _cur;
    _cur = null;
    if (c != null && c.hangs && _shut && strokesBounds([Stroke(color: 0, width: 0, pts: c.pts)]).longestSide < 6) {
      setState(() {}); // un simple toucher à côté : le volant est fini
      _live.value++;
      return;
    }
    if (c != null && c.pts.isNotEmpty) {
      if (c.clip == null && _shaping != null) await _shaping; // un trait si court que sa forme n'est pas encore trouvée
      final axis = _axis(store, desk);
      final twin = axis == null ? null : mirrored(c, axis);
      store.snapshotStroke(page, c, twin);
      _strokes(store).addAll([c, if (twin != null) twin]);
      if (c.hangs && _pointer == null && hangOf(c) != null) desk.trim = (page, [c, if (twin != null) twin]);
      setState(() {});
      _live.value++;
      await store.touchInk(page, quiet: true);
      if (desk.autoText && c.wall && c.clip == null) {
        _fresh.add(c);
        _convert?.cancel();
        _convert = Timer(const Duration(milliseconds: 1400), () => _autoConvert(store, desk));
      }
    } else {
      setState(() {});
    }
  }

  void _eraseAt(Offset o, Store store, Desk desk) {
    _rub(o, store, desk);
    final axis = _axis(store, desk);
    if (axis != null) _rub(Offset(2 * axis - o.dx, o.dy), store, desk);
  }

  void _rub(Offset o, Store store, Desk desk) {
    final strokes = _strokes(store);
    final r = desk.eraserSize;
    var changed = false;
    final out = <Stroke>[];
    for (final s in strokes) {
      final hit = <bool>[];
      var any = false;
      for (var i = 0; i + 1 < s.pts.length; i += 3) {
        final h = (Offset(s.pts[i], s.pts[i + 1]) - o).distance < r + (s.soft ? s.width * .2 : s.shading ? s.width * 3 : s.hangs ? 3 : s.seam ? s.width * .7 : s.width / 2);
        hit.add(h);
        any = any || h;
      }
      if (!any && s.hangs) {
        // un volant s'efface où qu'on le touche
        final h = hangOf(s);
        for (var i = 0; h != null && !any && i <= 40; i++) {
          final a = h.at(h.len * i / 40, 0), v = h.at(h.len * i / 40, 1) - a;
          final t = (((o - a).dx * v.dx + (o - a).dy * v.dy) / max(1, v.distanceSquared)).clamp(0.0, 1.0);
          any = (a + v * t - o).distance < r + h.len / 80;
        }
      }
      if (!any) {
        out.add(s);
        continue;
      }
      changed = true;
      if (desk.eraseWhole || s.hangs) continue;
      // gomme précise : on garde les morceaux hors de la gomme
      var run = <double>[];
      for (var k = 0; k < hit.length; k++) {
        if (!hit[k]) {
          run.addAll(s.pts.sublist(k * 3, k * 3 + 3));
        } else if (run.isNotEmpty) {
          if (run.length >= 6) out.add(s.like(run));
          run = <double>[];
        }
      }
      if (run.length >= 6) out.add(s.like(run));
    }
    if (!changed) {
      // la gomme sur une zone remplie l'efface
      final fills = store.ink(widget.pageKey).fills;
      final n = fills.length;
      fills.removeWhere((f) => f.contains(o));
      if (fills.length != n) setState(() => _version++);
    }
    if (changed) {
      strokes
        ..clear()
        ..addAll(out);
      final from = desk.inkFrom[widget.pageKey];
      if (from != null && from > strokes.length) desk.inkFrom[widget.pageKey] = strokes.length;
      setState(() => _version++);
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final desk = DeskScope.of(context);
    final pal = Pal.byId(store.theme);
    final strokes = store.inks[widget.pageKey]?.strokes ?? const <Stroke>[];
    Stroke? preview = _cur != null && (_cur!.soft || nibOf(_cur!.tool).multiply) ? _cur : null;
    if (_shapeA != null && _shapeB != null) {
      final parts = shapePoints(desk.shape, _shapeA!, _shapeB!);
      preview = Stroke(color: desk.penColor, width: desk.widthOf('feutre'), tool: 'feutre', pts: [for (final o in parts.first) ...[o.dx, o.dy, 0.5]]);
    }
    final active = desk.mode == Mode.pen;
    // assez fin pour l'écran au zoom actuel, sans créer d'image démesurée
    final ratio = (MediaQuery.devicePixelRatioOf(context) * PageScale.of(context) * ZoomScale.of(context) * 1.4).clamp(1.5, 5.0);
    final box = active && desk.tool == 'lasso' ? desk.selBox(widget.pageKey) : null;
    final axis = active ? _axis(store, desk) : null;
    final hidden = active && desk.hideInk && _cur == null;
    final trim = active && !hidden && _cur == null ? _trim(desk, strokes) : const <Stroke>[];
    return Stack(clipBehavior: Clip.none, children: [
      Positioned.fill(
        child: IgnorePointer(
          ignoring: !active,
          child: Listener(
            behavior: HitTestBehavior.opaque,
            onPointerDown: (e) => _down(e, store, desk),
            onPointerMove: (e) => _move(e, store, desk),
            onPointerUp: (e) => _up(e, store, desk),
            onPointerCancel: (e) => _up(e, store, desk),
            child: RepaintBoundary(
              child: CustomPaint(
                painter: InkPainter(hidden ? const [] : strokes, preview, _version + strokes.length,
                    twin: preview == null || axis == null ? null : mirrored(preview, axis),
                    fills: hidden ? const [] : store.inks[widget.pageKey]?.fills ?? const [], selBox: box, lasso: _lasso, accent: pal.acc, dark: pal.dark, cache: hidden || (_erasing || _drag.isNotEmpty) && !strokes.any((s) => s.soft || s.seam || s.clip != null) ? null : _img, ratio: ratio, loose: trim.length, grips: trim.isEmpty ? const [] : _grips(trim.first)),
                size: Size.infinite,
              ),
            ),
          ),
        ),
      ),
      Positioned.fill(
        child: IgnorePointer(child: RepaintBoundary(child: CustomPaint(painter: _LivePainter(() => _cur, () => aheadOf(_tail), pal.dark, axis, _live), size: Size.infinite))),
      ),
      if (axis != null && desk.focusPage == widget.pageKey) Positioned(left: axis - 1, top: 0, bottom: 0, width: 2, child: IgnorePointer(child: CustomPaint(painter: _AxisPainter(pal.acc)))),
      if (box != null && _drag.isEmpty)
        Positioned(
          left: max(0.0, box.left - 8),
          top: max(0.0, box.top - 58),
          child: _SelBar(page: widget.pageKey),
        ),
    ]);
  }
}

/// L'axe du miroir, en pointillé.
class _AxisPainter extends CustomPainter {
  final Color c;
  _AxisPainter(this.c);
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = c.withValues(alpha: .7)
      ..strokeWidth = 1.4
      ..strokeCap = StrokeCap.round;
    for (var y = 4.0; y < size.height; y += 11) {
      canvas.drawLine(Offset(size.width / 2, y), Offset(size.width / 2, y + 3.5), p);
    }
  }

  @override
  bool shouldRepaint(_AxisPainter o) => o.c != c;
}

/// Actions sur la sélection au lasso.
class _SelBar extends StatelessWidget {
  final String page;
  const _SelBar({required this.page});
  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final desk = DeskScope.of(context);
    final pal = Pal.byId(store.theme);
    Widget b(IconData i, String tip, VoidCallback f) => IconButton(tooltip: tip, onPressed: f, icon: Icon(i, size: 20, color: Colors.white), visualDensity: VisualDensity.compact);
    return Material(
      color: pal.ink.withValues(alpha: 0.9),
      borderRadius: BorderRadius.circular(999),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        b(Icons.palette_outlined, 'Couleur', () async {
          final c = await pickColor(context, store, title: 'Couleur de la sélection');
          if (c == null) return;
          store.snapshot(page);
          for (final s in desk.sel) {
            s.color = c;
            invalidateStroke(s);
          }
          await store.touchInk(page);
        }),
        b(Icons.copy_rounded, 'Dupliquer', () async {
          store.snapshot(page);
          final copies = [
            for (final s in desk.sel)
              s.like([for (var i = 0; i < s.pts.length; i++) s.pts[i] + (i % 3 == 2 ? 0 : 24)])..moveClip(1, 24, 1, 24)
          ];
          store.ink(page).strokes.addAll(copies);
          desk.setSel(page, copies);
          await store.touchInk(page);
        }),
        b(Icons.delete_outline_rounded, 'Supprimer', () async {
          store.snapshot(page);
          store.ink(page).strokes.removeWhere((s) => desk.sel.contains(s));
          desk.clearSel();
          await store.touchInk(page);
        }),
        b(Icons.close_rounded, 'Fermer', desk.clearSel),
      ]),
    );
  }
}

// ---------------------------------------------------------------- la trousse
class PenBar extends StatelessWidget {
  final VoidCallback? onRecognize;
  final bool atelier; // carnet de création : tissus, silhouettes, calques d'images
  final VoidCallback? onVariant;
  const PenBar({super.key, this.onRecognize, this.atelier = false, this.onVariant});

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final desk = DeskScope.of(context);
    final pal = Pal.byId(store.theme);
    Widget pen(Nib n) {
      final on = desk.tool == n.id;
      return Tooltip(
        message: n.name,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque, // toute la case du stylo répond, pas seulement le dessin
          onTap: () => desk.setTool(n.id),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 140),
            transform: Matrix4.translationValues(0, on ? -8 : 0, 0),
            padding: EdgeInsets.symmetric(horizontal: atelier ? 1.5 : 3),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              CustomPaint(size: const Size(24, 46), painter: _NibIcon(n.id, Color(desk.penColor), pal.line)),
              Text(atelier ? const {'bille': 'Bille', 'gel': 'Gel'}[n.id] ?? n.name : n.name, style: body(9.5, on ? pal.ink : pal.soft, w: FontWeight.w800)),
            ]),
          ),
        ),
      );
    }

    Widget tool(String id, IconData icon, String name, {VoidCallback? onTap, bool? lit}) {
      final on = lit ?? desk.tool == id;
      return Tooltip(
        message: name,
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap ?? () => desk.setTool(id),
          child: Container(
            padding: EdgeInsets.symmetric(horizontal: atelier ? 4 : 7, vertical: 5),
            decoration: BoxDecoration(color: on ? pal.tint : Colors.transparent, borderRadius: BorderRadius.circular(12)),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Icon(icon, size: 21, color: pal.ink),
              Text(name, style: body(9.5, pal.soft, w: FontWeight.w800)),
            ]),
          ),
        ),
      );
    }

    final sewing = Desk.isSeam(desk.tool);
    final hanging = const {'volant', 'dentelle', 'frange'}.contains(desk.tool); // course plus fine pour les petites tailles
    final color = sewing ? desk.seamColor(desk.tool) : desk.penColor;
    final design = [
      tool('pot', Icons.format_color_fill_rounded, 'Remplir'),
      tool('dedans', Icons.filter_center_focus_rounded, 'Dedans', lit: desk.inside, onTap: desk.toggleInside),
      if (atelier)
        Builder(
          builder: (context) => tool('couture', Icons.gesture_rounded, 'Couture', lit: sewing, onTap: () => _pickSeam(context, desk, pal)),
        ),
      if (atelier) tool('pick', Icons.touch_app_outlined, 'Retoucher'),
      tool('miroir', Icons.flip_rounded, 'Miroir', lit: desk.mirror, onTap: desk.toggleMirror),
      if (atelier) ...[
        tool('calques', Icons.layers_outlined, 'Calques', lit: desk.panel == 'calques', onTap: () => desk.togglePanel('calques')),
        tool('sil', Icons.accessibility_new_rounded, 'Silhouette', lit: desk.panel == 'sil', onTap: () => desk.togglePanel('sil')),
        if (onVariant != null) tool('variante', Icons.copy_all_rounded, 'Décliner', onTap: onVariant),
        tool('gomme', Icons.auto_fix_normal_outlined, 'Gomme'),
      ],
    ];
    final soften = [tool('flou', Icons.blur_on_rounded, 'Flou'), tool('estompe', Icons.swipe_outlined, 'Estompe')];
    final colors = store.settings.palette;
    final soft = softNibs.any((n) => n.id == desk.tool);
    final isPen = soft || sewing || nibs.any((n) => n.id == desk.tool) || desk.tool == 'forme';
    return Material(
      color: pal.card,
      elevation: 3,
      shadowColor: Colors.black26,
      borderRadius: BorderRadius.circular(22),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
        child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          if (atelier) ...[...design, ...soften, _sep(pal)], // en création, ces outils passent devant
          for (final n in nibs) pen(n),
          _sep(pal),
          Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              for (final c in colors.take(10))
                GestureDetector(
                  onTap: () => desk.setColor(c),
                  child: Container(
                    width: 24,
                    height: 24,
                    margin: const EdgeInsets.only(right: 5),
                    decoration: BoxDecoration(
                      color: Color(c),
                      shape: BoxShape.circle,
                      border: Border.all(color: color == c ? pal.ink : pal.line, width: color == c ? 2.5 : 1.2),
                    ),
                  ),
                ),
              GestureDetector(
                onTap: () async {
                  final c = await pickColor(context, store, title: 'Couleur du stylo');
                  if (c != null) desk.setColor(c);
                },
                child: Container(
                  width: 24,
                  height: 24,
                  decoration: const BoxDecoration(shape: BoxShape.circle, gradient: SweepGradient(colors: [Colors.red, Colors.yellow, Colors.green, Colors.cyan, Colors.blue, Colors.purple, Colors.red])),
                ),
              ),
            ]),
            if (!atelier && desk.tool == 'placer' && store.guide(desk.focusPage) != null)
              Builder(builder: (context) {
                final g = store.guide(desk.focusPage)!;
                final big = const ['dessin', 'lettrage', 'image'].contains(g.type);
                return SizedBox(
                  width: 290,
                  height: 30,
                  child: Row(children: [
                    Text('TAILLE DU CALQUE', style: body(9.5, pal.soft, w: FontWeight.w800)),
                    Expanded(
                      child: Slider(
                        value: big ? g.size.clamp(40, 500) : g.spacing.clamp(0.5, 2.5),
                        min: big ? 40 : 0.5,
                        max: big ? 500 : 2.5,
                        activeColor: pal.acc,
                        onChanged: (v) {
                          if (big) {
                            g.size = v;
                          } else {
                            g.spacing = v;
                          }
                          store.refresh();
                        },
                        onChangeEnd: (_) => store.touchGuide(g),
                      ),
                    ),
                  ]),
                );
              }),
            if (isPen || desk.tool == 'gomme')
              SizedBox(
                width: 380, // toujours la même largeur : les stylos ne bougent pas quand on en change
                height: 30,
                child: Row(children: [
                  Text(desk.tool == 'gomme' ? 'GOMME' : hanging ? 'HAUTEUR' : soft ? 'TAILLE' : 'ÉPAISSEUR', style: body(9.5, pal.soft, w: FontWeight.w800)),
                  Expanded(
                    child: Slider(
                      value: desk.tool == 'gomme' ? desk.eraserSize : hanging ? sqrt(min(500, desk.widthOf(desk.tool))) : desk.widthOf(desk.tool == 'forme' ? 'feutre' : desk.tool),
                      min: soft ? 8 : hanging ? 2.5 : desk.tool == 'gomme' ? 4 : 0.8,
                      // course courte pour les stylos fins : le réglage est plus précis
                      max: soft ? 110 : desk.tool == 'gomme' ? 40 : sewing && nibOf(desk.tool).width >= 5 ? (hanging ? sqrt(500) : 70) : (desk.tool == 'forme' || nibOf(desk.tool).width >= 5 ? 30 : 10),
                      activeColor: pal.acc,
                      onChanged: (v) => desk.tool == 'gomme' ? desk.setEraser(v) : desk.setWidth(desk.tool == 'forme' ? 'feutre' : desk.tool, hanging ? v * v : v),
                    ),
                  ),
                  if (soft) ...[
                    Text('FORCE', style: body(9.5, pal.soft, w: FontWeight.w800)),
                    Expanded(child: Slider(value: desk.force, min: 5, max: 100, activeColor: pal.acc, onChanged: desk.setForce)),
                  ],
                  if (nibOf(desk.tool).beveled) ...[
                    Text('ANGLE', style: body(9.5, pal.soft, w: FontWeight.w800)),
                    Expanded(
                      child: Slider(value: desk.nibAngle, min: 0, max: 90, divisions: 18, activeColor: pal.acc, onChanged: desk.setNibAngle),
                    ),
                    Transform.rotate(
                      angle: -desk.nibAngle * pi / 180,
                      child: Container(width: 22, height: max(3, 22 * nibOf(desk.tool).flat), decoration: BoxDecoration(color: Color(desk.penColor), borderRadius: BorderRadius.circular(99))),
                    ),
                    SizedBox(width: 34, child: Text(' ${desk.nibAngle.round()}°', style: body(10, pal.ink))),
                  ],
                  if (desk.tool == 'gomme')
                    ChoiceChip(
                      visualDensity: VisualDensity.compact,
                      label: Text(desk.eraseWhole ? 'trait entier' : 'précise', style: body(10, pal.ink)),
                      selected: true,
                      onSelected: (_) => desk.toggleEraseWhole(),
                    ),
                ]),
              ),
          ]),
          _sep(pal),
          if (!atelier) ...design,
          if (!atelier) tool('gomme', Icons.auto_fix_normal_outlined, 'Gomme'),
          if (!atelier) ...soften,
          tool('lasso', Icons.gesture_rounded, 'Lasso'),
          tool('forme', _shapeIcon(desk.shape), 'Formes', onTap: () {
            if (desk.tool == 'forme') {
              const order = ['ligne', 'rect', 'ovale', 'fleche'];
              desk.setShape(order[(order.indexOf(desk.shape) + 1) % order.length]);
            } else {
              desk.setTool('forme');
            }
          }),
          if (!atelier) tool('calque', Icons.layers_outlined, 'Calque', onTap: () => showGuideSheet(context, desk.focusPage)),
          if (!atelier && hasGuide(store, desk.focusPage)) tool('placer', Icons.open_with_rounded, 'Placer'),
          if (!atelier && hasGuide(store, desk.focusPage))
            tool('oeil', store.guide(desk.focusPage)!.visible ? Icons.visibility_outlined : Icons.visibility_off_outlined, store.guide(desk.focusPage)!.visible ? 'Cacher' : 'Montrer',
                onTap: () => toggleGuide(store, desk.focusPage)),
          tool('undo', Icons.undo_rounded, 'Annuler', onTap: () {
            if (store.canUndo) store.undo();
          }),
          if (onRecognize != null)
            tool('auto', desk.autoText ? Icons.text_fields_rounded : Icons.gesture_rounded, desk.autoText ? 'Écriture → texte' : 'Écriture libre', onTap: desk.toggleAutoText),
        ]),
      ),
    );
  }

  /// Les finitions de couture, en vrai : on en choisit une, puis on la trace comme un trait.
  Future<void> _pickSeam(BuildContext context, Desk desk, Pal pal) async {
    final box = context.findRenderObject() as RenderBox;
    final o = box.localToGlobal(Offset(0, box.size.height + 14));
    final w = min(MediaQuery.sizeOf(context).width - 24, 516.0);
    final id = await showDialog<String>(
      context: context,
      barrierColor: Colors.transparent,
      builder: (context) => Stack(children: [
        Positioned(
          left: o.dx.clamp(12, max(12, MediaQuery.sizeOf(context).width - w - 12)),
          top: o.dy,
          width: w,
          child: Material(
            color: pal.card,
            elevation: 8,
            borderRadius: BorderRadius.circular(22),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                Wrap(spacing: 8, runSpacing: 8, children: [
                  for (final (id, name, size, _) in seams)
                    InkWell(
                      key: ValueKey('seam-$id'),
                      borderRadius: BorderRadius.circular(14),
                      onTap: () => Navigator.pop(context, id),
                      child: Container(
                        width: (w - 28 - 16) / 3,
                        padding: const EdgeInsets.fromLTRB(6, 6, 6, 5),
                        decoration: BoxDecoration(
                          color: pal.tint.withValues(alpha: .45),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: desk.tool == id ? pal.acc : Colors.transparent, width: 2),
                        ),
                        child: Column(children: [
                          CustomPaint(size: const Size(double.infinity, 40), painter: SeamPainter(id, size, Color(desk.seamColor(id)))),
                          const SizedBox(height: 3),
                          Text(name, style: body(11.5, pal.ink, w: FontWeight.w700)),
                        ]),
                      ),
                    ),
                ]),
                const SizedBox(height: 10),
                Text('Trace une ligne : elle devient la finition. Pour un volant, une dentelle ou des franges, tire ensuite la poignée du bas (hauteur, ou l’autre côté) et celle du coin (évasement).', style: body(11.5, pal.soft)),
              ]),
            ),
          ),
        ),
      ]),
    );
    if (id != null) desk.setTool(id);
  }

  IconData _shapeIcon(String s) => switch (s) {
        'rect' => Icons.crop_square_rounded,
        'ovale' => Icons.circle_outlined,
        'fleche' => Icons.north_east_rounded,
        _ => Icons.horizontal_rule_rounded,
      };

  Widget _sep(Pal pal) => Container(width: 1.5, height: 46, color: pal.line, margin: const EdgeInsets.symmetric(horizontal: 12));
}

class _NibIcon extends CustomPainter {
  final String id;
  final Color color, line;
  _NibIcon(this.id, this.color, this.line);
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final body = RRect.fromLTRBR(w * .2, 14, w * .8, size.height, const Radius.circular(5));
    canvas.drawRRect(body, Paint()..color = Colors.white);
    canvas.drawRRect(body, Paint()
      ..style = PaintingStyle.stroke
      ..color = line
      ..strokeWidth = 1.5);
    final tip = Path();
    switch (id) {
      case 'surligneur':
        tip.addRect(Rect.fromLTRB(w * .25, 2, w * .75, 15));
        break;
      case 'aquarelle':
        tip.addOval(Rect.fromLTRB(w * .22, 0, w * .78, 17));
        break;
      case 'pinceau':
        tip.moveTo(w * .2, 15);
        tip.quadraticBezierTo(w * .5, -6, w * .8, 15);
        break;
      case 'feutre':
        tip.addRRect(RRect.fromLTRBR(w * .3, 3, w * .7, 15, const Radius.circular(6)));
        break;
      case 'plume':
        tip.moveTo(w * .2, 15);
        tip.lineTo(w * .5, 0);
        tip.lineTo(w * .8, 15);
        break;
      default:
        tip.moveTo(w * .22, 15);
        tip.lineTo(w * .5, 1);
        tip.lineTo(w * .78, 15);
    }
    tip.close();
    final c = id == 'surligneur' ? color.withValues(alpha: 0.6) : (id == 'crayon' ? const Color(0xFF9A8F8A) : color);
    canvas.drawPath(tip, Paint()..color = c);
    canvas.drawRect(Rect.fromLTRB(w * .2, 22, w * .8, 27), Paint()..color = c.withValues(alpha: 0.85));
  }

  @override
  bool shouldRepaint(_NibIcon o) => o.color != color || o.id != id;
}

/// Le zoom en cours (une fois le geste fini), pour dessiner l'encre à la bonne finesse.
class ZoomScale extends InheritedWidget {
  final double scale;
  const ZoomScale({super.key, required this.scale, required super.child});
  static double of(BuildContext c) => c.dependOnInheritedWidgetOfExactType<ZoomScale>()?.scale ?? 1;
  @override
  bool updateShouldNotify(ZoomScale old) => old.scale != scale;
}

/// Zoom à deux doigts, toujours disponible, sans que la main posée fasse bouger la page :
/// - rien tant que le stylet écrit ou se trouve près de l'écran ;
/// - rien s'il y a plus de deux contacts (une paume en fait souvent plusieurs) ;
/// - il faut un vrai geste : deux doigts qui s'écartent, se rapprochent ou glissent nettement.
class ZoomBox extends StatefulWidget {
  final Widget child;
  final bool enabled;
  final bool oneFinger; // une fois zoomé, un seul doigt suffit pour déplacer (hors écriture)
  final ValueChanged<double>? onPan; // deux doigts qui glissent sans zoom : faire défiler la feuille
  const ZoomBox({super.key, required this.child, this.enabled = true, this.oneFinger = false, this.onPan});

  /// Un zoom est en place, ou vient d'avoir lieu : un glissement n'est pas un changement de page.
  static bool busy = false;
  @override
  State<ZoomBox> createState() => _ZoomBoxState();
}

class _ZoomBoxState extends State<ZoomBox> {
  final Map<int, Offset> _t = {}, _t0 = {}; // contacts suivis : position, départ
  bool _dead = false; // ce groupe de contacts est ignoré jusqu'à ce que tout soit levé
  bool _on = false; // geste reconnu
  double _s = 1, _s0 = 1, _d0 = 1, _settled = 1;
  Offset _o = Offset.zero, _o0 = Offset.zero, _f0 = Offset.zero, _last = Offset.zero;
  Size _size = Size.zero;

  @override
  void dispose() {
    ZoomBox.busy = false;
    super.dispose();
  }

  void _pen(bool down) {
    PenGuard.down = down;
    PenGuard.seen();
    _ignore();
  }

  void _ignore() {
    if (_t.isEmpty) return;
    _dead = true;
    _end();
  }

  void _clamp() {
    _s = _s.clamp(1.0, 5.0);
    _o = Offset(_o.dx.clamp(_size.width - _size.width * _s, 0.0), _o.dy.clamp(_size.height - _size.height * _s, 0.0));
  }

  (double, Offset) _pair(Map<int, Offset> m) {
    final l = m.values.toList();
    return l.length < 2 ? (1, l.first) : (max((l[0] - l[1]).distance, 1.0), (l[0] + l[1]) / 2);
  }

  void _begin() {
    final (d, f) = _pair(_t);
    _on = true;
    _s0 = _s;
    _o0 = _o;
    _d0 = d;
    _f0 = f;
    _last = f;
  }

  void _end() {
    if (!_on) return;
    _on = false;
    if (_s < 1.04) _reset();
    if (_settled != _s) setState(() => _settled = _s);
  }

  void _reset() => setState(() {
        _s = _settled = 1;
        _o = Offset.zero;
        ZoomBox.busy = false;
      });

  @override
  void didUpdateWidget(ZoomBox old) {
    super.didUpdateWidget(old);
    if (!widget.enabled && _s != 1) {
      _s = _settled = 1;
      _o = Offset.zero;
      ZoomBox.busy = false;
    }
  }

  void _down(PointerDownEvent e) {
    if (isPen(e)) _pen(true);
    if (e.kind != PointerDeviceKind.touch) return;
    if (_t.isEmpty) {
      _dead = false;
      if (_s == 1) ZoomBox.busy = false;
    }
    if (_on) _end();
    _t[e.pointer] = e.localPosition;
    for (final k in _t.keys) {
      _t0[k] = _t[k]!;
    }
    if (!widget.enabled || PenGuard.near || _t.length > 2) _dead = true;
  }

  void _move(PointerMoveEvent e) {
    if (!_t.containsKey(e.pointer)) return;
    _t[e.pointer] = e.localPosition;
    if (_dead) return;
    final two = _t.length == 2;
    if (!two && !(widget.oneFinger && _s > 1)) return;
    if (!_on) {
      final (d0, f0) = _pair(_t0);
      final (d, f) = _pair(_t);
      if ((d - d0).abs() < 18 && (f - f0).distance < 18) return;
      _begin();
      ZoomBox.busy = true;
      return;
    }
    final (d, f) = _pair(_t);
    if (_s == 1 && two && (d / _d0 - 1).abs() < .08) widget.onPan?.call(f.dy - _last.dy);
    _last = f;
    setState(() {
      final c = (_f0 - _o0) / _s0;
      if (two) _s = (_s0 * d / _d0).clamp(1.0, 5.0);
      _o = f - c * _s;
      _clamp();
    });
  }

  void _up(PointerEvent e) {
    if (isPen(e)) _pen(false);
    if (_t.remove(e.pointer) == null) return;
    _t0.remove(e.pointer);
    _end();
    if (_t.isNotEmpty) _dead = true; // le doigt qui reste ne doit rien déplacer
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, box) {
      _size = box.biggest;
      return Stack(children: [
        Listener(
          behavior: HitTestBehavior.translucent,
          onPointerHover: (e) {
            if (!isPen(e)) return;
            PenGuard.seen();
            _ignore(); // la main déjà posée cesse d'agir dès que le stylet approche
          },
          onPointerDown: _down,
          onPointerMove: _move,
          onPointerUp: _up,
          onPointerCancel: _up,
          child: ClipRect(
            child: Transform(
              transform: Matrix4.identity()
                ..translate(_o.dx, _o.dy)
                ..scale(_s, _s),
              child: ZoomScale(scale: _settled, child: widget.child),
            ),
          ),
        ),
        if (_s > 1.01)
          Positioned(
            right: 12,
            bottom: 12,
            child: ActionChip(
              tooltip: 'Revenir à la page entière',
              avatar: const Icon(Icons.zoom_out_map_rounded, size: 18),
              label: Text('${(_s * 100).round()} %'),
              onPressed: _reset,
            ),
          ),
      ]);
    });
  }
}
