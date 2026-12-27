import 'dart:math';

import 'package:flutter/material.dart';

import '../model.dart';
import '../store.dart';
import '../theme.dart';
import '../widgets.dart';
import 'tracks.dart';

/// La couleur d'un suivi, assez soutenue pour se lire sur le papier.
Color trackColor(Tracker t, Pal pal) {
  final c = HSLColor.fromColor(Color(t.color));
  return (pal.dark ? c.withLightness(max(c.lightness, .62)) : c.withLightness(min(c.lightness, .4 + c.saturation * .5)).withSaturation(min(1, c.saturation * 1.12))).toColor();
}

/// Les mots de 1 à 5 (ou de 0 à 3 pour les règles).
List<String> trackWords(Tracker t) => switch (t.id) {
      'mood' => moodNames,
      'energy' => const ['à plat', 'basse', 'moyenne', 'bonne', 'à fond'],
      'anxiety' => const ['calme', 'un peu', 'moyenne', 'tendue', 'très tendue'],
      'period' => const ['rien', 'léger', 'moyen', 'abondant'],
      _ => t.type == 'faces' ? moodNames : const ['1', '2', '3', '4', '5'],
    };

/// Une moyenne a plus de sens qu'un total pour le sommeil et les nombres.
bool _byMean(Tracker t) => t.id == 'sleep' || t.type == 'number';

/// Les réponses d'un toucher : (valeur, texte).
List<(num, String)> quickAnswers(Store store, Tracker t) {
  switch (t.type) {
    case 'faces':
    case 'scale':
      return [for (final (i, w) in trackWords(t).indexed) (i + 1, w)];
    case 'period':
      return [for (final (i, w) in trackWords(t).indexed) (i, w)];
    case 'yesno':
      return const [(1, 'oui'), (0, 'non')];
    case 'duration':
      if (t.id == 'sleep') return const [(300, '5 h ou −'), (360, '6 h'), (420, '7 h'), (480, '8 h'), (540, '9 h et +')];
      final g = store.goalOf(t);
      final step = g >= 120 ? 30 : 5;
      final v = {for (final k in const [1, 2, 3, 4]) max(step, (g * k / 3 / step).round() * step)}.toList();
      return [(0, 'rien'), for (final (i, m) in v.indexed) (m, i == v.length - 1 ? '${fmtMin(m)} et +' : fmtMin(m))];
    case 'number':
      final g = max(1, store.goalOf(t));
      final v = {for (final k in const [1, 2, 3, 4]) max(1, (g * k / 4).round())}.toList();
      return [(0, '0'), for (final (i, n) in v.indexed) (n, i == v.length - 1 ? '$n et +' : '$n')];
  }
  return const [];
}

// =====================================================================
// Page de gauche : les questions du jour, toutes sous les yeux
// =====================================================================
class DayQuestions extends StatelessWidget {
  final String day;
  const DayQuestions({super.key, required this.day});

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final all = store.activeTrackers;
    return SingleChildScrollView(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        PageTitle(id: 'suivi.L', over: '{jour} {n} {mois}', title: 'Ma journée', vars: dayVars(parseDay(day))),
        const SizedBox(height: 10),
        for (final t in all) _Question(key: ValueKey('q-${t.id}-$day'), day: day, t: t),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(onPressed: () => manageTrackers(context), icon: const Icon(Icons.add_rounded, size: 19), label: const Text('choisir mes suivis')),
        ),
      ]),
    );
  }
}

class _Question extends StatelessWidget {
  final String day;
  final Tracker t;
  const _Question({super.key, required this.day, required this.t});

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final pal = palOf(context);
    final col = trackColor(t, pal);
    final v = store.answer(day, t);
    final opts = quickAnswers(store, t);
    final free = t.type == 'number' || t.type == 'duration';
    // la réponse choisie ; « et + » et « ou − » prennent aussi ce qui dépasse
    var on = v == null ? -1 : opts.indexWhere((o) => o.$1 == v);
    if (on < 0 && v != null && free) on = v > opts.last.$1 ? opts.length - 1 : (v < opts.first.$1 ? 0 : -1);
    final exact = free && v != null && opts.every((o) => o.$1 != v);

    Future<void> set(num x) => store.setTval(day, t.id, t.type == 'yesno' ? x == 1 : x.toInt());

    Widget chip(String label, bool lit, VoidCallback f, {Key? key}) => InkWell(
          key: key,
          borderRadius: BorderRadius.circular(13),
          onTap: f,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 130),
            height: 40,
            alignment: Alignment.center,
            padding: const EdgeInsets.symmetric(horizontal: 4),
            decoration: BoxDecoration(color: lit ? col : pal.card, borderRadius: BorderRadius.circular(13), border: Border.all(color: lit ? col : pal.line, width: 1.6)),
            child: FittedBox(fit: BoxFit.scaleDown, child: Text(label, maxLines: 1, style: hand(20, lit ? (pal.dark ? pal.paper : Colors.white) : pal.ink))),
          ),
        );

    return Padding(
      padding: const EdgeInsets.only(bottom: 13),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => editTracker(context, t),
          child: Padding(padding: const EdgeInsets.only(bottom: 5), child: Text(t.name.trim().endsWith('?') ? t.name : '${t.name} ?', style: body(15.5, pal.ink, w: FontWeight.w800))),
        ),
        if (t.type == 'text')
          HandField(value: '${store.tval(day, t.id) ?? ''}', hint: '…', size: 23, maxLines: 3, onChanged: (x) => store.setTval(day, t.id, x))
        else
          Row(children: [
            for (final (i, o) in opts.indexed) ...[
              if (i > 0) const SizedBox(width: 6),
              Expanded(child: chip(o.$2, i == on && !exact, key: ValueKey('a-${t.id}-$i'), () => i == on && !exact ? store.clearTval(day, t.id) : set(o.$1))),
            ],
            if (free) ...[
              const SizedBox(width: 6),
              SizedBox(
                width: exact ? 74 : 34,
                child: chip(exact ? _say(t, v.toDouble()) : '…', exact, () async {
                  final x = await _askExact(context, t, (v ?? store.goalOf(t)).toInt(), col, store.goalOf(t));
                  if (x != null) await set(x);
                }),
              ),
            ],
          ]),
      ]),
    );
  }
}

String _say(Tracker t, double v) {
  if (t.type == 'duration') return fmtMin(v.round());
  final s = v == v.roundToDouble() ? '${v.round()}' : v.toStringAsFixed(1).replaceAll('.', ',');
  return t.unit.isEmpty ? s : '$s ${t.unit}';
}

/// Une valeur précise, au curseur.
Future<int?> _askExact(BuildContext context, Tracker t, int from, Color col, int goal) {
  final step = t.type != 'duration' ? 1 : (goal >= 120 ? 15 : 5);
  final top = t.id == 'sleep' ? 840 : (max(goal * 3, from) / step).ceil() * step;
  var v = from.clamp(0, top);
  return showDialog<int>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setS) => AlertDialog(
        title: Text(t.name),
        content: SizedBox(
          width: 420,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(_say(t, v.toDouble()), style: titleFont(38, Theme.of(ctx).colorScheme.onSurface)),
            Row(children: [
              IconButton(tooltip: 'Moins', onPressed: () => setS(() => v = max(0, v - step)), icon: const Icon(Icons.remove_rounded)),
              Expanded(child: Slider(value: v.toDouble(), max: top.toDouble(), divisions: max(1, top ~/ step), activeColor: col, onChanged: (x) => setS(() => v = x.round()))),
              IconButton(tooltip: 'Plus', onPressed: () => setS(() => v = min(top, v + step)), icon: const Icon(Icons.add_rounded)),
            ]),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Annuler')),
          FilledButton(onPressed: () => Navigator.pop(ctx, v), child: const Text('OK')),
        ],
      ),
    ),
  );
}

// =====================================================================
// Page de droite : les graphiques, qui se remplissent tout seuls
// =====================================================================
/// Sur un téléphone, la page entière est réduite : son contenu est agrandi pour rester lisible et facile à toucher.
class Larger extends StatelessWidget {
  final Widget child;
  const Larger({super.key, required this.child});
  @override
  Widget build(BuildContext context) {
    final k = MediaQuery.sizeOf(context).width < 600 ? 1.42 : 1.0;
    if (k == 1) return child;
    return LayoutBuilder(
      builder: (context, box) => FittedBox(fit: BoxFit.fill, child: SizedBox(width: box.maxWidth / k, height: box.maxHeight / k, child: child)),
    );
  }
}

enum Span { week, month, year }

/// Ce qu'on sait d'un suivi sur une période.
class TrackStats {
  final List<DateTime> days;
  final List<double?> values;
  TrackStats(this.days, this.values);

  factory TrackStats.of(Store store, Tracker t, DateTime day, Span span) {
    final (from, n) = switch (span) {
      Span.week => (mondayOf(day), 7),
      Span.month => (DateTime(day.year, day.month, 1), DateTime(day.year, day.month + 1, 0).day),
      Span.year => (DateTime(day.year, 1, 1), DateTime(day.year + 1, 1, 0).difference(DateTime(day.year, 1, 1)).inHours ~/ 24 + 1),
    };
    // jour par jour au calendrier : l'heure d'été ne décale rien
    final days = [for (var i = 0; i < n; i++) DateTime(from.year, from.month, from.day + i)];
    return TrackStats(days, [for (final d in days) store.answer(dayKey(d), t)?.toDouble()]);
  }

  Iterable<double> get said => values.whereType<double>();
  double? get mean => said.isEmpty ? null : said.reduce((a, b) => a + b) / said.length;
  double get total => said.fold(0, (a, b) => a + b);
  int get yes => said.where((v) => v > 0).length;

  /// Par mois : la moyenne, le total, ou le nombre de jours.
  List<double?> months(Tracker t) => [
        for (var m = 1; m <= 12; m++)
          () {
            final v = [for (var i = 0; i < days.length; i++) if (days[i].month == m && values[i] != null) values[i]!];
            if (v.isEmpty) return null;
            if (t.type == 'yesno' || t.type == 'text') return v.where((x) => x > 0).length.toDouble();
            final sum = v.reduce((a, b) => a + b);
            return _byMean(t) ? sum / v.length : sum;
          }(),
      ];

  String summary(Tracker t, Span span) {
    if (said.isEmpty) return '';
    switch (t.type) {
      case 'faces':
      case 'scale':
        return trackWords(t)[(mean!.round() - 1).clamp(0, 4)];
      case 'duration':
        return t.id == 'sleep' ? '${fmtMin((mean! / 5).round() * 5)} par nuit' : fmtMin(total.round());
      case 'number':
        return '${_say(t, (mean! * 10).round() / 10)} par jour';
    }
    return '$yes jour${yes > 1 ? 's' : ''}${span == Span.week ? ' sur 7' : ''}';
  }
}

class TrackCharts extends StatelessWidget {
  final DateTime day;
  final Span span;
  final ValueChanged<Span> onSpan;
  final ValueChanged<DateTime> onDay; // un toucher sur un jour l'ouvre à gauche
  const TrackCharts({super.key, required this.day, required this.span, required this.onSpan, required this.onDay});

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final pal = palOf(context);
    final today = dateOnly(DateTime.now());
    final mon = mondayOf(day), sun = DateTime(mon.year, mon.month, mon.day + 6);
    final over = switch (span) {
      Span.week => mon.month == sun.month ? '${mon.day} – ${sun.day} ${monthNames[sun.month - 1]}' : '${mon.day} ${monthNames[mon.month - 1]} – ${sun.day} ${monthNames[sun.month - 1]}',
      Span.month => niceMonth(monthKey(day)),
      Span.year => '${day.year}',
    };
    DateTime go(int k) => switch (span) {
          Span.week => DateTime(day.year, day.month, day.day + 7 * k),
          Span.month => DateTime(day.year, day.month + k, min(day.day, DateTime(day.year, day.month + k + 1, 0).day)),
          Span.year => DateTime(day.year + k, day.month, min(day.day, DateTime(day.year + k, day.month + 1, 0).day)),
        };
    final next = go(1), later = next.isAfter(today) ? today : next;
    final canNext = day.isBefore(today);

    return SingleChildScrollView(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        PageTitle(id: 'suivi.R.${span.name}', over: '{periode}', title: const ['Ma semaine', 'Mon mois', 'Mon année'][span.index], vars: {'periode': over}),
        const SizedBox(height: 6),
        Row(children: [
          Container(
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(color: pal.line.withValues(alpha: .55), borderRadius: BorderRadius.circular(999)),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              for (final s in Span.values)
                GestureDetector(
                  onTap: () => onSpan(s),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 130),
                    padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 7),
                    decoration: BoxDecoration(color: s == span ? pal.card : Colors.transparent, borderRadius: BorderRadius.circular(999)),
                    child: Text(const ['Semaine', 'Mois', 'Année'][s.index], style: body(13.5, s == span ? pal.ink : pal.soft, w: FontWeight.w800)),
                  ),
                ),
            ]),
          ),
          const Spacer(),
          IconButton(tooltip: 'Avant', onPressed: () => onDay(go(-1)), icon: Icon(Icons.chevron_left_rounded, color: pal.ink)),
          IconButton(tooltip: 'Après', onPressed: canNext ? () => onDay(later) : null, icon: Icon(Icons.chevron_right_rounded, color: canNext ? pal.ink : pal.line)),
        ]),
        const SizedBox(height: 8),
        for (final t in store.activeTrackers) _Card(t: t, stats: TrackStats.of(store, t, day, span), span: span, day: day, onDay: onDay),
      ]),
    );
  }
}

class _Card extends StatelessWidget {
  final Tracker t;
  final TrackStats stats;
  final Span span;
  final DateTime day;
  final ValueChanged<DateTime> onDay;
  const _Card({required this.t, required this.stats, required this.span, required this.day, required this.onDay});

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final pal = palOf(context);
    final col = trackColor(t, pal);
    final sum = stats.summary(t, span);
    final chart = ChartPainter(t: t, stats: stats, span: span, color: col, pal: pal, goal: store.goalOf(t).toDouble(), day: day);
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => editTracker(context, t),
          child: Row(children: [
            Container(width: 11, height: 11, decoration: BoxDecoration(color: col, shape: BoxShape.circle)),
            const SizedBox(width: 8),
            Expanded(child: Text(t.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: body(14.5, pal.ink, w: FontWeight.w800))),
            Text(sum.isEmpty ? 'rien encore' : sum, style: hand(19, sum.isEmpty ? pal.soft : pal.ink)),
          ]),
        ),
        const SizedBox(height: 4),
        LayoutBuilder(builder: (context, box) {
          final size = Size(box.maxWidth, chart.height);
          return GestureDetector(
            onTapUp: (e) {
              final d = chart.dayAt(e.localPosition, size);
              if (d != null && !d.isAfter(dateOnly(DateTime.now()))) onDay(d);
            },
            child: Semantics(label: '${t.name} : $sum', child: CustomPaint(size: size, painter: chart)),
          );
        }),
      ]),
    );
  }
}

enum _Look { line, bars, dots, calendar, pixels, months }

/// Un graphique, choisi d'après le type du suivi et la période.
class ChartPainter extends CustomPainter {
  final Tracker t;
  final TrackStats stats;
  final Span span;
  final Color color;
  final Pal pal;
  final double goal;
  final DateTime day;
  ChartPainter({required this.t, required this.stats, required this.span, required this.color, required this.pal, required this.goal, required this.day});

  bool get _words => t.type == 'faces' || t.type == 'scale';
  _Look get _look {
    if (span == Span.year) return _words || t.type == 'period' ? _Look.pixels : _Look.months;
    if (_words) return _Look.line;
    if (t.type == 'number' || t.type == 'duration') return _Look.bars;
    return span == Span.week ? _Look.dots : _Look.calendar;
  }

  int get _rows => ((stats.days.first.weekday - 1 + stats.days.length) / 7).ceil();
  double get height => switch (_look) {
        _Look.line => 112,
        _Look.bars => 118,
        _Look.months => 104,
        _Look.dots => 52,
        _Look.calendar => _rows * 26 + 2,
        _Look.pixels => 12 * 16 + 26,
      };

  static const _pad = 14.0, _left = 46.0, _mLeft = 22.0;

  /// Le jour sous le doigt (pour un graphique en mois : aucun).
  DateTime? dayAt(Offset o, Size size) {
    final d = stats.days;
    DateTime? pick(int i) => i >= 0 && i < d.length ? d[i] : null;
    switch (_look) {
      case _Look.line:
        return pick(((o.dx - _left) / ((size.width - _left - _pad) / d.length)).floor().clamp(0, d.length - 1));
      case _Look.bars:
      case _Look.dots:
        return pick(((o.dx - _pad) / ((size.width - _pad * 2) / d.length)).floor().clamp(0, d.length - 1));
      case _Look.calendar:
        final c = (o.dx / (size.width / 7)).floor().clamp(0, 6);
        return pick((o.dy / 26).floor() * 7 + c - (d.first.weekday - 1));
      case _Look.pixels:
        final m = (o.dy / 16).floor(), n = ((o.dx - _mLeft) / ((size.width - _mLeft) / 31)).floor();
        if (m < 0 || m > 11 || n < 0 || n >= DateTime(d.first.year, m + 2, 0).day) return null;
        return DateTime(d.first.year, m + 1, n + 1);
      case _Look.months:
        return null;
    }
  }

  void _text(Canvas c, String s, Offset at, {double size = 11, Color? ink, int align = 0, bool halo = false}) {
    final st = body(size, ink ?? pal.soft, w: FontWeight.w700);
    void put(TextStyle st) {
      final tp = TextPainter(text: TextSpan(text: s, style: st), textDirection: TextDirection.ltr)..layout();
      tp.paint(c, at - Offset(align < 0 ? 0 : (align > 0 ? tp.width : tp.width / 2), tp.height / 2));
    }

    // un liseré de papier : le chiffre reste lisible sur la ligne de l'objectif
    if (halo) {
      put(TextStyle(
          fontFamily: st.fontFamily,
          fontSize: st.fontSize,
          fontWeight: st.fontWeight,
          foreground: Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 4
            ..strokeJoin = StrokeJoin.round
            ..color = pal.paper));
    }
    put(st);
  }

  Color get _empty => pal.line.withValues(alpha: pal.dark ? .5 : .6);
  String _tick(int i) => span == Span.week ? 'LMMJVSD'[i] : (i == 0 || (i + 1) % 5 == 0 ? '${i + 1}' : '');

  @override
  void paint(Canvas canvas, Size size) {
    final v = stats.values, d = stats.days, n = d.length;
    final fill = Paint()..color = color;
    final hair = Paint()
      ..color = pal.line
      ..strokeWidth = 1.2;
    // le jour ouvert à gauche est en couleur sous le graphique
    Color tick(int i) => dayKey(d[i]) == dayKey(day) ? color : pal.soft;

    switch (_look) {
      case _Look.line:
        final base = size.height - 24;
        double x(int i) => _left + (size.width - _left - _pad) / n * (i + .5);
        double y(double k) => base - 6 - (k - 1) / 4 * (base - 16);
        for (final k in const [1.0, 3.0, 5.0]) {
          canvas.drawLine(Offset(_left, y(k)), Offset(size.width - _pad, y(k)), hair);
        }
        final w = trackWords(t);
        _text(canvas, w.last, Offset(_left - 7, y(5)), size: 10, align: 1);
        _text(canvas, w.first, Offset(_left - 7, y(1)), size: 10, align: 1);
        final pts = [for (var i = 0; i < n; i++) if (v[i] != null) (i, Offset(x(i), y(v[i]!)))];
        final path = Path();
        for (var k = 0; k < pts.length; k++) {
          final (i, p) = pts[k];
          // plusieurs jours sans réponse : la ligne s'arrête au lieu d'inventer
          if (k == 0 || i - pts[k - 1].$1 > 3) {
            path.moveTo(p.dx, p.dy);
          } else {
            final a = pts[k - 1].$2, m = (a.dx + p.dx) / 2;
            path.cubicTo(m, a.dy, m, p.dy, p.dx, p.dy);
          }
        }
        canvas.drawPath(
            path,
            Paint()
              ..color = color
              ..style = PaintingStyle.stroke
              ..strokeWidth = 2.4
              ..strokeCap = StrokeCap.round
              ..strokeJoin = StrokeJoin.round);
        final r = span == Span.week ? 5.0 : 2.6;
        for (final (_, p) in pts) {
          if (span == Span.week) canvas.drawCircle(p, r + 2, Paint()..color = pal.paper);
          canvas.drawCircle(p, r, fill);
        }
        for (var i = 0; i < n; i++) {
          _text(canvas, _tick(i), Offset(x(i), size.height - 9), ink: tick(i));
        }
      case _Look.bars:
        _bars(canvas, size, v, [for (var i = 0; i < n; i++) _tick(i)], goal: goal, ticks: [for (var i = 0; i < n; i++) tick(i)], says: span == Span.week ? (x) => t.type == 'duration' && x > 0 ? fmtMin(x.round()) : '${x.round()}' : null);
      case _Look.months:
        final m = stats.months(t);
        final days = t.type == 'yesno' || t.type == 'text';
        _bars(canvas, size, m, 'JFMAMJJASOND'.split(''), goal: _byMean(t) ? goal : null, says: days ? (x) => '${x.round()}' : null, top: days ? 31 : null);
      case _Look.dots:
        for (var i = 0; i < n; i++) {
          final c = Offset(_pad + (size.width - _pad * 2) / n * (i + .5), 17);
          final on = (v[i] ?? 0) > 0;
          final k = t.type == 'period' ? const [0.0, .4, .7, 1.0][(v[i] ?? 0).round().clamp(0, 3)] : 1.0;
          if (on) {
            canvas.drawCircle(c, 13, Paint()..color = Color.lerp(pal.paper, color, k)!);
            if (t.type != 'period') {
              canvas.drawPath(
                  Path()
                    ..moveTo(c.dx - 5.5, c.dy)
                    ..lineTo(c.dx - 1.5, c.dy + 4.5)
                    ..lineTo(c.dx + 5.5, c.dy - 4),
                  Paint()
                    ..color = pal.dark ? pal.paper : Colors.white
                    ..style = PaintingStyle.stroke
                    ..strokeWidth = 2.6
                    ..strokeCap = StrokeCap.round
                    ..strokeJoin = StrokeJoin.round);
            }
          } else {
            canvas.drawCircle(
                c,
                12,
                Paint()
                  ..color = v[i] == null ? pal.line : Color.lerp(pal.paper, color, .55)!
                  ..style = PaintingStyle.stroke
                  ..strokeWidth = 1.8);
          }
          _text(canvas, _tick(i), Offset(c.dx, size.height - 9), ink: tick(i));
        }
      case _Look.calendar:
        final w = size.width / 7, first = d.first.weekday - 1;
        for (var i = 0; i < n; i++) {
          final x = v[i] ?? 0, on = x > 0;
          final k = t.type == 'period' ? const [0.0, .45, .72, 1.0][x.round().clamp(0, 3)] : 1.0;
          final r = RRect.fromRectAndRadius(Rect.fromLTWH((i + first) % 7 * w + 3, (i + first) ~/ 7 * 26.0 + 2, w - 6, 21), const Radius.circular(6));
          canvas.drawRRect(r, Paint()..color = on ? Color.lerp(pal.paper, color, k)! : _empty);
          if (dayKey(d[i]) == dayKey(day)) {
            canvas.drawRRect(
                r,
                Paint()
                  ..color = pal.ink.withValues(alpha: .6)
                  ..style = PaintingStyle.stroke
                  ..strokeWidth = 1.4);
          }
          _text(canvas, '${i + 1}', r.center, size: 10.5, ink: on && k > .6 ? (pal.dark ? pal.paper : Colors.white) : pal.ink.withValues(alpha: .7));
        }
      case _Look.pixels:
        final w = (size.width - _mLeft) / 31;
        final period = t.type == 'period';
        Color shade(double x) => Color.lerp(pal.paper, color, period ? const [.12, .45, .72, 1.0][x.round().clamp(0, 3)] : const [.2, .38, .57, .78, 1.0][x.round().clamp(1, 5) - 1])!;
        for (var m = 0; m < 12; m++) {
          _text(canvas, 'JFMAMJJASOND'[m], Offset(8, m * 16 + 8), size: 10);
        }
        for (var i = 0; i < n; i++) {
          final r = RRect.fromRectAndRadius(Rect.fromLTWH(_mLeft + (d[i].day - 1) * w + 1, (d[i].month - 1) * 16 + 1, w - 2, 14), const Radius.circular(3.5));
          if (v[i] == null) {
            canvas.drawRRect(
                r.deflate(.5),
                Paint()
                  ..color = pal.line
                  ..style = PaintingStyle.stroke);
          } else {
            canvas.drawRRect(r, Paint()..color = shade(v[i]!));
          }
        }
        // la légende
        final words = trackWords(t), y = size.height - 9;
        var x = _mLeft + 2;
        final tp = TextPainter(text: TextSpan(text: words.first, style: body(10.5, pal.soft)), textDirection: TextDirection.ltr)..layout();
        tp.paint(canvas, Offset(x, y - tp.height / 2));
        x += tp.width + 8;
        for (var k = 0; k < words.length; k++) {
          canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(x, y - 7, 17, 14), const Radius.circular(3.5)), Paint()..color = shade((period ? k : k + 1).toDouble()));
          x += 20;
        }
        _text(canvas, words.last, Offset(x + 5, y), size: 10.5, align: -1);
    }
  }

  void _bars(Canvas canvas, Size size, List<double?> v, List<String> labels, {double? goal, double? top, String Function(double)? says, List<Color>? ticks}) {
    final base = size.height - 20, n = v.length, w = (size.width - _pad * 2) / n;
    final most = max(top ?? 0, max(goal ?? 0, v.whereType<double>().fold(0.0, max)));
    final room = base - (says == null ? 6 : 19);
    double h(double x) => most <= 0 ? 0 : x / most * room;
    canvas.drawLine(
        Offset(_pad, base),
        Offset(size.width - _pad, base),
        Paint()
          ..color = pal.line
          ..strokeWidth = 1.4);
    final bw = min(26.0, w * .64);
    for (var i = 0; i < n; i++) {
      final cx = _pad + w * (i + .5), x = v[i];
      if (x != null) {
        final hh = max(2.0, h(x)), r = Radius.circular(min(4, hh));
        canvas.drawRRect(RRect.fromRectAndCorners(Rect.fromLTRB(cx - bw / 2, base - hh, cx + bw / 2, base), topLeft: r, topRight: r), Paint()..color = color);
      }
      if (labels[i].isNotEmpty) _text(canvas, labels[i], Offset(cx, size.height - 8), ink: ticks?[i]);
    }
    if (goal != null && goal > 0) {
      final y = base - h(goal);
      final p = Paint()
        ..color = pal.ink.withValues(alpha: .45)
        ..strokeWidth = 1.4
        ..strokeCap = StrokeCap.round;
      for (var x = _pad; x < size.width - _pad; x += 7) {
        canvas.drawLine(Offset(x, y), Offset(x + 2, y), p);
      }
    }
    if (says == null) return;
    for (var i = 0; i < n; i++) {
      if (v[i] != null) _text(canvas, says(v[i]!), Offset(_pad + w * (i + .5), base - max(2, h(v[i]!)) - 9), size: 10.5, ink: pal.ink, halo: true);
    }
  }

  @override
  bool shouldRepaint(ChartPainter o) => true;
}
