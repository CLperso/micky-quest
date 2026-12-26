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
import 'pages/free.dart' show PageMini;
import 'silhouettes.dart';
import 'store.dart';
import 'theme.dart';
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
      out.add(Stroke(color: s.color, width: max(.9, s.width * max(k, .55)), tool: s.tool, angle: s.angle, pts: [
        for (var j = 0; j < s.pts.length; j++)
          switch (j % 3) { 0 => c.dx + (s.pts[j] - b.center.dx) * k, 1 => c.dy + (s.pts[j] - b.center.dy) * k, _ => s.pts[j] },
      ]));
    }
  }
  store.inks[key] = InkPage(id: key, strokes: out);
  await store.touchInk(key, quiet: true);
  await store.setPaper(key, pattern: p.paper);
  await store.touchFree(n);
  return n;
}

/// Une page de croquis : les deux photos tirées, et six cases pour les idées.
Future<FreePage> mixPage(Store store, String nb, BacItem a, BacItem b, Pal pal) async {
  final p = await store.addFreePage(title: 'Mélange', paper: 'plain', nb: nb);
  final key = 'free:${p.id}';
  var z = 1;
  void put(Deco d) {
    d.z = z++;
    store.decos[d.id] = d;
  }

  for (final (i, it) in [a, b].indexed) {
    final (w, h) = _fit(it, 196);
    put(Deco(page: key, type: 'image', x: i == 0 ? 176 : 424, y: 146, w: w, h: h, style: {'img': await keepImage(store, it), 'shape': 'plain'}));
  }
  for (final r in mixBoxes) {
    put(Deco(page: key, type: 'frame', x: r.center.dx, y: r.center.dy, w: r.width, h: r.height, style: {'pattern': 'thin', 'color': Color.lerp(pal.line, pal.soft, .35)!.toARGB32()}));
  }
  await store.commit();
  return p;
}

final mixBoxes = [
  for (var r = 0; r < 2; r++)
    for (var c = 0; c < 3; c++) Rect.fromLTWH(36 + c * 180, 322 + r * 258, 168, 244),
];

(double, double) _fit(BacItem i, double side) => i.ratio >= 1 ? (side, side / i.ratio) : (side * i.ratio, side);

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

/// La page « Inspirations » : mes photos, telles quelles, côte à côte.
class BacPage extends StatefulWidget {
  final Future<void> Function(BacItem) onTrace, onPaste;
  final ValueChanged<Fabric> onFabric;
  const BacPage({super.key, required this.onTrace, required this.onPaste, required this.onFabric});
  @override
  State<BacPage> createState() => _BacPageState();
}

class _BacPageState extends State<BacPage> {
  String _sel = '';
  final bac = Bac.it;

  @override
  void initState() {
    super.initState();
    bac.addListener(_changed);
    bac.load();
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
    // deux colonnes : chaque photo va dans la moins longue
    final cols = [<BacItem>[], <BacItem>[]];
    final len = [0.0, 0.0];
    for (final i in bac.items) {
      final c = len[0] <= len[1] ? 0 : 1;
      cols[c].add(i);
      len[c] += 1 / i.ratio + .03;
    }
    Widget add(IconData icon, String tip, VoidCallback f) => IconButton(tooltip: tip, onPressed: f, icon: Icon(icon, color: pal.acc, size: 26));
    Widget act(IconData icon, String name, VoidCallback f) => InkWell(
          borderRadius: BorderRadius.circular(999),
          onTap: f,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
            child: Row(mainAxisSize: MainAxisSize.min, children: [Icon(icon, size: 20, color: pal.ink), const SizedBox(width: 6), Text(name, style: body(13.5, pal.ink, w: FontWeight.w800))]),
          ),
        );
    return Stack(children: [
      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          add(Icons.add_photo_alternate_outlined, 'Ajouter des photos', () => _addMany(() async => [for (final f in await ImagePicker().pickMultiImage(maxWidth: 2000, maxHeight: 2000, imageQuality: 92)) await f.readAsBytes()])),
          if (!kIsWeb) add(Icons.photo_camera_outlined, 'Prendre une photo', () => _addMany(() async => [if (await _pick(ImageSource.camera) case final b?) b])),
          if (!kIsWeb) add(Icons.link_rounded, 'Ajouter depuis un lien', _link),
          const Spacer(),
          if (bac.busy > 0) SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.4, color: pal.acc)),
        ]),
        const SizedBox(height: 6),
        Expanded(
          child: SingleChildScrollView(
            padding: EdgeInsets.only(bottom: sel == null ? 0 : 70),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              for (final (ci, col) in cols.indexed) ...[
                if (ci == 1) const SizedBox(width: 8),
                Expanded(
                  child: Column(children: [
                    for (final i in col)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: GestureDetector(
                          onTap: () => setState(() => _sel = _sel == i.id ? '' : i.id),
                          onDoubleTap: () => widget.onTrace(i),
                          child: Container(
                            foregroundDecoration: i.id == _sel ? BoxDecoration(border: Border.all(color: pal.acc, width: 3), borderRadius: BorderRadius.circular(3)) : null,
                            child: ClipRRect(borderRadius: BorderRadius.circular(3), child: AspectRatio(aspectRatio: i.ratio, child: BacPic(i))),
                          ),
                        ),
                      ),
                  ]),
                ),
              ],
            ]),
          ),
        ),
      ]),
      if (sel != null)
        Positioned(
          left: 0,
          right: 0,
          bottom: 6,
          child: Center(
            child: FittedBox(
              child: Material(
                color: pal.card,
                elevation: 6,
                shadowColor: Colors.black38,
                borderRadius: BorderRadius.circular(999),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    act(Icons.layers_outlined, 'Décalquer', () => widget.onTrace(sel)),
                    act(Icons.content_cut_rounded, 'Détourer', () => _cut(sel)),
                    act(Icons.add_rounded, 'Coller', () => widget.onPaste(sel)),
                    act(Icons.texture_rounded, 'Tissu', () async {
                      final f = await fabricFrom(context, store, sel.bytes);
                      if (f != null) widget.onFabric(f);
                    }),
                    IconButton(
                      tooltip: 'Enlever du bac',
                      icon: Icon(Icons.delete_outline_rounded, color: pal.soft),
                      onPressed: () async {
                        final ok = await _confirm(context, 'Enlever cette photo du bac ?', 'Si tu l’as déjà posée sur une page, elle y reste.');
                        if (ok) await bac.remove(sel);
                      },
                    ),
                  ]),
                ),
              ),
            ),
          ),
        ),
    ]);
  }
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

/// Deux photos tirées au hasard, à marier.
class MixDraft extends StatelessWidget {
  final (String, String) pair;
  final ValueChanged<(String, String)> onPair;
  final Future<void> Function(BacItem, BacItem) onSketch;
  const MixDraft({super.key, required this.pair, required this.onPair, required this.onSketch});

  static void roll(ValueChanged<(String, String)> onPair) {
    final p = Bac.it.pair();
    if (p != null) onPair((p.$1.id, p.$2.id));
  }

  @override
  Widget build(BuildContext context) {
    final pal = palOf(context);
    return ListenableBuilder(
      listenable: Bac.it,
      builder: (context, _) {
        final a = Bac.it.byId(pair.$1), b = Bac.it.byId(pair.$2);
        final ready = Bac.it.items.length >= 2;
        // changer une seule des deux photos
        void swap(bool first) {
          final keep = first ? b : a;
          final l = Bac.it.items.where((i) => i != a && i != b).toList();
          if (l.isEmpty || keep == null) return;
          final n = l[Random().nextInt(l.length)];
          onPair(first ? (n.id, keep.id) : (keep.id, n.id));
        }

        Widget pic(BacItem i, bool first) => GestureDetector(
              onTap: () => swap(first),
              child: ClipRRect(borderRadius: BorderRadius.circular(3), child: SizedBox(width: _fit(i, 210).$1, height: _fit(i, 210).$2, child: BacPic(i))),
            );
        return Column(children: [
          const SizedBox(height: 12), // sous le marque-page
          SizedBox(
            height: 216,
            child: a == null || b == null
                ? null
                : Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [pic(a, true), Icon(Icons.add_rounded, size: 40, color: pal.acc), pic(b, false)]),
          ),
          const SizedBox(height: 14),
          Wrap(spacing: 12, children: [
            FilledButton.icon(
              style: FilledButton.styleFrom(backgroundColor: pal.acc),
              onPressed: ready ? () => roll(onPair) : null,
              icon: const Icon(Icons.casino_outlined),
              label: const Text('Mélanger'),
            ),
            if (a != null && b != null)
              OutlinedButton.icon(onPressed: () => onSketch(a, b), icon: const Icon(Icons.edit_outlined), label: const Text('Croquer')),
          ]),
        ]);
      },
    );
  }
}

// ================================================================ les tissus

/// La page « Tissus » : ma tissuthèque.
class FabricPage extends StatelessWidget {
  const FabricPage({super.key});

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final pal = palOf(context);
    return SingleChildScrollView(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        FabricButtons(onAdded: (f) => editFabric(context, f)),
        const SizedBox(height: 10),
        Wrap(spacing: 16, runSpacing: 16, children: [
          for (final f in store.activeFabrics)
            GestureDetector(
              onTap: () => editFabric(context, f),
              child: SizedBox(
                width: 164,
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  FabricSwatch(f, width: 164, height: 124),
                  if (f.name.isNotEmpty || f.size.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 5),
                      child: Text([f.name, f.size].where((t) => t.isNotEmpty).join(' · '), maxLines: 1, overflow: TextOverflow.ellipsis, style: body(13, pal.ink, w: FontWeight.w800)),
                    ),
                ]),
              ),
            ),
        ]),
      ]),
    );
  }
}

class FabricButtons extends StatelessWidget {
  final ValueChanged<Fabric> onAdded;
  const FabricButtons({super.key, required this.onAdded});
  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final pal = palOf(context);
    Future<void> go(ImageSource s) async {
      try {
        final b = await _pick(s);
        if (b == null || !context.mounted) return;
        final f = await fabricFrom(context, store, b);
        if (f != null) onAdded(f);
      } catch (e) {
        debugPrint('Tissu : $e');
        if (context.mounted) _say(context, 'Cette photo n’a pas pu être ajoutée.');
      }
    }

    return Wrap(spacing: 8, runSpacing: 6, children: [
      if (!kIsWeb)
        FilledButton.icon(
          style: FilledButton.styleFrom(backgroundColor: pal.acc),
          onPressed: () => go(ImageSource.camera),
          icon: const Icon(Icons.photo_camera_outlined),
          label: const Text('Photographier un tissu'),
        ),
      OutlinedButton.icon(onPressed: () => go(ImageSource.gallery), icon: const Icon(Icons.photo_library_outlined), label: const Text('Galerie')),
    ]);
  }
}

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
      child: ClipRRect(borderRadius: BorderRadius.circular(8), child: CustomPaint(painter: _SwatchPainter(f.img, f.scale, f.color))),
    );
  }
}

class _SwatchPainter extends CustomPainter {
  final String img;
  final double scale;
  final int color;
  _SwatchPainter(this.img, this.scale, this.color) : super(repaint: Tex.rev);
  @override
  void paint(Canvas canvas, Size size) => paintFill(
      canvas, Fill(color: color, tex: img, scale: scale, runs: [for (var y = 0; y < size.height; y++) ...[y, 0, size.width.ceil() - 1]]));
  @override
  bool shouldRepaint(_SwatchPainter o) => o.img != img || o.scale != scale || o.color != color;
}

/// Nom, dimensions et taille du motif d'un tissu.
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
              Row(children: [
                Text('Motif', style: body(13, pal.ink, w: FontWeight.w800)),
                Expanded(
                  child: Slider(
                    value: f.scale.clamp(.25, 3),
                    min: .25,
                    max: 3,
                    activeColor: pal.acc,
                    onChanged: (v) => setS(() => f.scale = v),
                    onChangeEnd: (_) => store.touchFabric(f),
                  ),
                ),
              ]),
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
  const CouturePanel({super.key});

  @override
  Widget build(BuildContext context) {
    final desk = DeskScope.of(context);
    final pal = palOf(context);
    final (title, child) = switch (desk.panel) {
      'sil' => ('Silhouettes', const _SilPanel()),
      'tissus' => ('Mes tissus', const _FabricPanel()),
      _ => ('Calques', const _LayerPanel()),
    };
    return Material(
      color: pal.card,
      elevation: 6,
      borderRadius: BorderRadius.circular(24),
      child: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 8, 0),
          child: Row(children: [
            Expanded(child: Text(title, style: titleFont(28, pal.ink))),
            IconButton(tooltip: 'Fermer le panneau', onPressed: () => desk.togglePanel(desk.panel), icon: Icon(Icons.close_rounded, color: pal.soft)),
          ]),
        ),
        Expanded(child: SingleChildScrollView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 20), child: SizedBox(width: double.infinity, child: child))),
      ]),
    );
  }
}

class _LayerPanel extends StatefulWidget {
  const _LayerPanel();
  @override
  State<_LayerPanel> createState() => _LayerPanelState();
}

class _LayerPanelState extends State<_LayerPanel> {
  @override
  void initState() {
    super.initState();
    Bac.it.load();
  }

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
      Label('une image du bac', pal.soft),
      const SizedBox(height: 4),
      ListenableBuilder(
        listenable: Bac.it,
        builder: (context, _) => Wrap(spacing: 8, runSpacing: 8, children: [
          for (final i in Bac.it.items.take(60))
            GestureDetector(
              onTap: () => traceOn(store, page, i),
              child: ClipRRect(borderRadius: BorderRadius.circular(6), child: SizedBox(width: 92, height: 92, child: BacPic(i))),
            ),
          GestureDetector(
            onTap: () async {
              final b = await _pick(ImageSource.gallery);
              if (b != null) await traceOn(store, page, await Bac.it.add(b));
            },
            child: Container(
              width: 92,
              height: 92,
              decoration: BoxDecoration(borderRadius: BorderRadius.circular(6), border: Border.all(color: pal.acc.withValues(alpha: .5), width: 1.5)),
              child: Icon(Icons.add_photo_alternate_outlined, color: pal.acc),
            ),
          ),
        ]),
      ),
      const SizedBox(height: 14),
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
                height: 124,
                width: 142,
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(color: pal.paper, borderRadius: BorderRadius.circular(12), border: Border.all(color: on ? pal.acc : pal.line, width: on ? 2.5 : 1)),
                child: Center(child: child),
              ),
              const SizedBox(height: 4),
              Text(name, style: body(12.5, pal.ink, w: FontWeight.w800)),
            ]),
          ),
        );

    return Wrap(spacing: 12, runSpacing: 12, children: [
      tile('Aucune', Icon(Icons.crop_portrait_rounded, size: 52, color: pal.line), cur == null, () {
        if (cur == null) return;
        cur.del = true;
        set(cur);
      }),
      for (final (k, n) in silhouettes)
        tile(n, CustomPaint(size: const Size(110, 108), painter: SilhouettePainter(k, pal)), cur?.type == 'silhouette' && cur?.motif == k, () {
          final keep = cur?.type == 'silhouette' && silhouetteBox(cur!.motif).height == silhouetteBox(k).height; // face, dos, profil : même place, même taille
          set(Guide(
              page: '$page#sil',
              type: 'silhouette',
              motif: k,
              opacity: .9,
              size: keep ? cur.size : (k == 'buste' ? 640 : k == 'micky' ? 520 : 770),
              spacing: keep ? cur.spacing : 1,
              x: keep ? cur.x : .5,
              y: keep ? cur.y : .5));
        }),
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

class _FabricPanel extends StatelessWidget {
  const _FabricPanel();
  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final desk = DeskScope.of(context);
    final pal = palOf(context);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Wrap(spacing: 14, runSpacing: 12, children: [
        for (final f in store.activeFabrics)
          GestureDetector(
            onTap: () => desk.pour(f.id),
            onLongPress: () => editFabric(context, f),
            child: SizedBox(
              width: 142,
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                FabricSwatch(f, width: 142, height: 96, on: desk.fabric == f.id && desk.tool == 'pot'),
                const SizedBox(height: 4),
                Text([f.name, f.size].where((t) => t.isNotEmpty).join(' · '), maxLines: 1, overflow: TextOverflow.ellipsis, style: body(12.5, pal.ink, w: FontWeight.w800)),
              ]),
            ),
          ),
      ]),
      const SizedBox(height: 12),
      FabricButtons(onAdded: (f) => desk.pour(f.id)),
    ]);
  }
}

/// Choisir la page où coller : une nouvelle, ou une déjà commencée.
Future<String?> pickPage(BuildContext context, String nb) {
  final store = StoreScope.read(context);
  final pal = Pal.byId(store.theme);
  return showModalBottomSheet<String>(
    context: context,
    backgroundColor: pal.paper,
    constraints: const BoxConstraints(maxWidth: 680),
    builder: (ctx) => StoreScope(
      store: store,
      child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(22),
          child: Wrap(spacing: 12, runSpacing: 12, children: [
            GestureDetector(
              onTap: () => Navigator.pop(ctx, ''),
              child: Container(
                width: 90,
                height: 129,
                decoration: BoxDecoration(borderRadius: BorderRadius.circular(6), border: Border.all(color: pal.acc.withValues(alpha: .6), width: 2)),
                child: Icon(Icons.add_rounded, color: pal.acc, size: 34),
              ),
            ),
            for (final p in store.nbPages(nb).reversed) GestureDetector(onTap: () => Navigator.pop(ctx, p.id), child: Container(width: 90, height: 129, foregroundDecoration: BoxDecoration(border: Border.all(color: pal.line, width: 1.5), borderRadius: BorderRadius.circular(6)), child: ClipRRect(borderRadius: BorderRadius.circular(6), child: PageMini('free:${p.id}')))),
          ]),
        ),
      ),
    ),
  );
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
