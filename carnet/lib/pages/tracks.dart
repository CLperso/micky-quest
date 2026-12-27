import 'package:flutter/material.dart';

import '../canvas.dart';
import '../model.dart';
import '../store.dart';
import '../theme.dart';
import '../widgets.dart';

const trackerGroups = {'corps': 'Corps', 'tete': 'Tête', 'travail': 'Travail', 'moi': 'Moi'};
const trackerTypes = {
  'yesno': 'oui / non',
  'scale': '1 à 5',
  'faces': 'visages',
  'number': 'nombre',
  'duration': 'durée',
  'text': 'une ligne',
};
const trackerColors = [0xFFD7A6A8, 0xFFB0707A, 0xFFA9B8A0, 0xFFB9A7C2, 0xFFC6A26A, 0xFFA9BCD3];
const moodColors = [Color(0xFFC9B8D8), Color(0xFFD7C3B6), Color(0xFFEADCC0), Color(0xFFDDB3B6), Color(0xFFA9B8A0)];
const moodNames = ['dure', 'bof', 'neutre', 'bien', 'super'];

// =====================================================================
// Code couleur
// =====================================================================
const levelColors = [Color(0xFFD9CFCB), Color(0xFFEBA982), Color(0xFFE2C46B), Color(0xFF8FB58A)];
const levelNames = ['pas fait', 'un peu', 'bien · avancé', 'parfait · atteint'];

// =====================================================================
// Gérer la bibliothèque de suivis
// =====================================================================
Future<void> manageTrackers(BuildContext context) async {
  final store = StoreScope.read(context);
  final pal = Pal.byId(store.theme);
  await showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: pal.paper,
    builder: (ctx) => StatefulBuilder(builder: (ctx, setS) {
      final on = store.activeTrackers, off = store.allTrackers.where((t) => !t.active).toList();
      String kind(Tracker t) =>
          '${trackerTypes[t.type] ?? (t.type == 'period' ? 'de rien à abondant' : t.type)}${t.type == 'number' ? ' · objectif ${store.goalOf(t)} ${t.unit}' : t.type == 'duration' ? ' · objectif ${fmtMin(store.goalOf(t))}' : ''}';
      Widget row(Tracker t, {Widget? grip}) => ListTile(
            key: ValueKey('trk-${t.id}'),
            dense: true,
            contentPadding: EdgeInsets.zero,
            leading: Container(width: 14, height: 14, decoration: BoxDecoration(color: Color(t.color), shape: BoxShape.circle)),
            title: Text(t.name, style: hand(21, pal.ink)),
            subtitle: Text(kind(t), style: body(11.5, pal.soft)),
            onTap: () async {
              await editTracker(ctx, t);
              setS(() {});
            },
            trailing: Row(mainAxisSize: MainAxisSize.min, children: [
              Switch(
                value: t.active,
                onChanged: (v) async {
                  t.active = v;
                  if (v) t.order = on.isEmpty ? 0 : on.last.order + 1; // à la suite des autres
                  await store.touchTracker(t);
                  setS(() {});
                },
              ),
              if (grip != null) grip,
            ]),
          );
      return DraggableScrollableSheet(
        expand: false,
        initialChildSize: .85,
        maxChildSize: .95,
        builder: (ctx, sc) => ListView(controller: sc, padding: const EdgeInsets.fromLTRB(20, 16, 20, 30), children: [
          Row(children: [
            Expanded(child: Text('Mes suivis', style: titleFont(30, pal.ink))),
            OutlinedButton.icon(
              onPressed: () async {
                await editTracker(ctx, null);
                setS(() {});
              },
              icon: const Icon(Icons.add_rounded),
              label: const Text('Créer un suivi'),
            ),
          ]),
          const SizedBox(height: 8),
          ReorderableListView(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            buildDefaultDragHandles: false,
            onReorder: (a, b) async {
              final l = [...on];
              l.insert(b > a ? b - 1 : b, l.removeAt(a));
              for (final (i, t) in l.indexed) {
                t.order = i.toDouble();
                t.mod = nowMs();
              }
              await store.commit();
              setS(() {});
            },
            children: [
              for (final (i, t) in on.indexed)
                row(t, grip: ReorderableDragStartListener(index: i, child: Padding(padding: const EdgeInsets.all(10), child: Icon(Icons.drag_indicator_rounded, color: pal.soft)))),
            ],
          ),
          for (final g in trackerGroups.entries)
            if (off.any((t) => t.group == g.key)) ...[
              const SizedBox(height: 12),
              Label(g.value, pal.acc),
              for (final t in off.where((t) => t.group == g.key)) row(t),
            ],
        ]),
      );
    }),
  );
}

Future<void> editTracker(BuildContext context, Tracker? t) async {
  final store = StoreScope.read(context);
  final name = TextEditingController(text: t?.name ?? '');
  final unit = TextEditingController(text: t?.unit ?? '');
  final goal = TextEditingController(text: t == null ? '' : (t.type == 'duration' ? '${store.goalOf(t)}' : '${store.goalOf(t)}'));
  var type = t?.type ?? 'yesno';
  var group = t?.group ?? 'moi';
  var color = t?.color ?? trackerColors.first;
  final core = t != null && (const ['mood', 'energy', 'period', 'work'].contains(t.id) || t.id.startsWith('h:'));
  final r = await showDialog<String>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setS) => AlertDialog(
        title: Text(t == null ? 'Un nouveau suivi' : 'Modifier le suivi'),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            TextField(controller: name, autofocus: t == null, decoration: const InputDecoration(labelText: 'Nom')),
            const SizedBox(height: 10),
            if (!core) ...[
              const Text('Type'),
              Wrap(spacing: 6, children: [for (final e in trackerTypes.entries) ChoiceChip(label: Text(e.value), selected: type == e.key, onSelected: (_) => setS(() => type = e.key))]),
              if (type == 'number') TextField(controller: unit, decoration: const InputDecoration(labelText: 'Unité (verres, pages…)')),
            ],
            if (type == 'number' || type == 'duration' || (t != null && (t.type == 'number' || t.type == 'duration')))
              TextField(
                controller: goal,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(labelText: (t?.type ?? type) == 'duration' ? 'Objectif par jour, en minutes' : 'Objectif par jour', helperText: 'la ligne en pointillés sur le graphique'),
              ),
            const SizedBox(height: 8),
            const Text('Famille'),
            Wrap(spacing: 6, children: [for (final e in trackerGroups.entries) ChoiceChip(label: Text(e.value), selected: group == e.key, onSelected: (_) => setS(() => group = e.key))]),
            const SizedBox(height: 8),
            Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
              for (final c in {...trackerColors, color})
                GestureDetector(
                  onTap: () => setS(() => color = c),
                  child: Container(width: 30, height: 30, decoration: BoxDecoration(color: Color(c), shape: BoxShape.circle, border: Border.all(color: c == color ? Colors.black54 : Colors.transparent, width: 2))),
                ),
              IconButton(
                tooltip: 'Une autre couleur',
                icon: const Icon(Icons.add_circle_outline_rounded),
                onPressed: () async {
                  final c = await pickColor(ctx, store, title: 'Couleur du suivi');
                  if (c != null) setS(() => color = c);
                },
              ),
            ]),
          ]),
        ),
        actions: [
          if (t != null && !core) TextButton(onPressed: () => Navigator.pop(ctx, 'del'), child: const Text('Supprimer')),
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Annuler')),
          FilledButton(onPressed: () => Navigator.pop(ctx, 'ok'), child: const Text('OK')),
        ],
      ),
    ),
  );
  if (r == null) return;
  if (r == 'del' && t != null) {
    t.del = true;
    await store.touchTracker(t);
    return;
  }
  if (name.text.trim().isEmpty) return;
  final x = t ?? Tracker(name: '', flower: true, order: store.activeTrackers.isEmpty ? 0 : store.activeTrackers.last.order + 1);
  x
    ..name = name.text.trim()
    ..type = core ? x.type : type
    ..group = group
    ..color = color
    ..unit = unit.text.trim()
    ..max = type == 'duration' ? 15 : (type == 'number' ? 8 : x.max)
    ..goal = int.tryParse(goal.text.trim()) ?? x.goal
    ..active = t?.active ?? true;
  await store.touchTracker(x);
}

/// Les éléments qui ont une fleur : objectif de la semaine, suivis, habitudes, journal.
List<(String, String)> flowerItems(Store store, DateTime day) {
  final l = <(String, String)>[];
  if (store.weekGoal(day).trim().isNotEmpty) l.add(('wgoal', 'Objectif'));
  for (final t in store.activeTrackers.where((t) => t.type != 'period' && !t.id.startsWith('h:'))) {
    l.add((t.id, store.text('trk.n.${t.id}', t.name)));
  }
  for (final h in store.activeHabits) {
    l.add(('h:${h.id}', h.name));
  }
  l.add(('journal', 'Journal'));
  return l;
}

/// Grille « ma semaine en couleurs » (page semaine).
class WeekColorGrid extends StatelessWidget {
  final DateTime monday;
  final void Function(String day) onOpenDay;
  const WeekColorGrid({super.key, required this.monday, required this.onOpenDay});
  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final pal = palOf(context);
    final days = [for (var i = 0; i < 7; i++) dayKey(monday.add(Duration(days: i)))];
    final items = flowerItems(store, monday).where((e) => e.$1 != 'journal').toList();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        const SizedBox(width: 110),
        for (var i = 0; i < 7; i++)
          Expanded(
            child: GestureDetector(
              onTap: () => onOpenDay(days[i]),
              child: Center(child: Text(dayShort[i].substring(0, 1).toUpperCase(), style: body(11, pal.soft, w: FontWeight.w800))),
            ),
          ),
      ]),
      for (final (k, n) in items)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 2.5),
          child: Row(children: [
            SizedBox(width: 110, child: Text(n, overflow: TextOverflow.ellipsis, style: hand(18, pal.ink))),
            for (final dk in days)
              Expanded(
                child: Center(
                  child: Builder(builder: (_) {
                    final lv = store.level(dk, k);
                    return Container(
                      width: 18,
                      height: 18,
                      decoration: BoxDecoration(
                        color: lv == null ? Colors.transparent : levelColors[lv.clamp(0, 3)],
                        borderRadius: BorderRadius.circular(5),
                        border: Border.all(color: lv == null ? pal.ink.withValues(alpha: .3) : levelColors[lv.clamp(0, 3)]),
                      ),
                    );
                  }),
                ),
              ),
          ]),
        ),
    ]);
  }
}
