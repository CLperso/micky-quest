import 'dart:math' show min;
import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/material.dart';

import '../canvas.dart';
import '../guides.dart';
import '../ink.dart';
import '../kit.dart';
import '../model.dart';
import '../store.dart';
import '../theme.dart';
import '../widgets.dart';

const freePapers = [('dots', 'Points'), ('grid', 'Quadrillé'), ('lines', 'Lignes'), ('plain', 'Uni')];

/// Une page en miniature : papier, déco, silhouette et dessin.
class PageMini extends StatelessWidget {
  final String page;
  const PageMini(this.page, {super.key});
  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final pal = palOf(context);
    final paper = store.paper(page);
    final ink = store.inks[page];
    return IgnorePointer(
      child: RepaintBoundary(
        child: FittedBox(
          child: SizedBox(
            width: pageW,
            height: pageH,
            child: ColoredBox(
              color: paper.color == 0 ? pal.paper : Color(paper.color),
              child: Stack(children: [
                for (final d in store.pageDecos(page))
                  Positioned(left: d.x - d.w / 2, top: d.y - d.h / 2, width: d.w, height: d.h, child: Transform.rotate(angle: d.rot, child: renderDeco(d, store))),
                Positioned.fill(child: GuideLayer(page: '$page#sil')),
                if (ink != null) Positioned.fill(child: CustomPaint(painter: InkPainter(ink.strokes, null, 0, fills: ink.fills, dark: pal.dark, ratio: .5))),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

/// L'index des pages libres : journal, dessins, mind maps…
class FreeIndex extends StatelessWidget {
  final String selected;
  final ValueChanged<String> onSelect;
  final String nb;
  const FreeIndex({super.key, required this.selected, required this.onSelect, this.nb = 'pages'});

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final pal = palOf(context);
    final pages = store.nbPages(nb);
    final book = store.notebooks[nb];
    final atelier = book?.kind == 'atelier';
    return SingleChildScrollView(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        PageTitle(id: 'pages.$nb', over: 'tout ce que je garde', title: book?.title ?? 'Mes pages'),
        const SizedBox(height: 14),
        Wrap(spacing: 12, runSpacing: 14, children: [
          for (final p in pages)
            GestureDetector(
              onTap: () => onSelect(p.id),
              onLongPress: () => pageMenu(context, store, p),
              child: SizedBox(
                width: 112,
                child: Column(children: [
                  Container(
                    width: 104,
                    height: 136,
                    decoration: BoxDecoration(
                      color: pal.paper,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: p.id == selected ? pal.acc : pal.line, width: p.id == selected ? 3 : 1.5),
                      boxShadow: const [BoxShadow(color: Color(0x14000000), blurRadius: 6, offset: Offset(0, 2))],
                    ),
                    child: ClipRRect(borderRadius: BorderRadius.circular(8), child: atelier ? FittedBox(fit: BoxFit.cover, child: SizedBox(width: pageW, height: pageH, child: PageMini('free:${p.id}'))) : CustomPaint(painter: MiniPaper(p.paper, pal.dot))),
                  ),
                  const SizedBox(height: 5),
                  Text(p.title.isEmpty ? (atelier ? '' : 'Sans titre') : p.title, maxLines: 2, textAlign: TextAlign.center, overflow: TextOverflow.ellipsis, style: body(12, pal.ink, w: FontWeight.w800)),
                ]),
              ),
            ),
          GestureDetector(
            onTap: () => _add(context, store),
            child: Container(
              width: 104,
              height: 136,
              decoration: BoxDecoration(borderRadius: BorderRadius.circular(10), border: Border.all(color: pal.acc.withValues(alpha: .5), width: 2)),
              child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                Icon(Icons.add_rounded, color: pal.acc, size: 30),
                Text('une page', style: body(12, pal.acc, w: FontWeight.w800)),
              ]),
            ),
          ),
        ]),
      ]),
    );
  }

  Future<void> _add(BuildContext context, Store store) async {
    if (store.notebooks[nb]?.kind == 'atelier') {
      // carnet de création : une page blanche, tout de suite
      onSelect((await store.addFreePage(paper: 'plain', nb: nb)).id);
      return;
    }
    final pal = Pal.byId(store.theme);
    final paper = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: pal.paper,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Une nouvelle page', style: titleFont(30, pal.ink)),
            const SizedBox(height: 14),
            Wrap(spacing: 14, children: [
              for (final (k, n) in freePapers)
                GestureDetector(
                  onTap: () => Navigator.pop(ctx, k),
                  child: Column(children: [
                    Container(
                      width: 74,
                      height: 96,
                      decoration: BoxDecoration(color: pal.paper, borderRadius: BorderRadius.circular(8), border: Border.all(color: pal.line, width: 1.5)),
                      child: ClipRRect(borderRadius: BorderRadius.circular(7), child: CustomPaint(painter: MiniPaper(k, pal.dot))),
                    ),
                    const SizedBox(height: 4),
                    Text(n, style: body(12, pal.ink)),
                  ]),
                ),
            ]),
          ]),
        ),
      ),
    );
    if (paper == null || !context.mounted) return;
    final model = await pickModel(context, title: 'Un modèle ?');
    final p = await store.addFreePage(paper: paper, nb: nb);
    if (model != null && model.$2.isNotEmpty) {
      p.title = model.$1;
      await store.touchFree(p);
      await applyModel(store, 'free:${p.id}', model.$2);
    }
    onSelect(p.id);
  }

}

/// Renommer, déplacer, supprimer une page.
Future<void> pageMenu(BuildContext context, Store store, FreePage p) async {
    final r = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(leading: const Icon(Icons.edit_outlined), title: const Text('Renommer'), onTap: () => Navigator.pop(ctx, 'rename')),
          ListTile(leading: const Icon(Icons.arrow_back_rounded), title: const Text('Avancer'), onTap: () => Navigator.pop(ctx, 'up')),
          ListTile(leading: const Icon(Icons.arrow_forward_rounded), title: const Text('Reculer'), onTap: () => Navigator.pop(ctx, 'down')),
          ListTile(leading: const Icon(Icons.drive_file_move_outline), title: const Text('Ranger dans un autre carnet'), onTap: () => Navigator.pop(ctx, 'move')),
          ListTile(leading: const Icon(Icons.delete_outline_rounded), title: const Text('Supprimer'), onTap: () => Navigator.pop(ctx, 'del')),
        ]),
      ),
    );
    if (r == null || !context.mounted) return;
    switch (r) {
      case 'rename':
        final t = await askText(context, 'Titre de la page', initial: p.title);
        if (t == null) return;
        p.title = t;
        await store.touchFree(p);
        break;
      case 'up':
        await store.moveFree(p, -1);
        break;
      case 'down':
        await store.moveFree(p, 1);
        break;
      case 'move':
        final books = store.activeNotebooks.where((n) => (n.kind == 'pages' || n.kind == 'atelier') && n.id != p.nb).toList();
        if (books.isEmpty) return;
        final to = await showModalBottomSheet<String>(
          context: context,
          builder: (ctx) => SafeArea(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              for (final n in books) ListTile(leading: Icon(Icons.book_rounded, color: Color(n.color)), title: Text(n.title), onTap: () => Navigator.pop(ctx, n.id)),
            ]),
          ),
        );
        if (to == null) return;
        p.nb = to;
        await store.touchFree(p);
        break;
      case 'del':
        p.del = true;
        await store.touchFree(p);
        break;
    }
}

/// Une page libre : un titre, et toute la place pour écrire, dessiner, coller.
class FreePageView extends StatelessWidget {
  final String id;
  const FreePageView({super.key, required this.id});

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final pal = palOf(context);
    final p = store.freePages[id];
    if (p == null || p.del) {
      return const SizedBox.expand();
    }
    // une page faite d'un modèle porte déjà son titre décoré : on garde juste un petit nom discret
    // (dans un carnet de création, le nom reste toujours discret : la page est pour le dessin)
    final styled = store.notebooks[p.nb]?.kind == 'atelier' || store.pageDecos('free:$id').any((d) => d.type == 'text' || d.type == 'shape');
    return Align(
      alignment: styled ? Alignment.bottomRight : Alignment.topLeft,
      child: GestureDetector(
        onTap: () async {
          final t = await askText(context, 'Titre de la page', initial: p.title);
          if (t == null) return;
          p.title = t;
          await store.touchFree(p);
        },
        child: Text(p.title.isEmpty ? (store.notebooks[p.nb]?.kind == 'atelier' ? '' : 'Sans titre') : p.title, style: styled ? body(11, pal.soft.withValues(alpha: .6)) : titleFont(34, p.title.isEmpty ? pal.soft : pal.ink)),
      ),
    );
  }
}

class MiniPaper extends CustomPainter {
  final String pattern;
  final Color c;
  MiniPaper(this.pattern, this.c);
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = c
      ..strokeWidth = 0.8;
    const step = 9.0;
    switch (pattern) {
      case 'dots':
        for (var x = step; x < size.width; x += step) {
          for (var y = step; y < size.height; y += step) {
            canvas.drawCircle(Offset(x, y), 0.9, p);
          }
        }
        break;
      case 'grid':
        for (var x = step; x < size.width; x += step) {
          canvas.drawLine(Offset(x, 0), Offset(x, size.height), p);
        }
        for (var y = step; y < size.height; y += step) {
          canvas.drawLine(Offset(0, y), Offset(size.width, y), p);
        }
        break;
      case 'lines':
        for (var y = 18.0; y < size.height; y += 11) {
          canvas.drawLine(Offset(0, y), Offset(size.width, y), p);
        }
        break;
    }
  }

  @override
  bool shouldRepaint(MiniPaper o) => o.pattern != pattern || o.c != c;
}


/// Une page de « Mes pages » qui continue vers le bas : plusieurs feuilles qui défilent.
class FreeSheets extends StatefulWidget {
  final String id;
  final Widget first;
  const FreeSheets({super.key, required this.id, required this.first});
  @override
  State<FreeSheets> createState() => _FreeSheetsState();
}

class _FreeSheetsState extends State<FreeSheets> {
  final _sc = ScrollController();
  @override
  void dispose() {
    if (Desk.sheet == _sc) Desk.sheet = null;
    _sc.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final desk = DeskScope.of(context);
    final pal = palOf(context);
    final id = widget.id;
    if (Desk.sheet == null || desk.focusPage == 'free:$id' || desk.focusPage.startsWith('free:$id:')) Desk.sheet = _sc;
    final p = store.freePages[id];
    final n = p?.sheets ?? 1;
    // pendant qu'on écrit, la main posée ne doit pas faire glisser la feuille sous le stylet :
    // elle ne défile qu'à deux doigts (voir ZoomBox)
    final canScroll = desk.mode != Mode.pen;
    // le stylet écrit toujours, il ne fait jamais défiler la page : seul le doigt (ou la souris) la fait défiler
    return ScrollConfiguration(
      behavior: ScrollConfiguration.of(context).copyWith(dragDevices: {PointerDeviceKind.touch, PointerDeviceKind.trackpad, PointerDeviceKind.mouse}),
      child: NotificationListener<ScrollEndNotification>(
      onNotification: (s) {
        // la feuille active est celle qu'on regarde : les stickers s'y collent
        final box = context.findRenderObject();
        if (s.metrics.axis == Axis.vertical && box is RenderBox && box.hasSize) {
          final h = box.size.width * pageH / pageW + 14;
          final i = ((s.metrics.pixels + s.metrics.viewportDimension / 2) / h).floor().clamp(0, n - 1) + 1;
          desk.focus(i == 1 ? 'free:$id' : 'free:$id:$i');
        }
        return false;
      },
      child: ListView(
      controller: _sc,
      physics: canScroll ? null : const NeverScrollableScrollPhysics(),
      children: [
        widget.first,
        for (var i = 2; i <= n; i++) ...[
          const SizedBox(height: 14),
          PageSheet(pageKey: 'free:$id:$i', flat: true, child: const SizedBox.expand()),
        ],
        if (p != null)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Center(
              child: TextButton.icon(
                onPressed: () async {
                  p.sheets = n + 1;
                  await store.setPaper('free:$id:${n + 1}', pattern: p.paper);
                  await store.touchFree(p);
                  desk.focus('free:$id:${n + 1}');
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    if (!mounted || !_sc.hasClients) return;
                    final h = (context.findRenderObject() as RenderBox).size.width * pageH / pageW + 14;
                    _sc.animateTo(min(n * h, _sc.position.maxScrollExtent), duration: const Duration(milliseconds: 350), curve: Curves.easeOut);
                  });
                },
                icon: Icon(Icons.keyboard_double_arrow_down_rounded, color: pal.acc),
                label: Text('la page continue', style: body(13, pal.acc, w: FontWeight.w800)),
              ),
            ),
          ),
      ],
      ),
      ),
    );
  }
}
