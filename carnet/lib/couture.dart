import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:image_picker/image_picker.dart';

import 'bac.dart';
import 'canvas.dart';
import 'guides.dart';
import 'ink.dart';
import 'model.dart';
import 'pages/free.dart' show PageMini, pageMenu;
import 'silhouettes.dart';
import 'store.dart';
import 'theme.dart';
import 'tissus.dart';
import 'widgets.dart';

// ================================================================ actions

/// Une photo du bac, rangée dans le carnet (une seule fois, à taille raisonnable).
Future<String> keepImage(Store store, BacItem i) async {
  final id = 'bac-${i.id}';
  if (store.images.containsKey(id)) return id;
  final (b, _, _) = await lighten(i.bytes, i.png ? 720 : 1000, png: i.png, quality: 80);
  return store.addImage(encodeImage(b), as: id);
}

/// Pose une photo en transparence sous la page, pour dessiner par-dessus.
Future<void> traceOn(Store store, String page, BacItem i) async {
  final id = await keepImage(store, i);
  final w = min(480.0, 640 * i.ratio);
  await store.touchGuide(Guide(page: page, type: 'image', img: id, opacity: .42, size: w * 240 / pageW, x: .5, y: .45));
}

/// Les feuilles d'une page libre.
List<String> sheetsOf(FreePage p) => ['free:${p.id}', for (var i = 2; i <= p.sheets; i++) 'free:${p.id}:$i'];

/// Une copie complète de la page, pour essayer autre chose sans abîmer la première.
Future<FreePage> duplicatePage(Store store, FreePage p) async {
  final n = FreePage(title: p.title, paper: p.paper, sheets: p.sheets, nb: p.nb, order: p.order + .5);
  final from = sheetsOf(p), to = sheetsOf(n);
  for (var k = 0; k < from.length; k++) {
    final a = store.inks[from[k]];
    if (a != null) {
      store.inks[to[k]] = InkPage(id: to[k], strokes: [for (final s in a.strokes) s.copy()], fills: [for (final f in a.fills) f.copy()]);
      await store.touchInk(to[k], quiet: true);
    }
    for (final d in store.pageDecos(from[k])) {
      final c = d.copyTo(to[k]);
      store.decos[c.id] = c;
    }
    for (final slot in const ['', '#sil']) {
      final g = store.guide('${from[k]}$slot');
      if (g != null) store.guides['${to[k]}$slot'] = Guide.fromJson({...g.toJson(), 'page': '${to[k]}$slot', 'mod': nowMs()});
    }
    final pa = store.papers[from[k]];
    if (pa != null) store.papers[to[k]] = PaperStyle(id: to[k], color: pa.color, pattern: pa.pattern);
  }
  await store.touchFree(n);
  return n;
}

/// Le dessin de [page] en six petits, sur une nouvelle page : les traits seuls, prêts à être remplis.
Future<FreePage?> sheetOfSix(Store store, FreePage p, String page) async {
  final src = store.inks[page]?.strokes ?? const <Stroke>[];
  if (src.isEmpty) return null;
  final b = strokesBounds(src);
  const cols = 2, rows = 3, m = 34.0;
  const cw = (pageW - m * 2) / cols, ch = (pageH - m * 2) / rows;
  final k = min(1.0, min((cw - 34) / b.width, (ch - 34) / b.height));
  final n = FreePage(title: p.title, paper: p.paper, nb: p.nb, order: p.order + .5);
  final key = 'free:${n.id}';
  final out = <Stroke>[];
  for (var i = 0; i < cols * rows; i++) {
    final c = Offset(m + cw * (i % cols + .5), m + ch * (i ~/ cols + .5));
    for (final s in src) {
      out.add(s.like([
        for (var j = 0; j < s.pts.length; j++)
          switch (j % 3) { 0 => c.dx + (s.pts[j] - b.center.dx) * k, 1 => c.dy + (s.pts[j] - b.center.dy) * k, _ => s.pts[j] },
      ], width: s.soft || s.seam ? s.width * k : max(.9, s.width * max(k, .55)))
        ..drop = s.drop * k
        ..flare = s.flare * k
        ..moveClip(k, c.dx - b.center.dx * k, k, c.dy - b.center.dy * k));
    }
  }
  store.inks[key] = InkPage(id: key, strokes: out);
  await store.touchInk(key, quiet: true);
  await store.setPaper(key, pattern: p.paper);
  await store.touchFree(n);
  return n;
}

/// Une photo devient un tissu de la tissuthèque.
Future<Fabric?> fabricFrom(BuildContext context, Store store, Uint8List raw) async {
  final sq = await Navigator.of(context).push<Uint8List>(MaterialPageRoute(builder: (_) => StoreScope(store: store, child: _SquareCrop(raw))));
  if (sq == null) return null;
  final (b, _, _) = await lighten(await shave(sq, 4), 480, quality: 82);
  final f = Fabric(color: await averageColor(b));
  await store.addImage(encodeImage(b), as: f.img);
  await store.touchFabric(f);
  return f;
}

Future<Uint8List?> _pick(ImageSource s) async {
  final f = await ImagePicker().pickImage(source: s, maxWidth: 2000, maxHeight: 2000, imageQuality: 92);
  return f?.readAsBytes();
}

void _say(BuildContext context, String t) => ScaffoldMessenger.maybeOf(context)
  ?..hideCurrentSnackBar()
  ..showSnackBar(SnackBar(content: Text(t)));

// ================================================================ le bac

/// Quelque chose qu'on tire du tiroir pour le lâcher sur la page.
class _Pull extends StatelessWidget {
  final Widget child, ghost;
  final ValueChanged<Offset> onDrop;
  const _Pull({required this.child, required this.ghost, required this.onDrop});
  @override
  Widget build(BuildContext context) {
    final lifted = FractionalTranslation(translation: const Offset(-.5, -.5), child: Material(color: Colors.transparent, child: Opacity(opacity: .85, child: ghost)));
    void end(DraggableDetails d) => onDrop(d.offset);
    // tiroir à droite : on tire vers la page. Tiroir en bas : on appuie un instant, puis on tire.
    return MediaQuery.sizeOf(context).width >= 900
        ? Draggable<int>(affinity: Axis.horizontal, dragAnchorStrategy: pointerDragAnchorStrategy, feedback: lifted, onDragEnd: end, child: child)
        : LongPressDraggable<int>(delay: const Duration(milliseconds: 280), dragAnchorStrategy: pointerDragAnchorStrategy, feedback: lifted, onDragEnd: end, child: child);
  }
}

/// Le tiroir « Inspirations » : mes photos et mon tableau Pinterest, à côté de la page.
class PhotoDrawer extends StatefulWidget {
  final Future<void> Function(BacItem) onTrace;
  final Future<void> Function(BacItem, {(String, Offset)? at}) onPaste;
  final String nb;
  const PhotoDrawer({super.key, required this.nb, required this.onTrace, required this.onPaste});
  @override
  State<PhotoDrawer> createState() => _PhotoDrawerState();
}

class _PhotoDrawerState extends State<PhotoDrawer> {
  String _sel = '';
  final bac = Bac.it;

  @override
  void initState() {
    super.initState();
    bac.addListener(_changed);
    bac.load();
    final b = StoreScope.read(context).notebooks[widget.nb]?.board ?? '';
    bac.syncBoards([b], every: 1);
  }

  @override
  void dispose() {
    bac.removeListener(_changed);
    super.dispose();
  }

  void _changed() {
    if (!mounted) return;
    setState(() {});
    if (bac.missed > 0 && bac.busy == 0) {
      final n = bac.missed;
      bac.missed = 0;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _say(context, n == 1 ? 'Je n’ai pas trouvé l’image d’un lien partagé : partage plutôt une capture d’écran.' : 'Je n’ai pas trouvé l’image de $n liens partagés : partage plutôt des captures d’écran.');
      });
    }
  }

  Future<void> _addMany(Future<List<Uint8List>> Function() pick) async {
    try {
      final l = await pick();
      for (final b in l) {
        await bac.add(b);
      }
    } catch (e) {
      debugPrint('Bac : $e');
      if (mounted) _say(context, 'Cette image n’a pas pu être ajoutée.');
    }
  }

  Future<void> _link() async {
    final t = await askText(context, 'Lien d’une épingle ou d’une page', hint: 'https://pin.it/…');
    if (t == null || linkIn(t) == null) return;
    try {
      final b = await imageFromLink(t);
      if (b == null) {
        if (mounted) _say(context, 'Je n’ai pas trouvé d’image à cette adresse.');
        return;
      }
      await bac.add(b);
    } catch (e) {
      debugPrint('Lien : $e');
      if (mounted) _say(context, 'Page inaccessible pour l’instant.');
    }
  }

  Future<void> _cut(BacItem i) async {
    final out = await Navigator.of(context).push<Uint8List>(MaterialPageRoute(builder: (_) => StoreScope(store: StoreScope.read(context), child: CutScreen(i.bytes))));
    if (out == null) return;
    final n = await bac.add(out, png: true);
    if (mounted) setState(() => _sel = n.id);
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final pal = palOf(context);
    final sel = bac.byId(_sel);
    final nb = store.notebooks[widget.nb];
    final board = nb?.board ?? '';
    Widget add(IconData icon, String tip, VoidCallback f) => IconButton(tooltip: tip, visualDensity: VisualDensity.compact, onPressed: f, icon: Icon(icon, color: pal.acc, size: 25));
    Widget act(IconData icon, String name, VoidCallback f) => InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: f,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
            child: Column(mainAxisSize: MainAxisSize.min, children: [Icon(icon, size: 21, color: pal.ink), Text(name, style: body(11, pal.ink, w: FontWeight.w800))]),
          ),
        );
    Widget photo(BacItem i) => _Pull(
          ghost: SizedBox(width: _fit(i, 150).$1, height: _fit(i, 150).$2, child: BacPic(i)),
          onDrop: (o) {
            final at = pageAt(o);
            if (at != null) widget.onPaste(i, at: at);
          },
          child: GestureDetector(
            onTap: () => setState(() => _sel = _sel == i.id ? '' : i.id),
            child: Container(
              foregroundDecoration: i.id == _sel ? BoxDecoration(border: Border.all(color: pal.acc, width: 3), borderRadius: BorderRadius.circular(3)) : null,
              child: ClipRRect(borderRadius: BorderRadius.circular(3), child: AspectRatio(aspectRatio: i.ratio, child: BacPic(i))),
            ),
          ),
        );
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14),
        child: nb == null || board.isEmpty
            ? (nb == null
                ? const SizedBox()
                : SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(onPressed: () => linkBoard(context, nb), icon: const Icon(Icons.push_pin_outlined), label: const Text('Relier un tableau Pinterest')),
                  ))
            : Container(
                padding: const EdgeInsets.only(left: 12),
                decoration: BoxDecoration(color: pal.paper, borderRadius: BorderRadius.circular(12), border: Border.all(color: pal.line)),
                child: Row(children: [
                  Icon(Icons.push_pin_rounded, size: 18, color: pal.acc),
                  const SizedBox(width: 8),
                  Expanded(
                    child: InkWell(
                      onTap: () => linkBoard(context, nb),
                      child: Text(board.split('/').last.replaceAll('-', ' '), maxLines: 1, overflow: TextOverflow.ellipsis, style: body(14, pal.ink, w: FontWeight.w800)),
                    ),
                  ),
                  bac.boarding
                      ? Padding(padding: const EdgeInsets.all(14), child: SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2.4, color: pal.acc)))
                      : IconButton(tooltip: 'Chercher les nouvelles épingles', onPressed: () => bac.syncBoards([board], every: 0), icon: Icon(Icons.refresh_rounded, color: pal.ink)),
                ]),
              ),
      ),
      if (board.isNotEmpty && bac.boardNote.isNotEmpty) Padding(padding: const EdgeInsets.fromLTRB(16, 6, 16, 0), child: Text(bac.boardNote, style: body(12.5, pal.ink))),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: Row(children: [
          add(Icons.add_photo_alternate_outlined, 'Ajouter des photos',
              () => _addMany(() async => [for (final f in await ImagePicker().pickMultiImage(maxWidth: 2000, maxHeight: 2000, imageQuality: 92)) await f.readAsBytes()])),
          if (!kIsWeb) add(Icons.photo_camera_outlined, 'Prendre une photo', () => _addMany(() async => [if (await _pick(ImageSource.camera) case final b?) b])),
          if (!kIsWeb) add(Icons.link_rounded, 'Ajouter depuis un lien', _link),
          const Spacer(),
          if (bac.busy > 0) Padding(padding: const EdgeInsets.all(8), child: SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2.4, color: pal.acc))),
        ]),
      ),
      Expanded(
        child: LayoutBuilder(builder: (context, box) {
          final n = max(2, box.maxWidth ~/ 190);
          // chaque photo va dans la colonne la moins longue
          final cols = [for (var c = 0; c < n; c++) <BacItem>[]];
          final len = List.filled(n, 0.0);
          for (final i in bac.items) {
            var c = 0;
            for (var k = 1; k < n; k++) {
              if (len[k] < len[c] - .001) c = k;
            }
            cols[c].add(i);
            len[c] += 1 / i.ratio + .03;
          }
          return SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(14, 2, 14, 14),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              for (final (ci, col) in cols.indexed) ...[
                if (ci > 0) const SizedBox(width: 8),
                Expanded(child: Column(children: [for (final i in col) Padding(padding: const EdgeInsets.only(bottom: 8), child: photo(i))])),
              ],
            ]),
          );
        }),
      ),
      if (sel != null)
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(vertical: 2),
          decoration: BoxDecoration(color: pal.paper, border: Border(top: BorderSide(color: pal.line)), borderRadius: const BorderRadius.vertical(bottom: Radius.circular(24))),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(children: [
              act(Icons.layers_outlined, 'Décalquer', () => widget.onTrace(sel)),
              act(Icons.add_rounded, 'Coller', () => widget.onPaste(sel)),
              act(Icons.content_cut_rounded, 'Détourer', () => _cut(sel)),
              act(Icons.texture_rounded, 'Tissu', () async {
                final desk = DeskScope.of(context);
                final f = await fabricFrom(context, store, sel.bytes);
                if (f == null) return;
                desk.pour(f);
                desk.open('tissus');
              }),
              act(Icons.delete_outline_rounded, 'Enlever', () async {
                final ok = await _confirm(context, 'Enlever cette photo ?', 'Si tu l’as déjà posée sur une page, elle y reste.');
                if (ok) await bac.remove(sel);
              }),
            ]),
          ),
        ),
    ]);
  }
}

(double, double) _fit(BacItem i, double side) => i.ratio >= 1 ? (side, side / i.ratio) : (side * i.ratio, side);

/// Relier (ou changer, ou délier) le tableau Pinterest d'un carnet.
Future<void> linkBoard(BuildContext context, Notebook nb) async {
  final store = StoreScope.read(context);
  final pal = Pal.byId(store.theme);
  final c = TextEditingController(text: nb.board);
  var note = '', busy = false;
  await showDialog<void>(
    context: context,
    builder: (ctx) => StatefulBuilder(builder: (ctx, setS) {
      Future<void> go() async {
        if (busy || c.text.trim().isEmpty) return;
        setS(() {
          busy = true;
          note = '';
        });
        var bad = '';
        try {
          final b = await findBoard(c.text);
          if (b == null) {
            bad = 'Ce n’est pas l’adresse d’un tableau. Ouvre le tableau lui-même, puis copie son lien.';
          } else {
            if (!kIsWeb) await fetchBoard(b); // existe-t-il, est-il visible ?
            nb.board = b;
            await store.touchNotebook(nb);
            Bac.it.syncBoards([b], every: 0);
            if (ctx.mounted) Navigator.pop(ctx);
            return;
          }
        } on BoardMissing {
          bad = 'Je ne trouve pas ce tableau. Vérifie qu’il n’est pas secret, et l’orthographe.';
        } catch (e) {
          debugPrint('Tableau : $e');
          bad = 'Pinterest ne répond pas. Vérifie ta connexion et réessaie.';
        }
        if (ctx.mounted) {
          setS(() {
            busy = false;
            note = bad;
          });
        }
      }

      return AlertDialog(
        backgroundColor: pal.paper,
        title: Text('Mon tableau Pinterest', style: titleFont(28, pal.ink)),
        content: SizedBox(
          width: 440,
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Tu épingles depuis ton téléphone, les images arrivent ici toutes seules.\n\nLe tableau doit être public. Colle son lien, ou écris « pseudo/nom du tableau ».', style: body(14.5, pal.ink)),
            const SizedBox(height: 14),
            TextField(controller: c, autofocus: true, autocorrect: false, decoration: const InputDecoration(hintText: 'https://pin.it/… ou pseudo/couture'), onSubmitted: (_) => go()),
            if (note.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 10), child: Text(note, style: body(13.5, pal.acc, w: FontWeight.w800))),
          ]),
        ),
        actions: [
          if (nb.board.isNotEmpty)
            TextButton(
              onPressed: () async {
                nb.board = '';
                await store.touchNotebook(nb);
                if (ctx.mounted) Navigator.pop(ctx);
              },
              child: const Text('Délier'),
            ),
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Annuler')),
          FilledButton(style: FilledButton.styleFrom(backgroundColor: pal.acc), onPressed: busy ? null : go, child: Text(busy ? 'Je cherche…' : 'Relier')),
        ],
      );
    }),
  );
}

Future<bool> _confirm(BuildContext context, String title, String text) async =>
    await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(title),
        content: Text(text),
        actions: [TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Garder')), FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Enlever'))],
      ),
    ) ??
    false;

/// Une photo du bac, décodée à une taille légère.
class BacPic extends StatelessWidget {
  final BacItem i;
  final BoxFit fit;
  const BacPic(this.i, {super.key, this.fit = BoxFit.cover});
  @override
  Widget build(BuildContext context) =>
      Image(image: ResizeImage(MemoryImage(i.bytes), width: 640, height: 640, policy: ResizeImagePolicy.fit), fit: fit, filterQuality: FilterQuality.medium, gaplessPlayback: true);
}

// ================================================================ les tissus

/// Un échantillon, dessiné exactement comme il remplira le dessin.
class FabricSwatch extends StatelessWidget {
  final Fabric f;
  final double width, height;
  final bool on;
  const FabricSwatch(this.f, {super.key, required this.width, required this.height, this.on = false});
  @override
  Widget build(BuildContext context) {
    final pal = palOf(context);
    return Container(
      width: width,
      height: height,
      foregroundDecoration: BoxDecoration(borderRadius: BorderRadius.circular(8), border: Border.all(color: on ? pal.acc : pal.line, width: on ? 3 : 1)),
      child: ClipRRect(borderRadius: BorderRadius.circular(8), child: RepaintBoundary(child: CustomPaint(painter: _SwatchPainter(f.look, f.scale, f.color)))),
    );
  }
}

class _SwatchPainter extends CustomPainter {
  final String img;
  final double scale;
  final int color;
  _SwatchPainter(this.img, this.scale, this.color) : super(repaint: Tex.rev);
  @override
  void paint(Canvas canvas, Size size) {
    if (Cloth.of(img).sheer) {
      // un fond foncé derrière ce qui est transparent, pour qu'on voie la trame
      canvas.drawRect(Offset.zero & size, Paint()..color = const Color(0xFF857970));
    }
    paintFill(canvas, Fill(color: color, tex: img, scale: scale, runs: [for (var y = 0; y < size.height; y++) ...[y, 0, size.width.ceil() - 1]]));
  }

  @override
  bool shouldRepaint(_SwatchPainter o) => o.img != img || o.scale != scale || o.color != color;
}

/// Nom et reste d'un de mes tissus.
Future<void> editFabric(BuildContext context, Fabric f) async {
  final store = StoreScope.read(context);
  final pal = Pal.byId(store.theme);
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    constraints: const BoxConstraints(maxWidth: 620),
    backgroundColor: pal.paper,
    builder: (ctx) => StoreScope(
      store: store,
      child: StatefulBuilder(
        builder: (ctx, setS) => Padding(
          padding: EdgeInsets.fromLTRB(24, 22, 24, 22 + MediaQuery.viewInsetsOf(ctx).bottom),
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              LayoutBuilder(builder: (_, b) => FabricSwatch(f, width: b.maxWidth, height: 150)),
              TextFormField(initialValue: f.name, decoration: const InputDecoration(labelText: 'Nom'), onChanged: (v) => f.name = v.trim()),
              TextFormField(initialValue: f.size, decoration: const InputDecoration(labelText: 'Ce qu’il en reste', hintText: '60 × 40, 1 m, chute…'), onChanged: (v) => f.size = v.trim()),
              const SizedBox(height: 14),
              Row(children: [
                TextButton.icon(
                  onPressed: () async {
                    if (!await _confirm(ctx, 'Enlever ce tissu ?', 'Les dessins déjà remplis le gardent.')) return;
                    f.del = true;
                    if (ctx.mounted) Navigator.pop(ctx);
                  },
                  icon: const Icon(Icons.delete_outline_rounded),
                  label: const Text('Enlever'),
                ),
                const Spacer(),
                FilledButton(style: FilledButton.styleFrom(backgroundColor: pal.acc), onPressed: () => Navigator.pop(ctx), child: const Text('C’est bon')),
              ]),
            ]),
          ),
        ),
      ),
    ),
  );
  await store.touchFabric(f);
}

/// Cadrer un carré de tissu dans une photo.
class _SquareCrop extends StatefulWidget {
  final Uint8List bytes;
  const _SquareCrop(this.bytes);
  @override
  State<_SquareCrop> createState() => _SquareCropState();
}

class _SquareCropState extends State<_SquareCrop> {
  final _key = GlobalKey();
  bool _busy = false;

  Future<void> _done() async {
    if (_busy) return;
    setState(() => _busy = true);
    final b = _key.currentContext!.findRenderObject() as RenderRepaintBoundary;
    final im = await b.toImage(pixelRatio: 488 / b.size.width);
    final d = await im.toByteData(format: ui.ImageByteFormat.png);
    im.dispose();
    if (mounted) Navigator.pop(context, d!.buffer.asUint8List());
  }

  @override
  Widget build(BuildContext context) {
    final pal = palOf(context);
    return Scaffold(
      backgroundColor: pal.desk,
      appBar: AppBar(
        backgroundColor: pal.desk,
        title: Text('Cadrer le tissu', style: titleFont(26, pal.ink)),
        actions: [Padding(padding: const EdgeInsets.only(right: 12), child: FilledButton(style: FilledButton.styleFrom(backgroundColor: pal.acc), onPressed: _busy ? null : _done, child: const Text('Garder')))],
      ),
      body: LayoutBuilder(builder: (context, box) {
        final s = min(box.maxWidth, box.maxHeight) - 48;
        return Center(
          child: SizedBox(
            width: s,
            height: s,
            child: RepaintBoundary(
              key: _key,
              child: ClipRect(child: InteractiveViewer(maxScale: 8, child: SizedBox(width: s, height: s, child: Image.memory(widget.bytes, fit: BoxFit.cover)))),
            ),
          ),
        );
      }),
    );
  }
}

// ================================================================ détourer

/// Détourer une photo : tout seul sur la tablette, ou en entourant ce qu'on veut garder.
class CutScreen extends StatefulWidget {
  final Uint8List bytes;
  const CutScreen(this.bytes, {super.key});
  @override
  State<CutScreen> createState() => _CutScreenState();
}

class _CutScreenState extends State<CutScreen> {
  ui.Image? _im;
  Uint8List? _out; // résultat à garder
  List<Offset> _poly = [];
  bool _busy = false;
  String _msg = '';
  bool get _auto => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  @override
  void initState() {
    super.initState();
    decodeImage(widget.bytes, side: 1400).then((i) {
      if (mounted) setState(() => _im = i);
    });
    if (_auto) _run();
  }

  @override
  void dispose() {
    _im?.dispose();
    super.dispose();
  }

  Future<void> _run() async {
    setState(() {
      _busy = true;
      _msg = '';
      _poly = [];
    });
    try {
      final r = await Bac.autoCut(widget.bytes);
      if (!mounted) return;
      setState(() {
        _out = r;
        if (r == null) _msg = 'Entoure ce que tu veux garder.';
      });
    } on CutNotReady {
      if (mounted) setState(() => _msg = 'Le détourage automatique se télécharge (la première fois seulement). En attendant, entoure ce que tu veux garder.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _close() async {
    final p = _poly;
    if (p.length < 6) return setState(() => _poly = []);
    setState(() => _busy = true);
    final r = await cutOut(widget.bytes, p);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _out = r;
      _poly = [];
      _msg = '';
    });
  }

  @override
  Widget build(BuildContext context) {
    final pal = palOf(context);
    final im = _im;
    return Scaffold(
      backgroundColor: pal.desk,
      appBar: AppBar(
        backgroundColor: pal.desk,
        title: Text('Détourer', style: titleFont(26, pal.ink)),
        actions: [
          if (_out != null) TextButton(onPressed: () => setState(() => _out = null), child: const Text('Entourer moi-même')),
          if (_out == null && _auto) TextButton(onPressed: _busy ? null : _run, child: const Text('Automatique')),
          Padding(
            padding: const EdgeInsets.only(left: 6, right: 12),
            child: FilledButton(style: FilledButton.styleFrom(backgroundColor: pal.acc), onPressed: _out == null || _busy ? null : () => Navigator.pop(context, _out), child: const Text('Garder')),
          ),
        ],
      ),
      body: Column(children: [
        if (_msg.isNotEmpty) Padding(padding: const EdgeInsets.symmetric(horizontal: 24), child: Text(_msg, textAlign: TextAlign.center, style: body(14, pal.ink))),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Center(
              child: _busy
                  ? CircularProgressIndicator(color: pal.acc)
                  : _out != null
                      ? Image.memory(_out!, gaplessPlayback: true)
                      : im == null
                          ? null
                          : AspectRatio(
                              aspectRatio: im.width / im.height,
                              child: LayoutBuilder(builder: (context, box) {
                                Offset at(Offset p) => Offset(p.dx / box.maxWidth, p.dy / box.maxHeight);
                                return GestureDetector(
                                  onPanStart: (d) => setState(() => _poly = [at(d.localPosition)]),
                                  onPanUpdate: (d) => setState(() => _poly = [..._poly, at(d.localPosition)]),
                                  onPanEnd: (_) => _close(),
                                  child: CustomPaint(foregroundPainter: _LassoPainter(_poly, pal.acc), child: RawImage(image: im, fit: BoxFit.fill)),
                                );
                              }),
                            ),
            ),
          ),
        ),
      ]),
    );
  }
}

class _LassoPainter extends CustomPainter {
  final List<Offset> poly;
  final Color c;
  _LassoPainter(this.poly, this.c);
  @override
  void paint(Canvas canvas, Size size) {
    if (poly.length < 2) return;
    final p = Path()..addPolygon([for (final o in poly) Offset(o.dx * size.width, o.dy * size.height)], false);
    canvas.drawPath(p, Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 6
      ..strokeJoin = StrokeJoin.round);
    canvas.drawPath(p, Paint()
      ..color = c
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..strokeJoin = StrokeJoin.round);
  }

  @override
  bool shouldRepaint(_LassoPainter o) => o.poly != poly;
}

// ================================================================ le panneau, à droite des pages

class CouturePanel extends StatelessWidget {
  final String nb;
  final Future<void> Function(BacItem) onTrace;
  final Future<void> Function(BacItem, {(String, Offset)? at}) onPaste;
  const CouturePanel({super.key, required this.nb, required this.onTrace, required this.onPaste});

  @override
  Widget build(BuildContext context) {
    final desk = DeskScope.of(context);
    final pal = palOf(context);
    final own = Desk.drawer(desk.panel); // ces tiroirs défilent eux-mêmes
    final (title, child) = switch (desk.panel) {
      'photos' => ('Inspirations', PhotoDrawer(nb: nb, onTrace: onTrace, onPaste: onPaste)),
      'sil' => ('Silhouettes', const _SilPanel()),
      'tissus' => ('Tissus', const FabricDrawer()),
      _ => ('Calques', const _LayerPanel()),
    };
    return Material(
      color: pal.card,
      elevation: 6,
      borderRadius: BorderRadius.circular(24),
      child: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 6, 8, 0),
          child: Row(children: [
            Expanded(child: Text(title, style: titleFont(26, pal.ink))),
            IconButton(
              tooltip: 'Fermer le panneau',
              onPressed: () => desk.mode == Mode.deco ? desk.shut() : desk.open(''),
              icon: Icon(Icons.close_rounded, color: pal.soft),
            ),
          ]),
        ),
        Expanded(child: own ? child : SingleChildScrollView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 20), child: SizedBox(width: double.infinity, child: child))),
      ]),
    );
  }
}

class _LayerPanel extends StatelessWidget {
  const _LayerPanel();

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final desk = DeskScope.of(context);
    final pal = palOf(context);
    final page = desk.focusPage;
    final g = store.guide(page), sil = store.guide('$page#sil');

    Widget eye(bool on, VoidCallback f) => IconButton(tooltip: on ? 'Cacher' : 'Montrer', onPressed: f, icon: Icon(on ? Icons.visibility_outlined : Icons.visibility_off_outlined, color: on ? pal.ink : pal.soft));
    Widget box(List<Widget> l, {bool on = false}) => Container(
          margin: const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.fromLTRB(10, 6, 6, 6),
          decoration: BoxDecoration(color: on ? pal.tint.withValues(alpha: .6) : pal.paper, borderRadius: BorderRadius.circular(14), border: Border.all(color: pal.line)),
          child: Column(children: l),
        );

    Widget layer(String name, Guide g, String slot) {
      final image = g.type == 'image', body0 = g.type == 'silhouette';
      Widget slide(String t, double v, double a, double b, void Function(double) f) => Row(children: [
            SizedBox(width: 84, child: Text(t, style: body(12, pal.soft, w: FontWeight.w800))),
            Expanded(
              child: SliderTheme(
                data: SliderTheme.of(context).copyWith(trackHeight: 4),
                child: Slider(
                  value: v.clamp(a, b),
                  min: a,
                  max: b,
                  activeColor: pal.acc,
                  onChanged: (x) {
                    f(x);
                    store.refresh();
                  },
                  onChangeEnd: (_) => store.touchGuide(g),
                ),
              ),
            ),
          ]);
      return box([
        Row(children: [
          Expanded(child: Text(name, style: body(14, pal.ink, w: FontWeight.w800))),
          IconButton(
            tooltip: 'Déplacer',
            onPressed: () => desk.tool == 'placer' && desk.placing == slot ? desk.setTool('bille') : desk.place(slot),
            icon: Icon(Icons.open_with_rounded, color: desk.tool == 'placer' && desk.placing == slot ? pal.acc : pal.ink),
          ),
          if (image)
            IconButton(
              tooltip: 'Retourner',
              onPressed: () {
                g.flip = !g.flip;
                store.touchGuide(g);
              },
              icon: Icon(Icons.flip_rounded, color: pal.ink),
            ),
          eye(g.visible, () => toggleGuide(store, '$page$slot')),
          IconButton(
            tooltip: 'Retirer',
            onPressed: () {
              g.del = true;
              if (desk.tool == 'placer') desk.setTool('bille');
              store.touchGuide(g);
            },
            icon: Icon(Icons.close_rounded, color: pal.soft),
          ),
        ]),
        if (g.visible) ...[
          slide('Visible', g.opacity, .08, 1, (v) => g.opacity = v),
          if (image) slide('Taille', g.size, 40, 480, (v) => g.size = v),
          if (image) slide('Rotation', g.rot, -180, 180, (v) => g.rot = v.abs() < 4 ? 0 : v),
          if (body0) slide('Taille', g.size, 200, 1500, (v) => g.size = v),
          if (body0) slide('Largeur', g.spacing, .7, 1.6, (v) => g.spacing = v),
        ],
      ]);
    }

    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      box([
        Row(children: [
          Expanded(child: Text('Mon dessin', style: body(14, pal.ink, w: FontWeight.w800))),
          eye(!desk.hideInk, desk.toggleInk),
        ]),
      ], on: true),
      if (g != null) layer(g.type == 'image' ? 'Image' : 'Calque', g, ''),
      if (sil != null) layer('Silhouette', sil, '#sil'),
      if (g == null) TextButton.icon(onPressed: () => desk.open('photos'), icon: const Icon(Icons.photo_outlined), label: const Text('Une photo à décalquer')),
      if (sil == null) TextButton.icon(onPressed: () => desk.open('sil'), icon: const Icon(Icons.accessibility_new_rounded), label: const Text('Une silhouette')),
      TextButton.icon(onPressed: () => showGuideSheet(context, page), icon: const Icon(Icons.grid_on_rounded), label: const Text('Grille, lettrage, motifs…')),
    ]);
  }
}

class _SilPanel extends StatelessWidget {
  const _SilPanel();

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final desk = DeskScope.of(context);
    final pal = palOf(context);
    final page = desk.focusPage;
    final cur = store.guide('$page#sil');
    final mine = store.images.keys.where((k) => k.startsWith('sil-') && !store.settings.hidden.contains(k)).toList()..sort();

    Future<void> set(Guide g) => store.touchGuide(g);
    Guide pic(String id) => Guide(page: '$page#sil', type: 'image', img: id, opacity: .4, size: 200, x: .5, y: .5);

    Widget tile(String name, Widget child, bool on, VoidCallback f, {VoidCallback? onLong}) => GestureDetector(
          onTap: f,
          onLongPress: onLong,
          child: SizedBox(
            width: 142,
            child: Column(children: [
              Container(
                height: 140,
                width: 142,
                padding: const EdgeInsets.all(7),
                decoration: BoxDecoration(color: pal.paper, borderRadius: BorderRadius.circular(12), border: Border.all(color: on ? pal.acc : pal.line, width: on ? 2.5 : 1)),
                child: Center(child: child),
              ),
              const SizedBox(height: 4),
              Text(name, style: body(12.5, pal.ink, w: FontWeight.w800)),
            ]),
          ),
        );

    Widget figure(String k, String n) => tile(n, CustomPaint(size: const Size(100, 126), painter: SilhouettePainter(k, pal)), cur?.type == 'silhouette' && cur?.motif == k, () {
          final keep = cur?.type == 'silhouette' && silhouetteBox(cur!.motif).height == silhouetteBox(k).height; // face, dos, profil : même place, même taille
          set(Guide(
              page: '$page#sil',
              type: 'silhouette',
              motif: k,
              opacity: .9,
              size: keep ? cur.size : (k.endsWith('buste') ? 660 : k == 'micky' ? 520 : 810),
              spacing: keep ? cur.spacing : 1,
              x: keep ? cur.x : .5,
              y: keep ? cur.y : .5));
        });

    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      // la largeur se règle ici, sous les yeux
      if (cur?.type == 'silhouette')
        Row(children: [
          Text('Largeur', style: body(13, pal.ink, w: FontWeight.w800)),
          Expanded(
            child: Slider(
              value: cur!.spacing.clamp(.7, 1.6),
              min: .7,
              max: 1.6,
              activeColor: pal.acc,
              onChanged: (v) {
                cur.spacing = v;
                store.refresh();
              },
              onChangeEnd: (_) => store.touchGuide(cur),
            ),
          ),
        ]),
      for (final g in const ['Femme', 'Homme']) ...[
        Label(g, pal.soft),
        const SizedBox(height: 6),
        Wrap(spacing: 12, runSpacing: 10, children: [for (final (k, n, h) in silhouettes) if (h == g) figure(k, n)]),
        const SizedBox(height: 14),
      ],
      Label('et aussi', pal.soft),
      const SizedBox(height: 6),
      Wrap(spacing: 12, runSpacing: 12, children: [
      tile('Aucune', Icon(Icons.crop_portrait_rounded, size: 52, color: pal.line), cur == null, () {
        if (cur == null) return;
        cur.del = true;
        set(cur);
      }),
      for (final (k, n, h) in silhouettes)
        if (h == 'Autres') figure(k, n),
      for (final id in mine)
        tile('À moi', Image.memory(store.imageBytes(id)!, fit: BoxFit.contain), cur?.img == id, () => set(pic(id)), onLong: () async {
          if (!await _confirm(context, 'Enlever cette silhouette ?', 'Les pages qui l’utilisent la gardent.')) return;
          store.settings.hidden.add(id);
          await store.touchSettings();
        }),
      tile('Une photo', Icon(Icons.photo_camera_back_outlined, size: 44, color: pal.soft), false, () async {
        final b = await _pick(ImageSource.gallery);
        if (b == null) return;
        final (j, _, _) = await lighten(b, 1000, quality: 80);
        await set(pic(await store.addImage(encodeImage(j), as: 'sil-${newId()}')));
      }),
      tile('Mon dessin', Icon(Icons.gesture_rounded, size: 44, color: pal.soft), false, () async {
        final strokes = store.inks[page]?.strokes ?? const <Stroke>[];
        if (strokes.isEmpty) return _say(context, 'Dessine d’abord ta silhouette sur la page.');
        final id = await store.addImage(encodeImage(await _drawing(strokes)), as: 'sil-${newId()}');
        final b = strokesBounds(strokes).inflate(4);
        store.snapshot(page);
        store.ink(page).strokes.clear(); // le dessin devient le calque
        await store.touchInk(page);
        await set(pic(id)
          ..size = b.width * 240 / pageW
          ..x = b.center.dx / pageW
          ..y = b.center.dy / pageH);
      }),
      ]),
    ]);
  }
}

/// Des traits en image transparente.
Future<Uint8List> _drawing(List<Stroke> strokes) async {
  final b = strokesBounds(strokes).inflate(4);
  final k = min(2.0, 1100 / max(b.width, b.height));
  final rec = ui.PictureRecorder();
  final c = Canvas(rec)
    ..scale(k)
    ..translate(-b.left, -b.top);
  for (final s in strokes) {
    paintStroke(c, s);
  }
  final im = await rec.endRecording().toImage(max(1, (b.width * k).ceil()), max(1, (b.height * k).ceil()));
  final d = await im.toByteData(format: ui.ImageByteFormat.png);
  im.dispose();
  return d!.buffer.asUint8List();
}

/// Le tiroir « Tissus » : on en touche un, on le verse dans une forme, on le règle.
class FabricDrawer extends StatefulWidget {
  const FabricDrawer({super.key});
  @override
  State<FabricDrawer> createState() => _FabricDrawerState();
}

class _FabricDrawerState extends State<FabricDrawer> {
  static String part = 'col'; // réglage ouvert
  static int ink = 0; // encre du motif qu'on colore
  static String family = 'Fleuris'; // tissus montrés

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final desk = DeskScope.of(context);
    final pal = palOf(context);
    final look = desk.look;

    void set(void Function(Cloth) f, {bool done = true}) => desk.retouch(store, (l) {
          final c = Cloth.of(l.look).copy();
          f(c);
          l.tex = c.id;
          if (c.color != 0) l.color = c.color;
        }, done: done);

    Widget pad(Widget child) => Padding(padding: const EdgeInsets.symmetric(horizontal: 14), child: child);

    Widget editor() {
      final c = Cloth.of(look!.look);
      Widget slide(String t, double v, double a, double b, void Function(double, bool) f) => pad(Row(children: [
            SizedBox(width: 92, child: Text(t, style: body(12.5, pal.ink, w: FontWeight.w800))),
            Expanded(
              child: SliderTheme(
                data: SliderTheme.of(context).copyWith(trackHeight: 4),
                child: Slider(value: v.clamp(a, b), min: a, max: b, activeColor: pal.acc, onChanged: (x) => f(x, false), onChangeEnd: (x) => f(x, true)),
              ),
            ),
          ]));
      Widget dots(int cur, ValueChanged<int> f, {bool none = false}) {
        Widget dot(Widget? child, bool on, VoidCallback tap, {Color? c, Gradient? g}) => GestureDetector(
              onTap: tap,
              child: Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(color: c, gradient: g, shape: BoxShape.circle, border: Border.all(color: on ? pal.ink : pal.line, width: on ? 3 : 1.2)),
                child: child,
              ),
            );
        return Wrap(spacing: 7, runSpacing: 7, children: [
          if (none) dot(Icon(Icons.close_rounded, size: 17, color: pal.soft), cur == 0, () => f(0), c: pal.paper),
          for (final d in {...dyes, ...store.settings.palette}) dot(null, cur == d, () => f(d), c: Color(d)),
          dot(null, false, () async {
            final d = await pickColor(context, store, title: 'Couleur du tissu');
            if (d != null) f(d);
          }, g: const SweepGradient(colors: [Colors.red, Colors.yellow, Colors.green, Colors.cyan, Colors.blue, Colors.purple, Colors.red])),
        ]);
      }

      Widget layer(Fill f, int i, int n) {
        final on = desk.poured.any((x) => identical(x, f));
        final k = Cloth.of(f.tex);
        final name = f.tex.isEmpty ? 'Couleur' : [textureName(k.base), patternName(k.pat)].where((t) => t.isNotEmpty).join(' · ');
        Widget b(IconData i, String tip, VoidCallback? f) => IconButton(
            tooltip: tip, visualDensity: VisualDensity.compact, padding: EdgeInsets.zero, constraints: const BoxConstraints(minWidth: 34, minHeight: 38), onPressed: f, icon: Icon(i, size: 20, color: f == null ? pal.line : pal.ink));
        return pad(Container(
          margin: const EdgeInsets.only(bottom: 6),
          decoration: BoxDecoration(color: on ? pal.tint.withValues(alpha: .6) : pal.paper, borderRadius: BorderRadius.circular(12), border: Border.all(color: on ? pal.acc : pal.line)),
          child: Row(children: [
            Expanded(
              child: InkWell(
                onTap: () => desk.take(store, f),
                child: Row(children: [
                  Padding(
                    padding: const EdgeInsets.all(5),
                    child: FabricSwatch(Fabric(id: '-', tex: f.tex.isEmpty ? Cloth(base: 'uni', color: f.color).id : f.tex, color: f.color, scale: f.scale * .7, mod: 1, order: 0), width: 54, height: 38),
                  ),
                  const SizedBox(width: 4),
                  Expanded(child: Text(name, maxLines: 2, overflow: TextOverflow.ellipsis, style: body(12.5, pal.ink, w: FontWeight.w800))),
                ]),
              ),
            ),
            b(Icons.keyboard_arrow_up_rounded, 'Monter', i == 0 ? null : () => desk.moveLayer(store, f, 1)),
            b(Icons.keyboard_arrow_down_rounded, 'Descendre', i == n - 1 ? null : () => desk.moveLayer(store, f, -1)),
            b(Icons.close_rounded, 'Enlever la couche', () => desk.dropLayer(store, f)),
          ]),
        ));
      }

      Widget thumb(String name, Cloth k, bool on, VoidCallback f, {double scale = .62}) => GestureDetector(
            onTap: f,
            child: SizedBox(
              width: 66,
              child: Column(children: [
                FabricSwatch(Fabric(id: '-', tex: k.id, color: k.color == 0 ? look.color : k.color, scale: scale, mod: 1, order: 0), width: 66, height: 50, on: on),
                const SizedBox(height: 2),
                Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: body(10.5, pal.ink, w: FontWeight.w700)),
              ]),
            ),
          );
      Widget rows(List<Widget> l) => SizedBox(
            height: 142,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              itemCount: (l.length + 1) ~/ 2,
              separatorBuilder: (_, __) => const SizedBox(width: 8),
              itemBuilder: (_, i) => Column(children: [l[i * 2], const SizedBox(height: 4), if (i * 2 + 1 < l.length) l[i * 2 + 1]]),
            ),
          );
      final tabs = [('col', 'Couleur'), ('pat', 'Motif'), ('tex', 'Texture'), ('couches', 'Couches')];
      final inks = patternInks[c.pat] ?? const <String>[];
      final at = ink < inks.length ? ink : 0;
      final mine = c.photo ? c.base : '';
      return Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
        pad(Row(children: [
          Expanded(child: LayoutBuilder(builder: (_, b) => FabricSwatch(look, width: b.maxWidth, height: 58))),
          const SizedBox(width: 8),
          OutlinedButton(
            onPressed: () async {
              final f = Fabric(name: look.name.isEmpty ? [textureName(c.base), patternName(c.pat)].where((t) => t.isNotEmpty).join(' · ') : look.name, tex: look.look, color: look.color, scale: look.scale);
              await store.touchFabric(f);
              if (mounted) setState(() => family = 'À moi');
              if (context.mounted) _say(context, 'Gardé dans mes tissus.');
            },
            child: const Text('Garder'),
          ),
        ])),
        const SizedBox(height: 6),
        pad(Row(children: [
          for (final (v, i, n) in const [(false, Icons.format_color_fill_rounded, 'Remplacer'), (true, Icons.library_add_outlined, 'Par-dessus')])
            Expanded(
              child: Padding(
                padding: EdgeInsets.only(left: v ? 6 : 0),
                child: InkWell(
                  borderRadius: BorderRadius.circular(10),
                  onTap: () => desk.setOver(v),
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 7),
                    decoration: BoxDecoration(color: desk.over == v ? pal.tint : pal.paper, borderRadius: BorderRadius.circular(10), border: Border.all(color: desk.over == v ? pal.acc : pal.line)),
                    child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [Icon(i, size: 17, color: pal.ink), const SizedBox(width: 6), Flexible(child: Text(n, maxLines: 1, overflow: TextOverflow.fade, softWrap: false, style: body(12.5, pal.ink, w: FontWeight.w800)))]),
                  ),
                ),
              ),
            ),
        ])),
        const SizedBox(height: 6),
        pad(FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(children: [
            for (final (k, n) in tabs)
              InkWell(
                borderRadius: BorderRadius.circular(999),
                onTap: () => setState(() => part = k),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
                  decoration: BoxDecoration(color: part == k ? pal.tint : Colors.transparent, borderRadius: BorderRadius.circular(999)),
                  child: Text(n, style: body(13.5, part == k ? pal.ink : pal.soft, w: FontWeight.w800)),
                ),
              ),
          ]),
        )),
        const SizedBox(height: 8),
        ...switch (part) {
          'col' => [
              pad(dots(c.color, (d) => set((k) => k.color = d), none: c.photo)),
              slide('Transparence', 1 - c.opacity, 0, .9, (v, d) => set((k) => k.opacity = 1 - v, done: d)),
            ],
          'couches' => [
              if (desk.layers(store).isEmpty) pad(Padding(padding: const EdgeInsets.only(bottom: 10), child: Text('Remplis une forme, ou touche « Retoucher » puis une forme déjà remplie.', style: body(13, pal.soft)))),
              for (final (i, f) in desk.layers(store).reversed.indexed) layer(f, i, desk.layers(store).length),
              const SizedBox(height: 6),
            ],
          'pat' => [
              rows([
                thumb('Uni', c.copy()..pat = '', c.pat.isEmpty, () => set((k) => k.pat = '')),
                for (final (k, n, _) in patterns) thumb(n, c.copy()..pat = k..patScale = .7, c.pat == k, () => set((x) => x.pat = k), scale: .5),
              ]),
              if (c.pat.isNotEmpty) ...[
                slide('Taille', c.patScale, .25, 2.5, (v, d) => set((k) => k.patScale = v, done: d)),
                if (inks.length > 1)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: pad(Wrap(spacing: 6, runSpacing: 6, children: [
                      for (final (i, n) in inks.indexed)
                        InkWell(
                          borderRadius: BorderRadius.circular(999),
                          onTap: () => setState(() => ink = i),
                          child: Container(
                            padding: const EdgeInsets.fromLTRB(6, 5, 11, 5),
                            decoration: BoxDecoration(color: at == i ? pal.tint : pal.paper, borderRadius: BorderRadius.circular(999), border: Border.all(color: at == i ? pal.acc : pal.line)),
                            child: Row(mainAxisSize: MainAxisSize.min, children: [
                              Container(width: 16, height: 16, decoration: BoxDecoration(color: Color([c.patColor, c.leaf, c.heart][i]), shape: BoxShape.circle, border: Border.all(color: pal.line))),
                              const SizedBox(width: 6),
                              Text(n, style: body(12, pal.ink, w: FontWeight.w800)),
                            ]),
                          ),
                        ),
                    ])),
                  ),
                pad(dots([c.patColor, c.leaf, c.heart][at], (d) => set((k) => switch (at) { 0 => k.patColor = d, 1 => k.leaf = d, _ => k.heart = d }))),
                const SizedBox(height: 10),
              ],
            ],
          _ => [
              rows([
                for (final (k, n) in textures) thumb(n, c.copy()..base = k..pat = ''..color = c.color == 0 ? look.color : c.color, c.base == k, () => set((x) {
                      x.base = k;
                      if (x.color == 0) x.color = look.color;
                    })),
                if (mine.isNotEmpty) thumb('Ma photo', Cloth(base: mine, color: 0), true, () {}),
              ]),
              slide('Taille', look.scale, .3, 2.5, (v, d) => desk.retouch(store, (l) => l.scale = v, done: d)),
            ],
        },
      ]);
    }

    Widget tile(Fabric f, {VoidCallback? onLong}) => _Pull(
          ghost: FabricSwatch(f, width: 90, height: 90),
          onDrop: (o) async {
            final at = pageAt(o);
            if (at == null) return;
            desk.pour(f);
            await pourAt(store, desk, at.$1, at.$2);
          },
          child: GestureDetector(
            onTap: () => desk.pour(f),
            child: SizedBox(
              width: 94,
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Stack(children: [
                  FabricSwatch(f, width: 94, height: 72, on: desk.fabric == f.id),
                  if (onLong != null)
                    Positioned(
                      right: 0,
                      top: 0,
                      child: GestureDetector(
                        onTap: onLong,
                        child: Container(
                          margin: const EdgeInsets.all(4),
                          padding: const EdgeInsets.all(3),
                          decoration: BoxDecoration(color: pal.paper.withValues(alpha: .85), shape: BoxShape.circle),
                          child: Icon(Icons.more_horiz_rounded, size: 17, color: pal.ink),
                        ),
                      ),
                    ),
                ]),
                const SizedBox(height: 3),
                Text([f.name, f.size].where((t) => t.isNotEmpty).join(' · '), maxLines: 1, overflow: TextOverflow.ellipsis, style: body(11.5, pal.ink, w: FontWeight.w800)),
              ]),
            ),
          ),
        );
    Widget button(IconData i, String n, bool on, VoidCallback f) => GestureDetector(
          onTap: f,
          child: SizedBox(
            width: 94,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Container(
                width: 94,
                height: 72,
                decoration: BoxDecoration(color: pal.paper, borderRadius: BorderRadius.circular(8), border: Border.all(color: on ? pal.acc : pal.line, width: on ? 3 : 1)),
                child: Icon(i, color: pal.acc),
              ),
              const SizedBox(height: 3),
              Text(n, maxLines: 1, style: body(11.5, pal.ink, w: FontWeight.w800)),
            ]),
          ),
        );
    Future<void> shoot(ImageSource s) async {
      try {
        final b = await _pick(s);
        if (b == null || !context.mounted) return;
        final f = await fabricFrom(context, store, b);
        if (f != null) desk.pour(f);
      } catch (e) {
        debugPrint('Tissu : $e');
        if (context.mounted) _say(context, 'Cette photo n’a pas pu être ajoutée.');
      }
    }

    // toutes les familles d'un coup d'œil, sans rien à faire défiler
    final families = Padding(
      padding: const EdgeInsets.fromLTRB(12, 7, 12, 5),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: Row(children: [
          for (final n in [for (final g in readyGroups) g.$1, 'À moi'])
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 2),
              child: InkWell(
                borderRadius: BorderRadius.circular(999),
                onTap: () => setState(() => family = n),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  decoration: BoxDecoration(color: family == n ? pal.acc : pal.paper, borderRadius: BorderRadius.circular(999), border: Border.all(color: family == n ? pal.acc : pal.line)),
                  child: Text(n, style: body(12.5, family == n ? Colors.white : pal.ink, w: FontWeight.w800)),
                ),
              ),
            ),
        ]),
      ),
    );
    final list = SingleChildScrollView(
      key: ValueKey(family),
      padding: const EdgeInsets.fromLTRB(14, 6, 14, 18),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (look == null) Padding(padding: const EdgeInsets.only(bottom: 10), child: Text('Touche un tissu, puis une forme fermée de ton dessin.', style: body(13, pal.soft))),
        Wrap(spacing: 9, runSpacing: 10, children: [
          if (family == 'À moi') ...[
            if (!kIsWeb) button(Icons.photo_camera_outlined, 'Photographier', false, () => shoot(ImageSource.camera)),
            button(Icons.photo_library_outlined, 'Galerie', false, () => shoot(ImageSource.gallery)),
            for (final f in store.activeFabrics) tile(f, onLong: () => editFabric(context, f)),
          ] else
            for (final f in readyGroups.firstWhere((g) => g.$1 == family, orElse: () => readyGroups.first).$2) tile(f),
          button(Icons.format_color_reset_outlined, 'Vider la forme', desk.fabric == 'none', () => desk.pour(null)),
        ]),
      ]),
    );
    final choice = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [families, Expanded(child: SizedBox(width: double.infinity, child: list))]);
    if (look == null) return choice;
    return LayoutBuilder(builder: (context, b) {
      if (b.maxWidth > 560) {
        // tiroir du bas : les réglages à gauche, les tissus à droite
        return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(child: SingleChildScrollView(child: editor())),
          Expanded(child: choice),
        ]);
      }
      return Column(children: [
        ConstrainedBox(constraints: BoxConstraints(maxHeight: b.maxHeight * .68), child: SingleChildScrollView(child: editor())),
        Divider(height: 1, color: pal.line),
        Expanded(child: choice),
      ]);
    });
  }
}

// ================================================================ les pages

/// La bande du bas : toutes les pages en petit, et de quoi en ajouter.
class PageStrip extends StatelessWidget {
  final String nb;
  final List<String> open; // pages à l'écran
  final ValueChanged<String> onOpen;
  final VoidCallback onAdd;
  const PageStrip({super.key, required this.nb, required this.open, required this.onOpen, required this.onAdd});

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final pal = palOf(context);
    final pages = store.nbPages(nb);
    const h = 78.0, w = h * pageW / pageH;
    return Center(
      child: ListView(
        scrollDirection: Axis.horizontal,
        shrinkWrap: true,
        children: [
          for (final p in pages)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 3),
              child: Tooltip(
                message: p.title.isEmpty ? 'Page' : p.title,
                triggerMode: TooltipTriggerMode.manual,
                child: GestureDetector(
                  onTap: () => onOpen(p.id),
                  onLongPress: () => pageMenu(context, store, p),
                  child: Container(
                    width: w,
                    foregroundDecoration: BoxDecoration(border: Border.all(color: open.contains(p.id) ? pal.ink : pal.line, width: open.contains(p.id) ? 2.5 : 1), borderRadius: BorderRadius.circular(5)),
                    child: ClipRRect(borderRadius: BorderRadius.circular(5), child: PageMini('free:${p.id}')),
                  ),
                ),
              ),
            ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 3),
            child: Tooltip(
              message: 'Une page de plus',
              child: InkWell(
                onTap: onAdd,
                child: Container(
                  width: w,
                  decoration: BoxDecoration(color: pal.paper.withValues(alpha: .8), borderRadius: BorderRadius.circular(5), border: Border.all(color: pal.line)),
                  child: Icon(Icons.add_rounded, color: pal.acc),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// La place d'une page pas encore commencée.
class NextPage extends StatelessWidget {
  final int half; // -1 à gauche, 1 à droite, 0 seule
  final VoidCallback onAdd;
  const NextPage({super.key, required this.half, required this.onAdd});
  @override
  Widget build(BuildContext context) {
    final pal = palOf(context);
    const r = Radius.circular(8);
    return AspectRatio(
      aspectRatio: pageW / pageH,
      child: GestureDetector(
        onTap: onAdd,
        child: Container(
          decoration: BoxDecoration(color: Color.lerp(pal.paper, pal.desk, .35), borderRadius: BorderRadius.horizontal(left: half == 1 ? Radius.zero : r, right: half == -1 ? Radius.zero : r)),
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            Icon(Icons.add_rounded, size: 46, color: pal.acc),
            Text('Nouvelle page', style: body(15, pal.ink, w: FontWeight.w800)),
          ]),
        ),
      ),
    );
  }
}

/// Décliner : la page entière, ou six petits dessins à remplir.
Future<FreePage?> declineSheet(BuildContext context, FreePage p, String page) async {
  final store = StoreScope.read(context);
  final pal = Pal.byId(store.theme);
  final r = await showModalBottomSheet<String>(
    context: context,
    backgroundColor: pal.paper,
    constraints: const BoxConstraints(maxWidth: 520),
    builder: (ctx) => SafeArea(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        const SizedBox(height: 8),
        ListTile(leading: const Icon(Icons.copy_rounded), title: const Text('Une copie de la page'), onTap: () => Navigator.pop(ctx, 'copy')),
        ListTile(leading: const Icon(Icons.grid_view_rounded), title: const Text('Six petits à remplir'), onTap: () => Navigator.pop(ctx, 'six')),
        const SizedBox(height: 8),
      ]),
    ),
  );
  if (r == null) return null;
  if (r == 'copy') return duplicatePage(store, p);
  // chaque petit dessin se remplit à part : le miroir s'éteint
  if (Desk.main?.mirror ?? false) Desk.main!.toggleMirror();
  return sheetOfSix(store, p, page);
}
