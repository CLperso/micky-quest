import 'package:flutter/material.dart';

import '../canvas.dart';
import '../ink.dart';
import '../model.dart';
import '../store.dart';
import '../theme.dart';
import '../widgets.dart';
import 'cover.dart';

const _libTexts = [
  ('lib.over', 'Petit titre', 'ma bibliothèque'),
  ('lib.title', 'Titre', 'Mes carnets'),
  ('lib.hint', 'Aide', 'Touche un carnet pour le régler, deux fois pour l’ouvrir.'),
];

const _kinds = {'agenda': 'agenda (jour, semaine, mois, futur)', 'journal': 'journal (une double page par jour)', 'pages': 'carnet de pages libres'};

/// La page où vivent la déco et l'encre de la couverture d'un carnet.
String coverKey(String nb) => nb == 'agenda' ? 'cover' : 'cover:$nb';
Widget coverPage(String nb) => nb == 'agenda' ? const CoverPage() : NotebookCover(id: nb);
bool coverDecorated(Store store, String nb) => store.pageDecos(coverKey(nb)).isNotEmpty || (store.inks[coverKey(nb)]?.strokes.isNotEmpty ?? false);

/// La vraie couverture décorée, en miniature.
class CoverMini extends StatelessWidget {
  final String nb;
  const CoverMini({super.key, required this.nb});
  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final key = coverKey(nb);
    final ink = store.inks[key];
    return IgnorePointer(
      child: RepaintBoundary(
        child: FittedBox(
          child: SizedBox(
            width: pageW,
            height: pageH,
            child: Stack(children: [
              Positioned.fill(child: coverPage(nb)),
              for (final d in store.pageDecos(key))
                Positioned(left: d.x - d.w / 2, top: d.y - d.h / 2, width: d.w, height: d.h, child: Transform.rotate(angle: d.rot, child: renderDeco(d, store))),
              if (ink != null) Positioned.fill(child: CustomPaint(painter: InkPainter(ink.strokes, null, 0, fills: ink.fills))),
            ]),
          ),
        ),
      ),
    );
  }
}

/// Un carnet sur l'étagère : sa couverture décorée s'il en a une, sinon une couverture unie avec son étiquette.
class BookCover extends StatelessWidget {
  final Notebook n;
  final double w;
  final bool selected;
  const BookCover({super.key, required this.n, this.w = 120, this.selected = false});
  @override
  Widget build(BuildContext context) {
    final c = Color(n.color);
    final dark = c.computeLuminance() < .35;
    final decorated = coverDecorated(StoreScope.of(context), n.id);
    final h = decorated ? w * pageH / pageW : w * 1.38;
    const radius = BorderRadius.horizontal(left: Radius.circular(4), right: Radius.circular(10));
    return AnimatedContainer(
      duration: const Duration(milliseconds: 150),
      width: w,
      height: h,
      transform: Matrix4.translationValues(0, selected ? -8 : 0, 0),
      decoration: BoxDecoration(
        color: c,
        borderRadius: radius,
        boxShadow: [BoxShadow(color: const Color(0x33000000), blurRadius: selected ? 14 : 6, offset: const Offset(0, 4))],
      ),
      child: decorated ? ClipRRect(borderRadius: radius, child: CoverMini(nb: n.id)) : Stack(children: [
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
        // un seul toucher pour changer ou enlever tous ces textes
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: DeskScope.of(context).mode != Mode.use ? null : () => editTexts(context, _libTexts, part: 'lib.texts'),
          child: store.isHidden('lib.texts')
              ? const SizedBox(height: 18, width: double.infinity)
              : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  for (final (id, _, def) in _libTexts)
                    if (store.text(id, def).isNotEmpty)
                      Text(id == 'lib.over' ? store.text(id, def).toUpperCase() : store.text(id, def),
                          style: switch (id) {
                            'lib.over' => body(11, pal.soft, w: FontWeight.w800).copyWith(letterSpacing: 2),
                            'lib.title' => titleFont(32, pal.ink),
                            _ => body(11.5, pal.soft, w: FontWeight.w600),
                          }),
                  const SizedBox(height: 18, width: double.infinity),
                ]),
        ),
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
  final ValueChanged<String> onOpen, onCover;
  final VoidCallback onDeleted;
  const NotebookDetail({super.key, required this.id, required this.onOpen, required this.onCover, required this.onDeleted});

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final pal = palOf(context);
    final n = store.notebooks[id];
    if (n == null || n.del) return Center(child: Text('Choisis un carnet ✿', style: hand(26, pal.soft)));
    final base = const {'agenda', 'journal', 'pages'}.contains(n.id);
    final count = n.kind == 'pages' ? '${store.nbPages(n.id).length} pages' : (n.kind == 'journal' ? 'une double page par jour' : 'jour · semaine · mois · futur · suivis · objectifs');
    final infos = [('nb.${n.id}.kind', 'Description', _kinds[n.kind] ?? ''), ('nb.${n.id}.count', 'Contenu', count)];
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
              if (!store.isHidden('nb.texts'))
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: DeskScope.of(context).mode != Mode.use ? null : () => editTexts(context, infos, part: 'nb.texts'),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    if (store.text(infos[0].$1, infos[0].$3).isNotEmpty) Text(store.text(infos[0].$1, infos[0].$3), style: body(12, pal.soft, w: FontWeight.w700)),
                    const SizedBox(height: 4, width: double.infinity),
                    if (store.text(infos[1].$1, infos[1].$3).isNotEmpty) Text(store.text(infos[1].$1, infos[1].$3), style: hand(22, pal.soft)),
                  ]),
                ),
              const SizedBox(height: 12),
              Wrap(spacing: 8, runSpacing: 8, children: [
                FilledButton.icon(onPressed: () => onOpen(n.id), icon: const Icon(Icons.menu_book_rounded), label: const Text('Ouvrir')),
                OutlinedButton.icon(onPressed: () => onCover(n.id), icon: const Icon(Icons.auto_awesome_rounded), label: const Text('Couverture')),
              ]),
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
        if (n.id != 'agenda' || !coverDecorated(store, n.id)) row(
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
              Text(n.title, textAlign: TextAlign.center, style: titleFont(54, const Color(0xFF4A3F38))),
              if (n.sub.isNotEmpty) Text(n.sub, textAlign: TextAlign.center, style: hand(30, const Color(0xFF8F817C))),
            ]),
          ),
        ),
      ]),
    );
  }
}
