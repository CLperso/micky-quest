import 'dart:math';
import 'dart:ui' show Offset;

/// Redresser un trait quand on garde le stylet immobile : droite, cercle, ovale, ou la même courbe sans les
/// tremblements. Les angles marqués restent des angles. Null si le trait est trop court.
(String, List<Offset>)? tidy(List<Offset> raw) {
  final p = <Offset>[raw.first];
  for (final o in raw.skip(1)) {
    if ((o - p.last).distance >= 1.5) p.add(o);
  }
  var len = 0.0;
  for (var i = 1; i < p.length; i++) {
    len += (p[i] - p[i - 1]).distance;
  }
  if (p.length < 5 || len < 40) return null;
  final n = (len / 3).round().clamp(24, 240);
  final q = _even(p, len, n);
  final a = q.first, b = q.last;
  if (len < (b - a).distance * 1.12 && _bend(q, 0, n) <= max(3, len * .045)) return ('line', straight(a, b));

  final closed = (b - a).distance < max(14, len * .1);
  if (closed) {
    final e = _oval(q);
    if (e != null) return ('oval', e);
    // on referme, en répartissant l'écart sur tout le trait
    final gap = a - b;
    for (var i = 0; i <= n; i++) {
      q[i] += gap * (i / n);
    }
  }
  // les angles : là où la direction change d'un coup
  final k = max(4, n ~/ 22);
  double turn(int i) {
    Offset at(int j) => closed ? q[(j % n + n) % n] : q[j];
    final u = at(i) - at(i - k), v = at(i + k) - at(i);
    return (atan2(u.dx * v.dy - u.dy * v.dx, u.dx * v.dx + u.dy * v.dy)).abs();
  }

  final t = [for (var i = 0; i <= n; i++) !closed && (i < k || i > n - k) ? 0.0 : turn(i)];
  final cuts = <int>[0];
  for (var i = 1; i < n; i++) {
    if (t[i] < .92) continue; // 53°
    var top = true;
    for (var j = max(0, i - k); j <= min(n, i + k); j++) {
      if (t[j] > t[i] || t[j] == t[i] && j < i) top = false;
    }
    if (top && i - cuts.last >= k && n - i >= k) cuts.add(i);
  }
  cuts.add(n);
  final out = [...q];
  if (closed && cuts.length == 2 && t[0] < .92) {
    // une forme ronde sans angle : lissée tout autour
    final r = (n * .05).round().clamp(3, 12);
    for (var i = 0; i < n; i++) {
      out[i] = _mean((j) => q[((i + j) % n + n) % n], r);
    }
    out[n] = out[0];
    return ('curve', out);
  }
  for (var c = 1; c < cuts.length; c++) {
    final i0 = cuts[c - 1], i1 = cuts[c];
    final chord = (q[i1] - q[i0]).distance;
    if (_bend(q, i0, i1) <= max(2.5, chord * .05)) {
      for (var i = i0; i <= i1; i++) {
        out[i] = Offset.lerp(q[i0], q[i1], (i - i0) / (i1 - i0))!;
      }
      continue;
    }
    final r = ((i1 - i0) * .09).round().clamp(3, 16);
    var l = q.sublist(i0, i1 + 1);
    for (var pass = 0; pass < 2; pass++) {
      final m = l;
      // la fenêtre rétrécit vers les bouts : ils ne bougent pas
      l = [for (var i = 0; i < m.length; i++) _mean((j) => m[i + j], min(r, min(i, m.length - 1 - i)))];
    }
    out.setRange(i0, i1 + 1, l);
  }
  return ('curve', out);
}

/// Une droite de [a] à [b], mise d'aplomb si elle est presque horizontale ou verticale.
List<Offset> straight(Offset a, Offset b) {
  final d = b - a;
  const near = .07; // 4°
  if (d.dy.abs() < d.dx.abs() * near) b = Offset(b.dx, a.dy);
  if (d.dx.abs() < d.dy.abs() * near) b = Offset(a.dx, b.dy);
  final n = max(2, ((b - a).distance / 4).ceil());
  return [for (var i = 0; i <= n; i++) Offset.lerp(a, b, i / n)!];
}

List<Offset> _even(List<Offset> p, double len, int n) {
  final out = <Offset>[p.first];
  var i = 1;
  var done = 0.0;
  for (var k = 1; k < n; k++) {
    final want = len * k / n;
    while (i < p.length - 1 && done + (p[i] - p[i - 1]).distance < want) {
      done += (p[i] - p[i - 1]).distance;
      i++;
    }
    final seg = (p[i] - p[i - 1]).distance;
    out.add(Offset.lerp(p[i - 1], p[i], seg == 0 ? 0 : ((want - done) / seg).clamp(0.0, 1.0))!);
  }
  return out..add(p.last);
}

/// Le plus grand écart à la corde.
double _bend(List<Offset> q, int i0, int i1) {
  final d = q[i1] - q[i0];
  final l = d.distance;
  if (l < 1) return double.infinity;
  var m = 0.0;
  for (var i = i0; i <= i1; i++) {
    final v = q[i] - q[i0];
    m = max(m, (v.dx * d.dy - v.dy * d.dx).abs() / l);
  }
  return m;
}

Offset _mean(Offset Function(int j) at, int r) {
  var s = Offset.zero;
  var w = 0.0;
  for (var j = -r; j <= r; j++) {
    final g = exp(-2.0 * j * j / max(1, r * r));
    s += at(j) * g;
    w += g;
  }
  return s / w;
}

List<Offset>? _oval(List<Offset> q) {
  var c = Offset.zero;
  for (final o in q) {
    c += o / q.length.toDouble();
  }
  var xx = 0.0, yy = 0.0, xy = 0.0;
  for (final o in q) {
    final v = o - c;
    xx += v.dx * v.dx;
    yy += v.dy * v.dy;
    xy += v.dx * v.dy;
  }
  var ang = .5 * atan2(2 * xy, xx - yy);
  final quarter = (ang / (pi / 2)).round() * (pi / 2);
  if ((ang - quarter).abs() < .14) ang = quarter; // presque d'aplomb
  final u = Offset(cos(ang), sin(ang)), v = Offset(-sin(ang), cos(ang));
  double du(Offset o) => o.dx * u.dx + o.dy * u.dy;
  double dv(Offset o) => o.dx * v.dx + o.dy * v.dy;
  final pu = q.map(du), pv = q.map(dv);
  final u0 = pu.reduce(min), u1 = pu.reduce(max), v0 = pv.reduce(min), v1 = pv.reduce(max);
  var ra = (u1 - u0) / 2, rb = (v1 - v0) / 2;
  if (ra < 4 || rb < 4) return null;
  final mid = u * ((u0 + u1) / 2) + v * ((v0 + v1) / 2);
  for (final o in q) {
    final r = Offset(du(o - mid) / ra, dv(o - mid) / rb).distance;
    if (r < .84 || r > 1.16) return null;
  }
  if (max(ra, rb) / min(ra, rb) < 1.14) ra = rb = (ra + rb) / 2;
  final s = q.first - mid;
  final start = atan2(dv(s) / rb, du(s) / ra);
  final e = q[q.length ~/ 8] - mid;
  final way = sin(atan2(dv(e) / rb, du(e) / ra) - start) < 0 ? -1 : 1;
  const n = 90;
  return [
    for (var i = 0; i <= n; i++) mid + u * (ra * cos(start + way * 2 * pi * i / n)) + v * (rb * sin(start + way * 2 * pi * i / n)),
  ];
}
