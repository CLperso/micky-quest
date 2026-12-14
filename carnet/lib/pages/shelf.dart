import 'package:flutter/material.dart';

import '../canvas.dart';
import '../model.dart';
import '../store.dart';
import '../theme.dart';
import '../widgets.dart';

const _kinds = {'agenda': 'agenda (jour, semaine, mois, futur)', 'journal': 'journal (une double page par jour)', 'pages': 'carnet de pages libres'};

/// Un carnet sur l'étagère : couverture, élastique, étiquette.
class BookCover extends StatelessWidget {
  final Notebook n;
  final double w;
  final bool selected;
  const BookCover({super.key, required this.n, this.w = 120, this.selected = false});
  @override
  Widget build(BuildContext context) {
    final c = Color(n.color);
    final dark = c.computeLuminance() < .35;
    final h = w * 1.38;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 150),
      width: w,
      height: h,
      transform: Matrix4.translationValues(0, selected ? -8 : 0, 0),
      decoration: BoxDecoration(
        color: c,
        borderRadius: const BorderRadius.horizontal(left: Radius.circular(4), right: Radius.circular(10)),
        boxShadow: [BoxShadow(color: const Color(0x33000000), blurRadius: selected ? 14 : 6, offset: const Offset(0, 4))],
      ),
      child: Stack(children: [
        Positioned(left: 0, top: 0, bottom: 0, child: Container(width: w * .08, color: Colors.black.withValues(alpha: .12))),
        Positioned(right: w * .14, top: 0, bottom: 0, child: Container(width: w * .05, color: Colors.black.withValues(alpha: .22))),
        Align(
          alignment: const Alignment(0, -.2),
          child: Container(
            width: w * .7,
            padding: EdgeInsets.symmetric(vertical: w * .07, horizontal: w * .04),
            decoration: BoxDecoration(color: dark ? const Color(0xFFFBF7F0) : Colors.white.withValues(alpha: .85), borderRadius: BorderRadius.circular(4)),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text(n.title, textAlign: TextAlign.center, maxLines: 2, overflow: TextOverflow.ellipsis, style: script(w * .2, const Color(0xFF4A3F38))),
              if (n.sub.isNotEmpty) Text(n.sub, textAlign: TextAlign.center, maxLines: 1, style: body(w * .08, const Color(0xFF8F817C), w: FontWeight.w700)),
            ]),
          ),
        ),
      ]),
    );
  }
}

/// Page de gauche de la bibliothèque : tous mes carnets.
class Shelf extends StatelessWidget {
  final String selected;
  final ValueChanged<String> onSelect, onOpen;
  const Shelf({super.key, required this.selected, required this.onSelect, required this.onOpen});

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final pal = palOf(context);
    final books = store.activeNotebooks;
    return SingleChildScrollView(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const PageTitle(id: 'lib', over: 'ma bibliothèque', title: 'Mes carnets'),
        Text('Touche un carnet pour le régler, deux fois pour l’ouvrir.', style: body(11.5, pal.soft, w: FontWeight.w600)),
        const SizedBox(height: 18),
        Wrap(spacing: 16, runSpacing: 22, children: [
          for (final n in books)
            GestureDetector(
              onTap: () => onSelect(n.id),
              onDoubleTap: () => onOpen(n.id),
              child: BookCover(n: n, selected: n.id == selected),
            ),
          GestureDetector(
            onTap: () async {
              final n = await newNotebook(context, store);
              if (n != null) onSelect(n.id);
            },
            child: Container(
              width: 120,
              height: 166,
              decoration: BoxDecoration(borderRadius: BorderRadius.circular(10), border: Border.all(color: pal.acc.withValues(alpha: .5), width: 2)),
              child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                Icon(Icons.add_rounded, color: pal.acc, size: 30),
                Text('un carnet', style: body(12, pal.acc, w: FontWeight.w800)),
              ]),
            ),
          ),
        ]),
      ]),
    );
  }
}

Future<Notebook?> newNotebook(BuildContext context, Store store) async {
  final pal = Pal.byId(store.theme);
  final kind = await showModalBottomSheet<String>(
    context: context,
    backgroundColor: pal.paper,
    builder: (ctx) => SafeArea(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Padding(padding: const EdgeInsets.all(16), child: Text('Un nouveau carnet', style: titleFont(30, pal.ink))),
        for (final e in _kinds.entries) ListTile(leading: Icon(e.key == 'agenda' ? Icons.event_note_rounded : (e.key == 'journal' ? Icons.lock_outline_rounded : Icons.auto_stories_rounded)), title: Text(e.value), onTap: () => Navigator.pop(ctx, e.key)),
      ]),
    ),
  );
  if (kind == null || !context.mounted) return null;
  final t = await askText(context, 'Nom du carnet', hint: kind == 'journal' ? 'Journal de voyage' : 'Recettes, lectures, Bangalore…');
  if (t == null || t.isEmpty) return null;
  const colors = [0xFFC07A55, 0xFF9CA88A, 0xFFB79E86, 0xFFD9A9A0, 0xFF7A5A45, 0xFFC6A26A, 0xFFB9A3B0, 0xFF5A4D45];
  final n = Notebook(title: t, kind: kind, color: colors[store.notebooks.length % colors.length]);
  await store.touchNotebook(n);
  return n;
}

/// Page de droite : régler le carnet choisi.
class NotebookDetail extends StatelessWidget {
  final String id;
  final ValueChanged<String> onOpen;
  final VoidCallback onDeleted;
  const NotebookDetail({super.key, required this.id, required this.onOpen, required this.onDeleted});

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final pal = palOf(context);
    final n = store.notebooks[id];
    if (n == null || n.del) return Center(child: Text('Choisis un carnet ✿', style: hand(26, pal.soft)));
    final base = const {'agenda', 'journal', 'pages'}.contains(n.id);
    final count = n.kind == 'pages' ? '${store.nbPages(n.id).length} pages' : (n.kind == 'journal' ? 'une double page par jour' : 'jour · semaine · mois · futur · suivis · objectifs');
    Widget row(String label, Widget child) => Padding(
          padding: const EdgeInsets.only(top: 14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Label(label, pal.soft), const SizedBox(height: 6), child]),
        );
    return SingleChildScrollView(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          BookCover(n: n, w: 130),
          const SizedBox(width: 20),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(n.title, style: titleFont(36, pal.ink)),
              Text(_kinds[n.kind] ?? '', style: body(12, pal.soft, w: FontWeight.w700)),
              const SizedBox(height: 4),
              Text(count, style: hand(22, pal.soft)),
              const SizedBox(height: 12),
              FilledButton.icon(onPressed: () => onOpen(n.id), icon: const Icon(Icons.menu_book_rounded), label: const Text('Ouvrir')),
            ]),
          ),
        ]),
        row(
            'nom',
            Wrap(spacing: 8, children: [
              OutlinedButton(
                  onPressed: () async {
                    final t = await askText(context, 'Nom du carnet', initial: n.title);
                    if (t == null || t.isEmpty) return;
                    n.title = t;
                    await store.touchNotebook(n);
                  },
                  child: const Text('Renommer')),
              OutlinedButton(
                  onPressed: () async {
                    final t = await askText(context, 'Petite ligne sous le titre', initial: n.sub);
                    if (t == null) return;
                    n.sub = t;
                    await store.touchNotebook(n);
                  },
                  child: const Text('Sous-titre')),
            ])),
        row(
            'couverture',
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final c in const [0xFFC07A55, 0xFF9CA88A, 0xFFB79E86, 0xFFD9A9A0, 0xFF7A5A45, 0xFFC6A26A, 0xFFB9A3B0, 0xFF5A4D45, 0xFF8FA3B8, 0xFFE7D7C1])
                GestureDetector(
                  onTap: () async {
                    n.color = c;
                    await store.touchNotebook(n);
                  },
                  child: Container(width: 30, height: 30, decoration: BoxDecoration(color: Color(c), shape: BoxShape.circle, border: Border.all(color: n.color == c ? pal.ink : Colors.transparent, width: 2.5))),
                ),
              GestureDetector(
                onTap: () async {
                  final c = await pickColor(context, store, title: 'Couleur de couverture');
                  if (c == null) return;
                  n.color = c;
                  await store.touchNotebook(n);
                },
                child: Container(width: 30, height: 30, decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: pal.line, width: 2)), child: Icon(Icons.colorize_rounded, size: 16, color: pal.soft)),
              ),
            ])),
        row(
            'palette de ce carnet',
            Wrap(spacing: 8, runSpacing: 8, children: [
              ChoiceChip(
                  label: const Text('comme « Mon style »'),
                  selected: n.theme.isEmpty,
                  onSelected: (_) async {
                    n.theme = '';
                    store.themeOverride = '';
                    await store.touchNotebook(n);
                  }),
              for (final p in [...Pal.all, gCustomPal])
                ChoiceChip(
                  avatar: CircleAvatar(backgroundColor: p.acc, radius: 7),
                  label: Text(p.name),
                  selected: n.theme == p.id,
                  onSelected: (_) async {
                    n.theme = p.id;
                    await store.touchNotebook(n);
                  },
                ),
            ])),
        if (!base)
          Padding(
            padding: const EdgeInsets.only(top: 20),
            child: TextButton.icon(
              onPressed: () async {
                final ok = await showDialog<bool>(
                  context: context,
                  builder: (ctx) => AlertDialog(
                    title: Text('Ranger « ${n.title} » ?'),
                    content: const Text('Le carnet disparaît de l’étagère. Ses pages libres reviennent dans « Mes pages ».'),
                    actions: [TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Annuler')), FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Ranger'))],
                  ),
                );
                if (ok != true) return;
                for (final p in store.nbPages(n.id)) {
                  p.nb = 'pages';
                  await store.touchFree(p);
                }
                n.del = true;
                await store.touchNotebook(n);
                onDeleted();
              },
              icon: const Icon(Icons.delete_outline_rounded),
              label: const Text('Supprimer ce carnet'),
            ),
          ),
      ]),
    );
  }
}

/// Couverture d'un carnet ajouté (les trois carnets de base gardent la grande couverture).
class NotebookCover extends StatelessWidget {
  final String id;
  const NotebookCover({super.key, required this.id});
  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final n = store.notebooks[id];
    if (n == null) return const SizedBox();
    final c = Color(n.color);
    return Container(
      color: c,
      child: Stack(children: [
        Positioned(right: 46, top: 0, bottom: 0, child: Container(width: 22, color: Color.alphaBlend(Colors.black.withValues(alpha: .16), c))),
        Align(
          alignment: const Alignment(-.08, -.25),
          child: Container(
            width: 380,
            padding: const EdgeInsets.fromLTRB(30, 36, 30, 32),
            decoration: BoxDecoration(color: const Color(0xFFFBF7F0), borderRadius: BorderRadius.circular(8), boxShadow: const [BoxShadow(color: Color(0x22000000), blurRadius: 14, offset: Offset(0, 4))]),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text(n.kind.toUpperCase(), style: body(12, const Color(0xFF8F817C), w: FontWeight.w800).copyWith(letterSpacing: 4)),
              const SizedBox(height: 8),
              Text(n.title, textAlign: TextAlign.center, style: titleFont(54, const Color(0xFF4A3F38))),
              if (n.sub.isNotEmpty) Text(n.sub, textAlign: TextAlign.center, style: hand(30, const Color(0xFF8F817C))),
            ]),
          ),
        ),
      ]),
    );
  }
}
