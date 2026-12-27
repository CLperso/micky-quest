import 'dart:math';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import 'canvas.dart';
import 'ink.dart';
import 'model.dart';
import 'store.dart';
import 'theme.dart';

/// Plusieurs éléments d'une page pris ensemble : stickers, cadres, textes, traits et couleurs versées.
class Group {
  final String page;
  final Set<String> decos;
  final List<Stroke> strokes;
  final List<Fill> fills;
  Group(this.page, {Set<String>? decos, List<Stroke>? strokes, List<Fill>? fills})
      : decos = decos ?? {},
        strokes = strokes ?? [],
        fills = fills ?? [];

  /// Tout ce qu'il y a sur la page.
  factory Group.all(Store store, String page) {
    final ink = store.inks[page];
    return Group(page, decos: {for (final d in store.pageDecos(page)) d.id}, strokes: [...?ink?.strokes], fills: [...?ink?.fills]);
  }

  /// Ce que le lasso [poly] entoure presque entièrement.
  factory Group.inside(Store store, String page, List<Offset> poly) {
    final lasso = Path()..addPolygon(poly, true);
    bool most(Iterable<Offset> l) {
      var n = 0, k = 0;
      for (final o in l) {
        n++;
        if (lasso.contains(o)) k++;
      }
      return n > 0 && k / n > .6;
    }

    final ink = store.inks[page];
    return Group(
      page,
      decos: {
        for (final d in store.pageDecos(page))
          if (most([for (final u in const [-.42, 0.0, .42]) for (final v in const [-.42, 0.0, .42]) _on(d, u, v)])) d.id,
      },
      strokes: [
        for (final s in ink?.strokes ?? const <Stroke>[])
          if (most([for (var i = 0; i + 1 < s.pts.length; i += 3) Offset(s.pts[i], s.pts[i + 1])])) s,
      ],
      fills: [
        for (final f in ink?.fills ?? const <Fill>[])
          if (most([for (var i = 0; i + 2 < f.runs.length; i += 9) Offset((f.runs[i + 1] + f.runs[i + 2]) / 2, f.runs[i].toDouble())])) f,
      ],
    );
  }

  bool get isEmpty => decos.isEmpty && strokes.isEmpty && fills.isEmpty;

  /// Le groupe sans ce qui n'est plus sur la page (annulé, effacé…).
  Group alive(Store store) {
    final ink = store.inks[page];
    return Group(
      page,
      decos: {for (final d in store.pageDecos(page)) if (decos.contains(d.id)) d.id},
      strokes: [for (final s in strokes) if (ink?.strokes.contains(s) ?? false) s],
      fills: [for (final f in fills) if (ink?.fills.contains(f) ?? false) f],
    );
  }

  Rect? box(Store store) {
    Rect? r;
    void add(Rect b) => r = r?.expandToInclude(b) ?? b;
    for (final id in decos) {
      final d = store.decos[id];
      if (d == null) continue;
      for (final u in const [-.5, .5]) {
        for (final v in const [-.5, .5]) {
          add(Rect.fromCenter(center: _on(d, u, v), width: 1, height: 1));
        }
      }
    }
    if (strokes.isNotEmpty) add(strokesBounds(strokes));
    for (final f in fills) {
      add(f.box);
    }
    return r;
  }
}

/// Un point de l'élément [d] ([u], [v] de -0,5 à 0,5), sur la page.
Offset _on(Deco d, double u, double v) {
  final x = u * d.w, y = v * d.h, c = cos(d.rot), s = sin(d.rot);
  return Offset(d.x + x * c - y * s, d.y + x * s + y * c);
}

/// Le groupe tel qu'il était au début du geste, pour l'étirer sans l'abîmer.
class Haul {
  final Group g;
  final Rect box;
  final List<(Deco, double, double, double, double)> _d;
  final List<(List<double>, List<double>, double, double)> _s;
  final List<Fill> _f;
  Haul(Store store, this.g, this.box)
      : _d = [for (final id in g.decos) if (store.decos[id] case final d?) (d, d.x, d.y, d.w, d.h)],
        _s = [for (final s in g.strokes) ([...s.pts], s.ct, s.drop, s.flare)],
        _f = [...g.fills];

  /// Agrandit de ([kx], [ky]) depuis le coin haut gauche, puis déplace de [by].
  void apply(Store store, double kx, double ky, Offset by) {
    final ax = box.left * (1 - kx) + by.dx, ay = box.top * (1 - ky) + by.dy;
    for (final (d, x, y, w, h) in _d) {
      d.x = (x * kx + ax).clamp(8.0, pageW - 8);
      d.y = (y * ky + ay).clamp(8.0, pageH - 8);
      final side = sin(d.rot).abs() > .7; // couché : sa largeur va de haut en bas
      final a = side ? ky : kx, b = side ? kx : ky;
      final ratio = w / max(1, h);
      if (const {'emoji', 'sticker', 'image', 'doodle', 'postit'}.contains(d.type) || d.type == 'kit' && ratio > .7 && ratio < 1.4) {
        final k = min(kx, ky); // une image ne se déforme pas
        d.w = max(8, w * k);
        d.h = max(8, h * k);
      } else {
        d.w = max(8, w * a);
        d.h = d.type == 'washi' && kx != ky ? h : max(6, h * b);
      }
      d.mod = nowMs();
    }
    for (final (i, (pts, ct, drop, flare)) in _s.indexed) {
      final s = g.strokes[i];
      s.pts = [for (var j = 0; j < pts.length; j++) switch (j % 3) { 0 => pts[j] * kx + ax, 1 => pts[j] * ky + ay, _ => pts[j] }];
      s.ct = ct;
      s.moveClip(kx, ax, ky, ay);
      s.drop = drop * ky;
      s.flare = flare * kx;
      invalidateStroke(s);
    }
    final all = store.inks[g.page]?.fills;
    for (final (i, f) in _f.indexed) {
      final n = f.moved(kx, ax, ky, ay);
      final at = all?.indexOf(g.fills[i]) ?? -1;
      if (at >= 0) all![at] = n;
      g.fills[i] = n;
    }
  }

  /// Jusqu'où on peut aller sans perdre le groupe hors de la page.
  Offset hold(Offset by) {
    final c = box.center;
    return Offset(by.dx.clamp(8 - c.dx, pageW - 8 - c.dx), by.dy.clamp(8 - c.dy, pageH - 8 - c.dy));
  }
}

/// Par-dessus la page : on entoure des éléments, puis on les déplace, les étire, les recolore ou les supprime ensemble.
class GroupLayer extends StatefulWidget {
  final String page;
  const GroupLayer({super.key, required this.page});
  @override
  State<GroupLayer> createState() => _GroupLayerState();
}

class _GroupLayerState extends State<GroupLayer> {
  final Set<int> _touches = {};
  int? _pointer;
  List<Offset>? _lasso;
  String _what = ''; // move, both, tall, wide
  Offset _from = Offset.zero;
  Haul? _haul;
  bool _moved = false;

  Group? _group(Store store, Desk desk) {
    final g = desk.group;
    if (g == null || g.page != widget.page) return null;
    final a = g.alive(store);
    return a.isEmpty ? null : a;
  }

  Map<String, Offset> _handles(Rect b) => {'both': b.bottomRight, 'tall': b.bottomCenter, 'wide': b.centerRight};

  Rect _frame(Rect b) {
    final r = b.inflate(8);
    return Rect.fromLTRB(max(4, r.left), max(4, r.top), min(pageW - 4, r.right), min(pageH - 4, r.bottom));
  }

  void _down(PointerDownEvent e, Store store, Desk desk) {
    if (e.kind == PointerDeviceKind.touch) {
      if (desk.mode == Mode.pen && (store.settings.stylusOnly || PenGuard.near)) return;
      _touches.add(e.pointer);
      if (_touches.length > 1) {
        // deux doigts : c'est un zoom
        _stop(store, desk);
        return;
      }
    }
    if (_pointer != null) return;
    _pointer = e.pointer;
    _from = e.localPosition;
    _moved = false;
    desk.focus(widget.page);
    final g = _group(store, desk);
    final b = g?.box(store);
    if (g != null && b != null) {
      final f = _frame(b);
      _what = _handles(f).entries.where((h) => (h.value - _from).distance < 24).firstOrNull?.key ?? (f.contains(_from) ? 'move' : '');
      if (_what.isNotEmpty) {
        desk.group = g;
        _haul = Haul(store, g, b);
        return;
      }
    }
    _what = '';
    setState(() => _lasso = [_from]);
  }

  void _move(PointerMoveEvent e, Store store, Desk desk) {
    if (e.pointer != _pointer) return;
    final by = e.localPosition - _from;
    if (!_moved && by.distance < 5) return;
    final h = _haul;
    if (h == null) {
      _moved = true;
      if (_lasso != null) setState(() => _lasso!.add(e.localPosition));
      return;
    }
    if (!_moved) {
      _moved = true;
      store.snapshot(widget.page);
      desk.hauling = true;
    }
    double k(double d, double size) => max(.12, (size + d) / max(20, size));
    final kx = k(by.dx, h.box.width), ky = k(by.dy, h.box.height);
    switch (_what) {
      case 'move':
        h.apply(store, 1, 1, h.hold(by));
      case 'both':
        final u = max(.12, 1 + (by.dx * h.box.width + by.dy * h.box.height) / max(400, h.box.width * h.box.width + h.box.height * h.box.height));
        h.apply(store, u, u, Offset.zero);
      case 'tall':
        h.apply(store, 1, ky, Offset.zero);
      case 'wide':
        h.apply(store, kx, 1, Offset.zero);
    }
    store.refresh();
  }

  Future<void> _up(PointerEvent e, Store store, Desk desk) async {
    _touches.remove(e.pointer);
    if (e.pointer != _pointer) return;
    final lasso = _lasso, hauled = _haul != null && _moved, tapped = !_moved && e is PointerUpEvent;
    _stop(store, desk);
    if (hauled) {
      await _save(store);
    } else if (tapped) {
      _tap(_from, store, desk);
    } else if (lasso != null && lasso.length > 3) {
      final g = Group.inside(store, widget.page, lasso);
      desk.grab(g.isEmpty ? null : g);
    }
  }

  void _stop(Store store, Desk desk) {
    _pointer = null;
    _haul = null;
    if (desk.hauling) {
      desk.hauling = false;
      store.refresh();
    }
    setState(() => _lasso = null);
  }

  /// Un toucher ajoute un élément au groupe, ou l'en retire.
  void _tap(Offset o, Store store, Desk desk) {
    final g = _group(store, desk) ?? Group(widget.page);
    final near = (store.inks[widget.page]?.strokes ?? const <Stroke>[]).reversed.where((s) {
      for (var i = 0; i + 1 < s.pts.length; i += 3) {
        if ((Offset(s.pts[i], s.pts[i + 1]) - o).distance < 10 + s.width / 2) return true;
      }
      return false;
    }).firstOrNull;
    if (near != null) {
      if (!g.strokes.remove(near)) g.strokes.add(near);
      return desk.grab(g.isEmpty ? null : g);
    }
    for (final d in store.pageDecos(widget.page).reversed) {
      final v = o - Offset(d.x, d.y), c = cos(-d.rot), s = sin(-d.rot);
      if ((v.dx * c - v.dy * s).abs() > d.w / 2 + 4 || (v.dx * s + v.dy * c).abs() > d.h / 2 + 4) continue;
      if (!g.decos.remove(d.id)) g.decos.add(d.id);
      return desk.grab(g.isEmpty ? null : g);
    }
    desk.grab(null);
  }

  Future<void> _save(Store store) async {
    await store.touchInk(widget.page);
    await store.commit();
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final desk = DeskScope.of(context);
    if (!desk.grouping) return const SizedBox();
    final pal = Pal.byId(store.theme);
    final g = _group(store, desk);
    final b = g?.box(store);
    final f = b == null ? null : _frame(b);
    // la barre se met au-dessus du groupe, sinon dessous, sinon dedans
    final top = f == null ? 0.0 : f.top > 70 ? f.top - 64 : f.bottom < pageH - 84 ? f.bottom + 22 : 14.0;
    return Stack(clipBehavior: Clip.none, children: [
      Positioned.fill(
        child: RawGestureDetector(
          // la feuille ne défile pas pendant qu'on entoure
          gestures: {
            EagerGestureRecognizer: GestureRecognizerFactoryWithHandlers<EagerGestureRecognizer>(EagerGestureRecognizer.new, (_) {}),
          },
          behavior: HitTestBehavior.opaque,
          child: Listener(
            behavior: HitTestBehavior.opaque,
            onPointerDown: (e) => _down(e, store, desk),
            onPointerMove: (e) => _move(e, store, desk),
            onPointerUp: (e) => _up(e, store, desk),
            onPointerCancel: (e) => _up(e, store, desk),
            child: CustomPaint(painter: _GroupPainter(_lasso == null ? null : [..._lasso!], f, f == null ? const [] : _handles(f).values.toList(), pal.acc), size: Size.infinite),
          ),
        ),
      ),
      if (g != null && f != null && !desk.hauling)
        Positioned(
          left: (f.center.dx - 170).clamp(6, pageW - 346),
          top: top,
          width: 340,
          child: Center(child: _bar(g, store, desk, pal)),
        ),
      if (g == null && _lasso == null && desk.mode == Mode.deco && desk.focusPage == widget.page)
        Positioned(bottom: 14, left: 0, right: 0, child: Center(child: _bar(null, store, desk, pal))),
    ]);
  }

  Widget _bar(Group? g, Store store, Desk desk, Pal pal) {
    Widget b(IconData i, String tip, VoidCallback f) => IconButton(tooltip: tip, onPressed: f, icon: Icon(i, size: 23, color: Colors.white));
    final page = widget.page;
    return Material(
      color: pal.ink.withValues(alpha: .92),
      borderRadius: BorderRadius.circular(999),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        b(Icons.select_all_rounded, 'Tout sélectionner', () {
          final all = Group.all(store, page);
          desk.grab(all.isEmpty ? null : all);
        }),
        if (g != null) ...[
          b(Icons.palette_outlined, 'Couleur', () async {
            final c = await pickColor(context, store, title: 'Couleur de la sélection');
            if (c == null) return;
            store.snapshot(page);
            for (final s in g.strokes) {
              s.color = c;
              invalidateStroke(s);
            }
            // l'écriture d'abord ; s'il n'y en a pas, les éléments
            if (g.strokes.isEmpty) {
              for (final id in g.decos) {
                final d = store.decos[id]!;
                if (d.type == 'emoji') continue;
                d.style[d.type == 'sticker' || d.type == 'image' ? 'border' : 'color'] = c;
                d.mod = nowMs();
              }
            }
            await _save(store);
          }),
          b(Icons.copy_rounded, 'Dupliquer', () async {
            store.snapshot(page);
            final n = Group(page);
            var z = store.topZ(page);
            for (final d in store.pageDecos(page).where((d) => g.decos.contains(d.id)).toList()) {
              final c = d.copyTo(page, dx: 20, dy: 20)..z = z++;
              store.decos[c.id] = c;
              n.decos.add(c.id);
            }
            final ink = store.ink(page);
            for (final s in g.strokes) {
              n.strokes.add(s.like([for (var i = 0; i < s.pts.length; i++) s.pts[i] + (i % 3 == 2 ? 0 : 20)])..moveClip(1, 20, 1, 20));
            }
            n.fills.addAll([for (final f in g.fills) f.moved(1, 20, 1, 20)]);
            ink.strokes.addAll(n.strokes);
            ink.fills.addAll(n.fills);
            desk.grab(n);
            await _save(store);
          }),
          b(Icons.delete_outline_rounded, 'Supprimer', () async {
            store.snapshot(page);
            for (final id in g.decos) {
              store.decos[id]!
                ..del = true
                ..mod = nowMs();
            }
            store.inks[page]?.strokes.removeWhere(g.strokes.contains);
            store.inks[page]?.fills.removeWhere(g.fills.contains);
            desk.grab(null);
            await _save(store);
          }),
        ],
        b(Icons.close_rounded, 'Fermer', () => g == null || desk.mode == Mode.pen ? desk.stopGroup() : desk.grab(null)),
      ]),
    );
  }
}

class _GroupPainter extends CustomPainter {
  final List<Offset>? lasso;
  final Rect? frame;
  final List<Offset> handles;
  final Color accent;
  _GroupPainter(this.lasso, this.frame, this.handles, this.accent);
  @override
  void paint(Canvas canvas, Size size) {
    final line = Paint()
      ..color = accent
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8;
    void dashed(Path p) {
      for (final m in p.computeMetrics()) {
        for (var d = 0.0; d < m.length; d += 12) {
          canvas.drawPath(m.extractPath(d, min(d + 7, m.length)), line);
        }
      }
    }

    final l = lasso;
    if (l != null && l.length > 1) {
      canvas.drawPath(Path()..addPolygon(l, true), Paint()..color = accent.withValues(alpha: .08));
      dashed(Path()..addPolygon(l, false));
    }
    if (frame != null) {
      canvas.drawRRect(RRect.fromRectAndRadius(frame!, const Radius.circular(10)), Paint()..color = accent.withValues(alpha: .07));
      dashed(Path()..addRRect(RRect.fromRectAndRadius(frame!, const Radius.circular(10))));
      for (final (i, h) in handles.indexed) {
        canvas.drawCircle(h, i == 0 ? 12 : 10, Paint()..color = i == 0 ? accent : Colors.white);
        canvas.drawCircle(h, i == 0 ? 12 : 10, Paint()
          ..color = i == 0 ? Colors.white : accent
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.4);
      }
    }
  }

  @override
  bool shouldRepaint(_GroupPainter o) => true;
}
