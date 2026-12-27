import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:google_mlkit_digital_ink_recognition/google_mlkit_digital_ink_recognition.dart' as mk;

import 'art.dart';
import 'guides.dart';
import 'group.dart';
import 'ink.dart';
import 'kit.dart';
import 'model.dart';
import 'stickers.dart';
import 'store.dart';
import 'theme.dart';
import 'seams.dart';
import 'tissus.dart';

const pageW = 600.0;
const pageH = 860.0;

enum Mode { use, pen, deco }

/// L'état de l'atelier : mode, outil, élément sélectionné, page visée.
class Desk extends ChangeNotifier {
  static Desk? main;
  Desk() {
    main ??= this;
  }

  Mode mode = Mode.use;
  String selected = '';
  String focusPage = '';
  Map<String, dynamic>? washi; // rouleau armé : on le tire sur la page
  String tool = 'bille'; // une pointe, ou gomme, lasso, forme
  String shape = 'ligne';
  int penColor = 0xFF4A3F3C;
  final Map<String, double> _widths = {};
  double nibAngle = 45; // angle du bec des plumes, en degrés (0 = à plat)
  double eraserSize = 12;
  bool eraseWhole = false;
  final Map<String, int> inkFrom = {}; // page → premier trait pas encore converti en texte
  Group? group; // plusieurs éléments pris ensemble
  bool grabbing = false; // en décorant : on entoure au lieu de toucher un par un
  bool hauling = false; // le groupe est en train de bouger
  bool get grouping => mode == Mode.pen && tool == 'lasso' || mode == Mode.deco && grabbing;

  bool textEraser = false; // gomme à texte (mode ✋)
  bool autoText = true; // en mode ✏️, l'écriture sur une liste devient du texte
  void toggleAutoText() {
    autoText = !autoText;
    notifyListeners();
  }

  void toggleTextEraser() {
    textEraser = !textEraser;
    notifyListeners();
  }

  // ----- atelier de création -----
  bool mirror = false; // chaque trait est reflété
  bool inside = false; // un trait ne sort pas de la forme où il commence
  final Map<String, int> _seamColors = {}; // chaque finition de couture garde sa couleur
  String seam = 'piqure'; // la dernière choisie
  int seamColor(String id) => _seamColors[id] ?? seams.firstWhere((x) => x.$1 == id, orElse: () => seams.first).$4;
  static bool isSeam(String id) => seams.any((x) => x.$1 == id);

  (String, List<Stroke>)? trim; // la dernière dentelle, volant ou franges posée (et son reflet) : on l'étire encore

  /// Hauteur (négative : de l'autre côté) et évasement de la pièce qu'on vient de poser.
  void stretch(double drop, double flare) {
    final t = trim;
    if (t == null) return;
    for (var i = 0; i < t.$2.length; i++) {
      final s = t.$2[i];
      s.drop = i == 0 ? drop : -drop;
      s.flare = flare;
      s.width = drop.abs();
      invalidateStroke(s);
    }
    notifyListeners();
  }

  void toggleInside() {
    inside = !inside;
    notifyListeners();
  }

  String panel = ''; // panneau ouvert : photos, tissus (dans tous les modes), calques, sil (en dessinant)
  String fabric = ''; // tissu choisi pour le pot de peinture ('' = la couleur, 'none' = vider)
  Fabric? look; // ce tissu, avec mes réglages du moment
  String pouredOn = ''; // page du dernier remplissage : il suit les réglages en direct
  List<Fill> poured = [];
  bool hideInk = false; // cacher mon dessin pour ne voir que l'image
  String placing = ''; // calque qu'on déplace : '' (image) ou '#sil' (silhouette)

  void toggleMirror() {
    mirror = !mirror;
    notifyListeners();
  }

  void togglePanel(String p) {
    panel = panel == p ? '' : p;
    notifyListeners();
  }

  void open(String p) {
    panel = p;
    notifyListeners();
  }

  /// Fermer le tiroir et ranger les outils.
  void shut() {
    panel = '';
    setMode(Mode.use);
  }

  void toggleInk() {
    hideInk = !hideInk;
    notifyListeners();
  }

  static bool drawer(String p) => p == 'photos' || p == 'tissus';

  bool over = false; // le prochain tissu se pose par-dessus, sans enlever ce qui est là
  List<Offset> spots = []; // la forme choisie : un point dedans (deux avec le miroir)
  double force = 50; // du flou et de l'estompe

  /// Prendre un tissu : le stylet le verse dans les formes. Sans tissu, il les vide.
  void pour(Fabric? f) {
    fabric = f?.id ?? 'none';
    look = f?.copy();
    over = f != null && Cloth.of(f.look).sheer; // tulle, dentelle, voile : une couche de plus
    poured = [];
    tool = 'pot';
    mode = Mode.pen;
    selected = '';
    washi = null;
    grabbing = false;
    clearSel(notify: false);
    notifyListeners();
  }

  void setOver(bool v) {
    over = v;
    notifyListeners();
  }

  void setForce(double v) {
    force = v;
    notifyListeners();
  }

  /// Régler le tissu choisi. La couche qu'on vient de poser (ou de choisir) change en même temps.
  void retouch(Store store, void Function(Fabric) f, {bool done = true}) {
    final l = look;
    if (l == null) return;
    f(l);
    final here = store.inks[pouredOn]?.fills ?? const <Fill>[];
    final hit = [for (final x in poured) if (here.any((h) => identical(h, x))) x];
    for (final x in hit) {
      x.tex = l.look;
      x.scale = l.scale;
      x.color = l.color;
    }
    if (hit.isNotEmpty) done ? store.touchInk(pouredOn) : store.refresh();
    notifyListeners();
  }

  /// Les couches de tissu de la forme choisie, de la plus basse à la plus haute.
  List<Fill> layers(Store store) => spots.isEmpty ? const [] : [for (final x in store.inks[pouredOn]?.fills ?? const <Fill>[]) if (x.contains(spots.first)) x];

  /// La même couche, dans la forme jumelle du miroir.
  List<Fill> _pair(Store store, Fill f) {
    if (spots.length < 2 || f.contains(spots[1])) return [f];
    final o = store.inks[pouredOn]?.fills.where((x) => x.contains(spots[1]) && !x.contains(spots[0]) && x.tex == f.tex && x.color == f.color && x.scale == f.scale).lastOrNull;
    return [f, if (o != null) o];
  }

  /// Choisir une couche déjà posée, pour la régler.
  void take(Store store, Fill f) {
    look = Fabric(id: 'zone', tex: f.tex.isEmpty ? Cloth(base: 'uni', color: f.color).id : f.tex, color: f.color, scale: f.scale);
    fabric = 'zone';
    poured = _pair(store, f);
    notifyListeners();
  }

  /// Toucher une forme déjà remplie : on reprend son tissu.
  bool pick(Store store, String page, Offset at) {
    final axis = mirror ? store.mirrorAxis(page) : null;
    pouredOn = page;
    spots = [at, if (axis != null) Offset(2 * axis - at.dx, at.dy)];
    final l = layers(store);
    if (l.isEmpty) {
      poured = [];
      notifyListeners();
      return false;
    }
    panel = 'tissus';
    take(store, l.last);
    return true;
  }

  Future<void> dropLayer(Store store, Fill f) async {
    final l = _pair(store, f);
    store.snapshot(pouredOn);
    store.ink(pouredOn).fills.removeWhere((x) => l.any((y) => identical(x, y)));
    poured = [];
    final rest = layers(store);
    if (rest.isNotEmpty) take(store, rest.last);
    await store.touchInk(pouredOn);
    notifyListeners();
  }

  /// Monter (1) ou descendre (-1) une couche.
  Future<void> moveLayer(Store store, Fill f, int dir) async {
    final fills = store.ink(pouredOn).fills;
    store.snapshot(pouredOn);
    for (final x in _pair(store, f)) {
      final at = spots.firstWhere(x.contains, orElse: () => spots.first);
      final here = [for (final y in fills) if (y.contains(at)) y];
      final o = here.indexWhere((y) => identical(x, y)) + dir;
      if (o < 0 || o >= here.length) continue;
      final a = fills.indexWhere((y) => identical(x, y)), b = fills.indexWhere((y) => identical(here[o], y));
      fills[a] = here[o];
      fills[b] = x;
    }
    await store.touchInk(pouredOn);
    notifyListeners();
  }

  void place(String slot) {
    tool = 'placer';
    placing = slot;
    clearSel(notify: false);
    notifyListeners();
  }

  void setMode(Mode m) {
    mode = m;
    if (m == Mode.deco || !drawer(panel)) panel = ''; // un tiroir reste ouvert, sauf pour laisser la place aux stickers
    hideInk = false;
    textEraser = false;
    selected = '';
    washi = null;
    grabbing = false;
    clearSel(notify: false);
    notifyListeners();
  }

  void select(String id) {
    selected = id;
    if (id.isNotEmpty) grabbing = false;
    notifyListeners();
  }

  void focus(String page) {
    if (focusPage == page) return;
    focusPage = page;
    notifyListeners();
  }

  void arm(Map<String, dynamic>? w) {
    washi = w;
    selected = '';
    grabbing = false;
    group = null;
    notifyListeners();
  }

  void setTool(String t) {
    if (isSeam(t)) seam = t;
    trim = null;
    tool = t;
    placing = '';
    if (t != 'lasso') clearSel(notify: false);
    notifyListeners();
  }

  void setShape(String s) {
    shape = s;
    notifyListeners();
  }

  void setColor(int c) {
    if (isSeam(tool)) {
      _seamColors[tool] = c;
      notifyListeners();
      return;
    }
    penColor = c;
    fabric = '';
    look = null;
    poured = [];
    if (const {'gomme', 'lasso', 'pick', 'flou', 'estompe'}.contains(tool)) tool = 'bille';
    notifyListeners();
  }

  double widthOf(String nib) {
    final t = trim?.$2.first;
    if (t != null && t.tool == nib) return t.width; // le réglage montre la pièce qu'on étire
    return _widths[nib] ?? nibOf(nib).width;
  }

  void setWidth(String nib, double w) {
    final t = trim?.$2.first;
    _widths[nib] = w;
    if (t != null && t.tool == nib && t.width > 0) return stretch(t.drop.sign * w, t.flare * w / t.width);
    notifyListeners();
  }

  /// Le défilement de la feuille ouverte (pages libres), pour la faire glisser à deux doigts en écrivant.
  static ScrollController? sheet;

  void setNibAngle(double v) {
    nibAngle = v;
    notifyListeners();
  }

  void setEraser(double v) {
    eraserSize = v;
    notifyListeners();
  }

  double tintSize = 14; // pour recolorer l'écriture
  bool tintWhole = true; // le trait touché en entier, ou seulement là où l'on passe
  void setTint(double v) {
    tintSize = v;
    notifyListeners();
  }

  void toggleTintWhole() {
    tintWhole = !tintWhole;
    notifyListeners();
  }

  void toggleEraseWhole() {
    eraseWhole = !eraseWhole;
    notifyListeners();
  }

  void grab(Group? g) {
    group = g;
    notifyListeners();
  }

  /// Passe à la sélection de plusieurs éléments (en partant de [g]), en décorant.
  void startGroup([Group? g]) {
    grabbing = true;
    group = g;
    selected = '';
    washi = null;
    notifyListeners();
  }

  void stopGroup() {
    grabbing = false;
    group = null;
    if (tool == 'lasso') tool = 'bille';
    notifyListeners();
  }

  void clearSel({bool notify = true}) {
    group = null;
    hauling = false;
    if (notify) notifyListeners();
  }

  void set() => notifyListeners();
}

class DeskScope extends InheritedNotifier<Desk> {
  const DeskScope({super.key, required Desk desk, required super.child}) : super(notifier: desk);
  /// Le bureau du carnet. Hors de l'agenda (feuilles, dialogues), on retombe sur le bureau principal.
  static Desk of(BuildContext c) => c.dependOnInheritedWidgetOfExactType<DeskScope>()?.notifier ?? Desk.main ?? (Desk.main = Desk());
}

class PageScale extends InheritedWidget {
  final double scale;
  const PageScale({super.key, required this.scale, required super.child});
  static double of(BuildContext c) => c.dependOnInheritedWidgetOfExactType<PageScale>()?.scale ?? 1;
  @override
  bool updateShouldNotify(PageScale old) => old.scale != scale;
}

/// Un sticker importé, décodé à la taille où il s'affiche (zoom compris) :
/// net en grand, sans traits hachés en petit.
class StickerPic extends StatelessWidget {
  final Uint8List bytes;
  final double w, h;
  const StickerPic(this.bytes, {super.key, required this.w, required this.h});

  @override
  Widget build(BuildContext context) {
    final k = MediaQuery.devicePixelRatioOf(context) * PageScale.of(context) * ZoomScale.of(context);
    final side = ((max(w, h) * k / 32).ceil() * 32).clamp(32, 1024);
    return Image(
      image: ResizeImage(MemoryImage(bytes), width: side, height: side, policy: ResizeImagePolicy.fit),
      fit: BoxFit.contain,
      filterQuality: FilterQuality.medium,
      width: w,
      height: h,
      gaplessPlayback: true,
    );
  }
}

/// Une page du carnet : papier, contenu, décoration libre, encre.
class PageSheet extends StatefulWidget {
  final String pageKey;
  final Widget child;
  final double tilt;
  final void Function(List<String> lines)? onInkLines;
  final bool flat; // dans l'agenda : pas d'ombre, coins discrets
  final bool bare; // sans marges (couverture)
  final Color? paperOverride;
  final int half; // double page : -1 = page de gauche, 1 = page de droite (bords du milieu droits)
  const PageSheet(
      {super.key, required this.pageKey, required this.child, this.tilt = 0, this.onInkLines, this.flat = false, this.bare = false, this.paperOverride, this.half = 0});

  @override
  State<PageSheet> createState() => _PageSheetState();
}

class _PageSheetState extends State<PageSheet> {
  Offset? _washiA, _washiB;
  static final Set<_PageSheetState> _live = {};
  final _boxKey = GlobalKey();

  /// La page, en unités de page (pageW × pageH).
  RenderBox? get box {
    final b = _boxKey.currentContext?.findRenderObject();
    return b is RenderBox && b.attached && b.hasSize ? b : null;
  }

  /// La partie de la page réellement à l'écran (une feuille qui défile peut être en partie cachée).
  Rect? get seen {
    final b = box;
    if (b == null) return null;
    var r = MatrixUtils.transformRect(b.getTransformTo(null), Offset.zero & b.size);
    final v = RenderAbstractViewport.maybeOf(b);
    if (v is RenderBox) {
      final vb = v as RenderBox;
      r = r.intersect(MatrixUtils.transformRect(vb.getTransformTo(null), Offset.zero & vb.size));
    }
    return r.width <= 0 || r.height <= 0 ? null : r;
  }

  /// La page affichée sous ce point de l'écran.
  static _PageSheetState? at(Offset global) {
    for (final s in _live) {
      if (s.mounted && (s.seen?.contains(global) ?? false)) return s;
    }
    return null;
  }

  @override
  void initState() {
    super.initState();
    _live.add(this);
  }

  @override
  void dispose() {
    _live.remove(this);
    super.dispose();
  }

  Future<void> _endWashi(Store store, Desk desk) async {
    final a = _washiA, b = _washiB, w = desk.washi;
    setState(() {
      _washiA = null;
      _washiB = null;
    });
    if (a == null || b == null || w == null) return;
    final len = (b - a).distance;
    if (len < 24) return;
    final d = Deco(
      page: widget.pageKey,
      type: 'washi',
      x: (a.dx + b.dx) / 2,
      y: (a.dy + b.dy) / 2,
      w: len,
      h: (w['h'] as num?)?.toDouble() ?? 26,
      rot: atan2(b.dy - a.dy, b.dx - a.dx),
      style: Map<String, dynamic>.from(w)..remove('h'),
    );
    await store.addDeco(d);
    desk.select(d.id);
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final desk = DeskScope.of(context);
    final pal = Pal.byId(store.theme);
    final paper = store.paper(widget.pageKey);
    final decos = store.pageDecos(widget.pageKey);
    // la page choisie se voit quand on décore, ou quand un tiroir est ouvert : c'est là que les choses se posent
    final focused = desk.focusPage == widget.pageKey && (desk.mode == Mode.deco || desk.panel.isNotEmpty);
    final paperColor = widget.paperOverride ?? (paper.color == 0 ? pal.paper : Color(paper.color));
    final darkPaper = paperColor.computeLuminance() < 0.3;

    final rad = Radius.circular(widget.flat ? 8 : 12);
    final radius = BorderRadius.horizontal(left: widget.half == 1 ? Radius.zero : rad, right: widget.half == -1 ? Radius.zero : rad);

    final sheet = Stack(clipBehavior: Clip.none, children: [
      // papier
      Positioned.fill(
        child: Container(
          decoration: BoxDecoration(
            color: paperColor,
            borderRadius: radius,
            border: focused ? Border.all(color: pal.acc.withValues(alpha: 0.45), width: 2.5) : null,
            boxShadow: widget.flat ? null : const [BoxShadow(color: Color(0x33000000), blurRadius: 22, offset: Offset(0, 6))],
          ),
          child: ClipRRect(
            borderRadius: radius,
            child: CustomPaint(painter: _PaperPainter(paper.pattern, darkPaper ? pal.line : (paper.color == 0 ? pal.dot : Color.alphaBlend(const Color(0x22000000), paperColor)))),
          ),
        ),
      ),
      // contenu
      Positioned.fill(
        child: IgnorePointer(
          ignoring: desk.mode != Mode.use,
          child: Listener(
            behavior: HitTestBehavior.translucent, // même une page vide se choisit d'un toucher
            onPointerDown: (_) => desk.focus(widget.pageKey),
            child: PageKeyScope(page: widget.pageKey, child: widget.bare ? widget.child : Padding(padding: const EdgeInsets.fromLTRB(34, 30, 34, 26), child: widget.child)),
          ),
        ),
      ),
      // fond cliquable en mode déco : désélectionner, ou tirer un washi
      if (desk.mode == Mode.deco)
        Positioned.fill(
          child: GestureDetector(
            behavior: HitTestBehavior.translucent,
            onTapDown: (_) => desk.focus(widget.pageKey),
            onTap: () => desk.select(''),
            onPanStart: desk.washi == null
                ? null
                : (d) => setState(() {
                      desk.focus(widget.pageKey);
                      _washiA = d.localPosition;
                      _washiB = d.localPosition;
                    }),
            onPanUpdate: desk.washi == null ? null : (d) => setState(() => _washiB = d.localPosition),
            onPanEnd: desk.washi == null ? null : (_) => _endWashi(store, desk),
          ),
        ),
      // décoration
      for (final d in decos)
        _DecoView(key: ValueKey(d.id), deco: d, locked: desk.mode != Mode.deco, selected: desk.mode == Mode.deco && desk.selected == d.id),
      // washi en train d'être tiré
      if (_washiA != null && _washiB != null && desk.washi != null)
        Builder(builder: (_) {
          final a = _washiA!, b = _washiB!;
          final len = max(1.0, (b - a).distance);
          final h = (desk.washi!['h'] as num?)?.toDouble() ?? 26;
          return Positioned(
            left: (a.dx + b.dx) / 2 - len / 2,
            top: (a.dy + b.dy) / 2 - h / 2,
            width: len,
            height: h,
            child: IgnorePointer(child: Transform.rotate(angle: atan2(b.dy - a.dy, b.dx - a.dx), child: renderDeco(Deco(page: '', type: 'washi', w: len, h: h, style: desk.washi), store))),
          );
        }),
      // silhouette, puis image ou calque d'aide, sous l'encre
      Positioned.fill(child: GuideLayer(page: '${widget.pageKey}#sil')),
      Positioned.fill(child: GuideLayer(page: widget.pageKey)),
      // encre
      Positioned.fill(child: InkLayer(pageKey: widget.pageKey)),
      Positioned.fill(child: GroupLayer(page: widget.pageKey)),
      // marque-pages (rubans en haut de la page)
      if (!widget.bare || widget.pageKey.startsWith('free:'))
        Positioned(top: -6, right: 70, child: BookmarkRibbons(page: widget.pageKey, active: desk.mode == Mode.use)),
      // barre de l'élément sélectionné
      if (desk.mode == Mode.deco && desk.selected.isNotEmpty && decos.any((d) => d.id == desk.selected))
        Positioned(top: 8, left: 0, right: 0, child: Center(child: _DecoBar(deco: decos.firstWhere((d) => d.id == desk.selected)))),
      if (desk.mode == Mode.deco && desk.washi != null && focused)
        Positioned(
          bottom: 10,
          left: 0,
          right: 0,
          child: IgnorePointer(child: Center(child: _hint('Tire le washi sur la page, du début à la fin', pal))),
        ),
    ]);

    return Transform.rotate(
      angle: widget.tilt * pi / 180,
      child: AspectRatio(
        aspectRatio: pageW / pageH,
        child: LayoutBuilder(builder: (context, box) {
          return FittedBox(
            child: SizedBox(key: _boxKey, width: pageW, height: pageH, child: PageScale(scale: box.maxWidth / pageW, child: sheet)),
          );
        }),
      ),
    );
  }

  Widget _hint(String t, Pal pal) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(color: pal.ink.withValues(alpha: 0.85), borderRadius: BorderRadius.circular(999)),
        child: Text(t, style: body(14, pal.paper)),
      );
}

/// La page sous ce point de l'écran, et la position sur cette page : pour y déposer quelque chose.
(String, Offset)? pageAt(Offset global) {
  final s = _PageSheetState.at(global);
  final b = s?.box;
  return s == null || b == null ? null : (s.widget.pageKey, b.globalToLocal(global));
}

/// Reconnaissance de l'écriture (Android seulement) : les traits pas encore convertis deviennent des lignes de texte.
/// Quelle page contient ce widget.
class PageKeyScope extends InheritedWidget {
  final String page;
  const PageKeyScope({super.key, required this.page, required super.child});
  static String? of(BuildContext c) => c.dependOnInheritedWidgetOfExactType<PageKeyScope>()?.page;
  @override
  bool updateShouldNotify(PageKeyScope o) => o.page != page;
}

/// Une zone où l'écriture au stylet (mode ✏️) devient du texte : une liste, une case…
class InkTarget extends StatefulWidget {
  final Future<void> Function(List<String> lines) onLines;
  final bool growDown; // une liste : on peut écrire dans l'espace libre en dessous
  final Widget child;
  const InkTarget({super.key, required this.onLines, required this.child, this.growDown = false});
  @override
  State<InkTarget> createState() => InkTargetState();
}

class InkTargetState extends State<InkTarget> {
  static final Set<InkTargetState> live = {};
  String? page;

  @override
  void initState() {
    super.initState();
    live.add(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    page = PageKeyScope.of(context);
  }

  @override
  void dispose() {
    live.remove(this);
    super.dispose();
  }

  /// Le rectangle de la zone, dans les coordonnées de [layer].
  Rect? rectIn(RenderBox layer) {
    final b = context.findRenderObject();
    if (b is! RenderBox || !b.attached || !b.hasSize) return null;
    final a = layer.globalToLocal(b.localToGlobal(Offset.zero));
    final z = layer.globalToLocal(b.localToGlobal(b.size.bottomRight(Offset.zero)));
    return Rect.fromPoints(a, z);
  }

  Future<void> deliver(List<String> l) => widget.onLines(l);

  @override
  Widget build(BuildContext context) => widget.child;
}

double _cy(Stroke s) {
  var a = double.infinity, b = -double.infinity;
  for (var i = 1; i < s.pts.length; i += 3) {
    a = min(a, s.pts[i]);
    b = max(b, s.pts[i]);
  }
  return (a + b) / 2;
}

Offset strokeCenter(Stroke s) {
  var x0 = double.infinity, x1 = -double.infinity;
  for (var i = 0; i + 1 < s.pts.length; i += 3) {
    x0 = min(x0, s.pts[i]);
    x1 = max(x1, s.pts[i]);
  }
  return Offset((x0 + x1) / 2, _cy(s));
}

/// Regroupe des traits en lignes d'écriture.
List<List<Stroke>> groupLines(List<Stroke> todo, {double gap = 22}) {
  final groups = <List<Stroke>>[];
  final centers = <double>[];
  for (final s in [...todo]..sort((a, b) => _cy(a).compareTo(_cy(b)))) {
    final c = _cy(s);
    if (centers.isNotEmpty && (c - centers.last).abs() < gap) {
      groups.last.add(s);
    } else {
      groups.add([s]);
      centers.add(c);
    }
  }
  for (final g in groups) {
    g.sort((a, b) => a.pts[0].compareTo(b.pts[0]));
  }
  return groups;
}

mk.DigitalInkRecognizer? _recognizer;

/// Reconnaît chaque ligne (null si la reconnaissance n'est pas disponible).
Future<List<String>?> recognizeLines(List<List<Stroke>> groups) async {
  if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return null;
  try {
    const lang = 'fr';
    final manager = mk.DigitalInkRecognizerModelManager();
    if (!await manager.isModelDownloaded(lang)) {
      final ok = await manager.downloadModel(lang, isWifiRequired: false);
      if (!ok) return null;
    }
    final r = _recognizer ??= mk.DigitalInkRecognizer(languageCode: lang);
    final out = <String>[];
    var t = 0;
    for (final g in groups) {
      final mi = mk.Ink();
      mi.strokes = [
        for (final s in g)
          mk.Stroke()
            ..points = [
              for (var i = 0; i + 1 < s.pts.length; i += 3) mk.StrokePoint(x: s.pts[i] * 3, y: s.pts[i + 1] * 3, t: (t += 16))
            ]
      ];
      final c = await r.recognize(mi);
      final txt = c.isEmpty ? '' : c.first.text.trim();
      out.add(txt.isEmpty ? '' : txt[0].toUpperCase() + txt.substring(1));
    }
    return out;
  } catch (e) {
    debugPrint('Encre : $e');
    return null;
  }
}

Future<List<String>?> recognizeInk(Store store, Desk desk, String page) async {
  if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return null;
  final ink = store.inks[page];
  if (ink == null) return [];
  final from = (desk.inkFrom[page] ?? 0).clamp(0, ink.strokes.length);
  final todo = ink.strokes.sublist(from).where((s) => s.wall && s.clip == null).toList();
  if (todo.isEmpty) return [];
  try {
    const lang = 'fr';
    final manager = mk.DigitalInkRecognizerModelManager();
    if (!await manager.isModelDownloaded(lang)) {
      final ok = await manager.downloadModel(lang, isWifiRequired: false);
      if (!ok) return null;
    }
    final recognizer = mk.DigitalInkRecognizer(languageCode: lang);
    double cy(Stroke s) {
      var a = double.infinity, b = -double.infinity;
      for (var i = 1; i < s.pts.length; i += 3) {
        a = min(a, s.pts[i]);
        b = max(b, s.pts[i]);
      }
      return (a + b) / 2;
    }

    final groups = <List<Stroke>>[];
    final centers = <double>[];
    for (final s in [...todo]..sort((a, b) => cy(a).compareTo(cy(b)))) {
      final c = cy(s);
      if (centers.isNotEmpty && (c - centers.last).abs() < 22) {
        groups.last.add(s);
      } else {
        groups.add([s]);
        centers.add(c);
      }
    }
    final out = <String>[];
    var t = 0;
    for (final g in groups) {
      g.sort((a, b) => a.pts[0].compareTo(b.pts[0]));
      final mi = mk.Ink();
      mi.strokes = [
        for (final s in g)
          mk.Stroke()
            ..points = [
              for (var i = 0; i + 1 < s.pts.length; i += 3) mk.StrokePoint(x: s.pts[i] * 3, y: s.pts[i + 1] * 3, t: (t += 16))
            ]
      ];
      final c = await recognizer.recognize(mi);
      if (c.isNotEmpty && c.first.text.trim().isNotEmpty) out.add(c.first.text.trim());
    }
    await recognizer.close();
    store.snapshot(page);
    ink.strokes.removeWhere((s) => todo.contains(s));
    desk.inkFrom[page] = ink.strokes.length;
    await store.touchInk(page);
    return out;
  } catch (e) {
    debugPrint('Encre : $e');
    return null;
  }
}

const doodleKinds = [
  ('etincelle', 'Étincelle', 26.0, 26.0),
  ('etoile', 'Petite étoile', 14.0, 14.0),
  ('lune', 'Lune', 26.0, 26.0),
  ('branche', 'Branche', 300.0, 34.0),
  ('noeud', 'Nœud', 60.0, 46.0),
  ('coeurs', 'Cœurs', 74.0, 22.0),
];

/// Les petits dessins de déco (étoiles, lune, branche, nœud, cœurs) : de vrais stickers.
class DoodlePainter extends CustomPainter {
  final String kind;
  final Pal pal;
  final int? color;
  DoodlePainter(this.kind, this.pal, this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final o = Ornaments(1, pal, false);
    final w = size.width, h = size.height;
    final c = color == null ? null : Color(color!);
    final gold = Paint()
      ..color = c ?? pal.acc3
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4;
    switch (kind) {
      case 'etincelle':
        o._spark(canvas, Offset(w / 2, h / 2), min(w, h) / 2 - 1, gold);
        break;
      case 'etoile':
        o._spark(canvas, Offset(w / 2, h / 2), min(w, h) / 2, Paint()..color = c ?? pal.acc3);
        break;
      case 'lune':
        canvas.drawPath(Path()..addArc(Rect.fromCircle(center: Offset(w / 2, h / 2), radius: min(w, h) / 2 - 2), -pi / 2.2, pi * 1.3), gold..strokeWidth = 1.6);
        break;
      case 'branche':
        final stem = Paint()
          ..color = pal.soft.withValues(alpha: .8)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.1;
        o._vine(canvas, Offset(0, h / 2), w - 14, stem, Paint()..color = (c ?? pal.acc2).withValues(alpha: .55));
        break;
      case 'noeud':
        final k = min(w / 60, h / 46);
        o._bow(canvas, Offset(w / 2, h * 0.36), k, Paint()..color = c ?? pal.tint, Paint()
          ..color = pal.acc
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.3);
        break;
      case 'coeurs':
        for (var i = 0; i < 3; i++) {
          final cx = w / 6 + i * w / 3, cy = h / 2;
          final s = min(w / 3, h) / 14;
          final heart = Path()
            ..moveTo(cx, cy + 6 * s)
            ..cubicTo(cx - 7 * s, cy + 1 * s, cx - 8 * s, cy - 4 * s, cx - 4.5 * s, cy - 5.5 * s)
            ..cubicTo(cx - 2 * s, cy - 7 * s, cx, cy - 4.5 * s, cx, cy - 3 * s)
            ..cubicTo(cx, cy - 4.5 * s, cx + 2 * s, cy - 7 * s, cx + 4.5 * s, cy - 5.5 * s)
            ..cubicTo(cx + 8 * s, cy - 4 * s, cx + 7 * s, cy + 1 * s, cx, cy + 6 * s)
            ..close();
          canvas.drawPath(heart, Paint()..color = c ?? (i.isEven ? pal.acc : pal.tint));
        }
        break;
    }
  }

  @override
  bool shouldRepaint(DoodlePainter o) => o.kind != kind || o.pal != pal || o.color != color;
}

/// Les petits dessins que l'appli posait d'office sur chaque page. On ne les pose plus :
/// la liste sert à reconnaître ceux qui restent, pour les enlever.
List<Deco> seedDoodles(String page, double level) {
  if (level <= 0.3) return [];
  final right = page.endsWith(':R');
  final l = <Deco>[
    Deco(page: page, type: 'doodle', x: pageW - (right ? 54 : 92), y: right ? 46 : 40, w: 18, h: 18, style: {'kind': 'etincelle'}),
    Deco(page: page, type: 'doodle', x: pageW - (right ? 36 : 70), y: right ? 66 : 60, w: 8, h: 8, style: {'kind': 'etoile'}),
    if (!right) Deco(page: page, type: 'doodle', x: pageW - 46, y: 38, w: 22, h: 22, style: {'kind': 'lune'}),
    Deco(page: page, type: 'doodle', x: pageW / 2, y: pageH - 32, w: pageW * (right ? 0.5 : 0.6), h: 30, style: {'kind': 'branche'}),
  ];
  if (level > 1.4) {
    l.add(Deco(page: page, type: 'doodle', x: right ? pageW - 40 : 44, y: pageH - 64, w: 60, h: 46, style: {'kind': 'noeud'}));
    l.add(Deco(page: page, type: 'doodle', x: right ? 70 : pageW - 88, y: 22, w: 74, h: 22, style: {'kind': 'coeurs'}));
  }
  return l;
}

/// Étoiles, lune, feuillage et nœud dessinés sur la page (niveau de déco).
class Ornaments extends CustomPainter {
  final double level;
  final Pal pal;
  final bool right;
  Ornaments(this.level, this.pal, this.right);

  void _spark(Canvas c, Offset o, double s, Paint p) {
    final path = Path()
      ..moveTo(o.dx, o.dy - s)
      ..quadraticBezierTo(o.dx + s * .15, o.dy - s * .15, o.dx + s, o.dy)
      ..quadraticBezierTo(o.dx + s * .15, o.dy + s * .15, o.dx, o.dy + s)
      ..quadraticBezierTo(o.dx - s * .15, o.dy + s * .15, o.dx - s, o.dy)
      ..quadraticBezierTo(o.dx - s * .15, o.dy - s * .15, o.dx, o.dy - s)
      ..close();
    c.drawPath(path, p);
  }

  void _vine(Canvas c, Offset a, double len, Paint stem, Paint leaf) {
    final path = Path()
      ..moveTo(a.dx, a.dy)
      ..cubicTo(a.dx + len * .3, a.dy - 8, a.dx + len * .6, a.dy + 8, a.dx + len, a.dy);
    c.drawPath(path, stem);
    for (var i = 1; i < 7; i++) {
      final x = a.dx + len * i / 7;
      final d = i.isOdd ? -1.0 : 1.0;
      final l = Path()
        ..moveTo(x, a.dy)
        ..quadraticBezierTo(x + 6, a.dy - 10 * d, x + 13, a.dy - 11 * d)
        ..quadraticBezierTo(x + 5, a.dy - 3 * d, x, a.dy)
        ..close();
      c.drawPath(l, leaf);
      c.drawPath(l, stem);
    }
  }

  void _bow(Canvas c, Offset o, double k, Paint fill, Paint line) {
    for (final sgn in [-1.0, 1.0]) {
      final w = Path()
        ..moveTo(o.dx, o.dy)
        ..cubicTo(o.dx + sgn * 14 * k, o.dy - 14 * k, o.dx + sgn * 28 * k, o.dy - 8 * k, o.dx + sgn * 24 * k, o.dy + 2 * k)
        ..cubicTo(o.dx + sgn * 20 * k, o.dy + 12 * k, o.dx + sgn * 8 * k, o.dy + 6 * k, o.dx, o.dy)
        ..close();
      c.drawPath(w, fill);
      c.drawPath(w, line);
      final t = Path()
        ..moveTo(o.dx + sgn * 2 * k, o.dy + 2 * k)
        ..lineTo(o.dx + sgn * 10 * k, o.dy + 20 * k)
        ..lineTo(o.dx + sgn * 5 * k, o.dy + 18 * k)
        ..lineTo(o.dx + sgn * 3 * k, o.dy + 24 * k)
        ..close();
      c.drawPath(t, fill);
      c.drawPath(t, line);
    }
    c.drawCircle(o.translate(0, 1), 5 * k, fill);
    c.drawCircle(o.translate(0, 1), 5 * k, line);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final gold = Paint()
      ..color = pal.acc3
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4;
    final goldFill = Paint()..color = pal.acc3;
    final stem = Paint()
      ..color = pal.soft.withValues(alpha: .8)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.1;
    final leaf = Paint()..color = pal.acc2.withValues(alpha: .55);
    final w = size.width, h = size.height;
    if (!right) {
      _spark(canvas, Offset(w - 92, 40), 8, gold);
      _spark(canvas, Offset(w - 70, 60), 4, goldFill);
      final moon = Path()
        ..addArc(Rect.fromCircle(center: Offset(w - 46, 38), radius: 9), -pi / 2.2, pi * 1.3);
      canvas.drawPath(moon, gold);
      _vine(canvas, Offset(w * .2, h - 34), w * .6, stem, leaf);
    } else {
      _spark(canvas, Offset(w - 54, 46), 7, gold);
      _spark(canvas, Offset(w - 36, 66), 3.5, goldFill);
      _vine(canvas, Offset(w * .25, h - 30), w * .5, stem, leaf);
    }
    if (level > 1.4) {
      final fill = Paint()..color = pal.tint;
      final line = Paint()
        ..color = pal.acc
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.3;
      _bow(canvas, Offset(right ? w - 40 : 44, right ? h - 70 : h - 72), 1.0, fill, line);
      for (var i = 0; i < 3; i++) {
        final o = Offset((right ? 36.0 : w - 110) + i * 22, 22);
        final heart = Path()
          ..moveTo(o.dx, o.dy + 6)
          ..cubicTo(o.dx - 7, o.dy + 1, o.dx - 8, o.dy - 4, o.dx - 4.5, o.dy - 5.5)
          ..cubicTo(o.dx - 2, o.dy - 7, o.dx, o.dy - 4.5, o.dx, o.dy - 3)
          ..cubicTo(o.dx, o.dy - 4.5, o.dx + 2, o.dy - 7, o.dx + 4.5, o.dy - 5.5)
          ..cubicTo(o.dx + 8, o.dy - 4, o.dx + 7, o.dy + 1, o.dx, o.dy + 6)
          ..close();
        canvas.drawPath(heart, Paint()..color = (i.isEven ? pal.acc : pal.tint));
      }
    }
  }

  @override
  bool shouldRepaint(Ornaments o) => o.level != level || o.pal != pal || o.right != right;
}

class _PaperPainter extends CustomPainter {
  final String pattern;
  final Color c;
  _PaperPainter(this.pattern, this.c);
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()..color = c;
    const step = 20.0;
    if (pattern == 'dots') {
      for (var x = step; x < size.width; x += step) {
        for (var y = step; y < size.height; y += step) {
          canvas.drawCircle(Offset(x, y), 1.3, p);
        }
      }
    } else if (pattern == 'lines') {
      p.strokeWidth = 1;
      for (var y = 60.0; y < size.height; y += 28) {
        canvas.drawLine(Offset(0, y), Offset(size.width, y), p);
      }
    } else if (pattern == 'grid') {
      p.strokeWidth = 0.8;
      for (var x = step; x < size.width; x += step) {
        canvas.drawLine(Offset(x, 0), Offset(x, size.height), p);
      }
      for (var y = step; y < size.height; y += step) {
        canvas.drawLine(Offset(0, y), Offset(size.width, y), p);
      }
    }
  }

  @override
  bool shouldRepaint(_PaperPainter o) => o.pattern != pattern || o.c != c;
}

/// Dessin d'un élément de décoration à sa taille.
Widget renderDeco(Deco d, Store store) {
  final s = d.style;
  int col(String k, int def) => (s[k] as num?)?.toInt() ?? def;
  switch (d.type) {
    case 'washi':
      return CustomPaint(size: Size(d.w, d.h), painter: WashiPainter(Color(col('color', 0xFFE8896B)), (s['pattern'] as String?) ?? 'stripes', (s['opacity'] as num?)?.toDouble() ?? 0.75));
    case 'emoji':
      return FittedBox(child: Text((s['emoji'] as String?) ?? '⭐', style: const TextStyle(fontSize: 120)));
    case 'doodle':
      return CustomPaint(size: Size(d.w, d.h), painter: DoodlePainter((s['kind'] as String?) ?? 'etincelle', Pal.byId(store.theme), (s['color'] as num?)?.toInt()));
    case 'text':
      final bg = s['bg'] as num?;
      return Container(
        decoration: bg == null ? null : BoxDecoration(color: Color(bg.toInt()), borderRadius: BorderRadius.circular(8)),
        padding: EdgeInsets.symmetric(horizontal: bg == null ? 0 : 10),
        alignment: Alignment.center,
        child: FittedBox(
          child: Text((s['text'] as String?) ?? 'Titre',
              style: switch (s['font']) {
                'title' => titleFont(60, Color(col('color', 0xFF3B3346))),
                'script' => script(70, Color(col('color', 0xFF3B3346))),
                'caps' => body(40, Color(col('color', 0xFF3B3346)), w: FontWeight.w800).copyWith(letterSpacing: 8),
                _ => hand(70, Color(col('color', 0xFF3B3346))),
              }),
        ),
      );
    case 'shape':
      return CustomPaint(size: Size(d.w, d.h), painter: ShapePainter((s['k'] as String?) ?? 'lines', Color(col('color', 0xFF8F817C)), s));
    case 'kit':
      if (stickerArt.containsKey(s['k'])) {
        return CustomPaint(size: Size(d.w, d.h), painter: ArtPainter(s['k'] as String, Color(col('color', 0xFFE7D7C1)), (s['text'] as String?) ?? ''));
      }
      return CustomPaint(size: Size(d.w, d.h), painter: KitPainter((s['k'] as String?) ?? 'papier', Color(col('color', 0xFFE7D7C1)), glyph: s['glyph'] as String?));
    case 'postit':
      return PostitSigns(color: Color(col('color', 0xFFF6E7A8)), w: d.w, h: d.h);
    case 'frame':
      return CustomPaint(
        size: Size(d.w, d.h),
        painter: FramePainter((s['pattern'] as String?) ?? 'solid', Color(col('color', 0xFFE8896B)), s['fill'] == null ? null : Color(col('fill', 0))),
      );
    case 'sticker':
    case 'image':
      final shape = (s['shape'] as String?) ?? 'round';
      Widget img;
      if (d.type == 'sticker') {
        img = Image.asset('assets/micky/${s['asset'] ?? 'm01'}.jpg', fit: BoxFit.cover, width: d.w, height: d.h);
      } else {
        final b = store.imageBytes(s['img'] as String?);
        img = b == null ? Container(color: const Color(0x22000000)) : (s['img'] as String).startsWith('stk-')
                ? StickerPic(b, w: d.w, h: d.h)
                : Image.memory(b, fit: BoxFit.cover, filterQuality: FilterQuality.medium, width: d.w, height: d.h, gaplessPlayback: true);
      }
      if (shape == 'page') return img; // un modèle en image : ni bord ni ombre
      final border = Color(col('border', 0xFFFFFFFF));
      const shadow = [BoxShadow(color: Color(0x40000000), blurRadius: 10, offset: Offset(0, 3))];
      if (shape == 'round') {
        return Container(
          decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: border, width: 6), boxShadow: shadow),
          child: ClipOval(child: img),
        );
      }
      if (shape == 'polaroid') {
        return Container(
          padding: EdgeInsets.fromLTRB(d.w * 0.06, d.w * 0.06, d.w * 0.06, s['text'] == null ? d.w * 0.2 : 0),
          decoration: BoxDecoration(color: border, boxShadow: shadow),
          child: Column(children: [
            Expanded(child: SizedBox(width: double.infinity, child: img)),
            if (s['text'] != null)
              SizedBox(
                height: d.w * 0.2,
                child: Center(child: FittedBox(child: Text(s['text'] as String, style: hand(40, const Color(0xFF555555))))),
              ),
          ]),
        );
      }
      if (shape == 'plain') return img;
      return Container(
        decoration: BoxDecoration(borderRadius: BorderRadius.circular(14), border: Border.all(color: border, width: 5), boxShadow: shadow),
        child: ClipRRect(borderRadius: BorderRadius.circular(9), child: img),
      );
  }
  return const SizedBox();
}

class WashiPainter extends CustomPainter {
  final Color c;
  final String pattern;
  final double opacity;
  WashiPainter(this.c, this.pattern, this.opacity);

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    // bords déchirés
    final path = Path()..moveTo(0, 0);
    const teeth = 4.0;
    path.lineTo(w, 0);
    for (var y = 0.0; y < h; y += teeth * 2) {
      path.lineTo(w - teeth, min(h, y + teeth));
      path.lineTo(w, min(h, y + teeth * 2));
    }
    path.lineTo(0, h);
    for (var y = h; y > 0; y -= teeth * 2) {
      path.lineTo(teeth, max(0, y - teeth));
      path.lineTo(0, max(0, y - teeth * 2));
    }
    path.close();
    canvas.save();
    canvas.clipPath(path);
    canvas.drawRect(Offset.zero & size, Paint()..color = c.withValues(alpha: opacity * 0.55));
    final p = Paint()..color = c.withValues(alpha: opacity);
    final light = Paint()..color = Colors.white.withValues(alpha: .75);
    switch (pattern) {
      case 'stripes':
        p.strokeWidth = 6;
        for (var x = -h; x < w + h; x += 14) {
          canvas.drawLine(Offset(x, h), Offset(x + h, 0), p);
        }
        break;
      case 'dots':
        for (var x = 8.0; x < w; x += 14) {
          for (var y = 7.0; y < h; y += 12) {
            canvas.drawCircle(Offset(x + ((y ~/ 12) % 2) * 7, y), 2.6, p);
          }
        }
        break;
      case 'grid':
        p.strokeWidth = 1.6;
        for (var x = 0.0; x < w; x += 10) {
          canvas.drawLine(Offset(x, 0), Offset(x, h), p);
        }
        for (var y = 0.0; y < h; y += 10) {
          canvas.drawLine(Offset(0, y), Offset(w, y), p);
        }
        break;
      case 'zigzag':
        p
          ..strokeWidth = 2.5
          ..style = PaintingStyle.stroke;
        final z = Path()..moveTo(0, h * .7);
        var up = true;
        for (var x = 0.0; x <= w; x += 10) {
          z.lineTo(x, up ? h * .3 : h * .7);
          up = !up;
        }
        canvas.drawPath(z, p);
        break;
      case 'check':
        for (var x = 0.0; x < w; x += 12) {
          for (var y = 0.0; y < h; y += 12) {
            if (((x ~/ 12) + (y ~/ 12)) % 2 == 0) canvas.drawRect(Rect.fromLTWH(x, y, 12, 12), p);
          }
        }
        break;
      case 'fleurs':
        for (var x = 12.0, i = 0; x < w + 8; x += 22, i++) {
          final m = Offset(x, i.isEven ? h * .34 : h * .68);
          for (var k = 0; k < 5; k++) {
            canvas.drawCircle(m + Offset(cos(k * 1.2566), sin(k * 1.2566)) * 3.6, 2.9, p);
          }
          canvas.drawCircle(m, 2, light);
        }
        break;
      case 'coeurs':
        for (var x = 12.0, i = 0; x < w + 8; x += 18, i++) {
          final m = Offset(x, i.isEven ? h * .34 : h * .66);
          canvas.drawPath(
              Path()
                ..moveTo(m.dx, m.dy + 5)
                ..cubicTo(m.dx - 9, m.dy - 1, m.dx - 4, m.dy - 7, m.dx, m.dy - 2)
                ..cubicTo(m.dx + 4, m.dy - 7, m.dx + 9, m.dy - 1, m.dx, m.dy + 5),
              p);
        }
        break;
      case 'vichy':
        final half = Paint()..color = c.withValues(alpha: opacity * .5);
        for (var x = 0.0; x < w; x += 13) {
          canvas.drawRect(Rect.fromLTWH(x, 0, 6.5, h), half);
        }
        for (var y = 0.0; y < h; y += 13) {
          canvas.drawRect(Rect.fromLTWH(0, y, w, 6.5), half);
        }
        break;
      case 'feuilles':
        for (var x = 4.0, i = 0; x < w; x += 15, i++) {
          canvas.save();
          canvas.translate(x + 6, h / 2);
          canvas.rotate(i.isEven ? -.7 : .7);
          canvas.drawOval(Rect.fromCenter(center: Offset(0, i.isEven ? -h * .2 : h * .2), width: 14, height: 6), p);
          canvas.restore();
        }
        canvas.drawLine(Offset(0, h / 2), Offset(w, h / 2), p..strokeWidth = 1.2);
        break;
      case 'etoiles':
        for (var x = 12.0, i = 0; x < w + 8; x += 20, i++) {
          final m = Offset(x, i.isEven ? h * .35 : h * .66);
          final star = Path();
          for (var k = 0; k < 10; k++) {
            final o = m + Offset(cos(k * pi / 5 - pi / 2), sin(k * pi / 5 - pi / 2)) * (k.isEven ? 6 : 2.6);
            k == 0 ? star.moveTo(o.dx, o.dy) : star.lineTo(o.dx, o.dy);
          }
          canvas.drawPath(star..close(), p);
        }
        break;
      case 'lignes':
        for (final (y, t) in [(.16, 2.2), (.28, 1.0), (.72, 1.0), (.84, 2.2)]) {
          canvas.drawLine(Offset(0, h * y), Offset(w, h * y), p..strokeWidth = t);
        }
        for (var x = 8.0; x < w; x += 12) {
          canvas.drawCircle(Offset(x, h / 2), 1.8, p);
        }
        break;
      case 'kraft':
        canvas.drawRect(Offset.zero & size, p);
        canvas.drawLine(Offset(0, h * .14), Offset(w, h * .14), light..strokeWidth = 1);
        canvas.drawLine(Offset(0, h * .86), Offset(w, h * .86), light..strokeWidth = 1);
        for (var x = 8.0; x < w; x += 16) {
          canvas.drawLine(Offset(x, h / 2), Offset(x + 8, h / 2), light..strokeWidth = 1.6);
        }
        break;
      default:
        canvas.drawRect(Offset.zero & size, p);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(WashiPainter o) => o.c != c || o.pattern != pattern || o.opacity != opacity;
}

class FramePainter extends CustomPainter {
  final String pattern;
  final Color c;
  final Color? fill;
  FramePainter(this.pattern, this.c, this.fill);

  @override
  void paint(Canvas canvas, Size size) {
    final r = Offset.zero & size;
    final p = Paint()
      ..color = c
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3;
    final f = fill == null ? null : (Paint()..color = fill!);
    switch (pattern) {
      case 'thin': // case de croquis
        final rr = RRect.fromRectAndRadius(r.deflate(1), const Radius.circular(5));
        canvas.drawRRect(rr, f ?? (Paint()..color = Colors.white.withValues(alpha: .55)));
        canvas.drawRRect(rr, p..strokeWidth = 1.6);
        break;
      case 'dashed':
        if (f != null) canvas.drawRRect(RRect.fromRectAndRadius(r, const Radius.circular(6)), f);
        final path = Path()..addRRect(RRect.fromRectAndRadius(r.deflate(2), const Radius.circular(6)));
        for (final m in path.computeMetrics()) {
          for (var d = 0.0; d < m.length; d += 16) {
            canvas.drawPath(m.extractPath(d, min(d + 9, m.length)), p);
          }
        }
        break;
      case 'double':
        if (f != null) canvas.drawRect(r, f);
        canvas.drawRect(r.deflate(2), p);
        canvas.drawRect(r.deflate(9), p..strokeWidth = 1.5);
        break;
      case 'rounded':
        if (f != null) canvas.drawRRect(RRect.fromRectAndRadius(r, const Radius.circular(26)), f);
        canvas.drawRRect(RRect.fromRectAndRadius(r.deflate(2), const Radius.circular(26)), p);
        break;
      case 'tag':
        final path = Path()
          ..moveTo(size.height * .35, 2)
          ..lineTo(size.width - 2, 2)
          ..lineTo(size.width - 2, size.height - 2)
          ..lineTo(size.height * .35, size.height - 2)
          ..lineTo(2, size.height / 2)
          ..close();
        canvas.drawPath(path, f ?? (Paint()..color = c.withValues(alpha: 0.15)));
        canvas.drawPath(path, p);
        canvas.drawCircle(Offset(size.height * .32, size.height / 2), 5, p);
        break;
      case 'bubble':
        final body = RRect.fromRectAndRadius(Rect.fromLTWH(2, 2, size.width - 4, size.height * .8), const Radius.circular(22));
        final path = Path()
          ..addRRect(body)
          ..moveTo(size.width * .22, size.height * .8)
          ..lineTo(size.width * .16, size.height - 2)
          ..lineTo(size.width * .34, size.height * .8);
        canvas.drawPath(path, f ?? (Paint()..color = Colors.white.withValues(alpha: 0.8)));
        canvas.drawPath(path, p);
        break;
      case 'polaroid':
        final b = size.width * .06;
        final outer = Path()..addRect(r);
        final inner = Path()..addRect(Rect.fromLTRB(b, b, size.width - b, size.height - size.width * .2));
        canvas.drawShadow(outer, Colors.black, 4, false);
        canvas.drawPath(Path.combine(PathOperation.difference, outer, inner), Paint()..color = fill ?? Colors.white);
        canvas.drawRect(r, p..strokeWidth = 1..color = c.withValues(alpha: 0.4));
        break;
      case 'arch':
        final rad = Radius.circular(size.width / 2);
        final arch = RRect.fromRectAndCorners(r.deflate(2), topLeft: rad, topRight: rad, bottomLeft: const Radius.circular(14), bottomRight: const Radius.circular(14));
        if (f != null) canvas.drawRRect(arch, f);
        final ap = Path()..addRRect(arch);
        for (final m in ap.computeMetrics()) {
          for (var d = 0.0; d < m.length; d += 14) {
            canvas.drawPath(m.extractPath(d, min(d + 8, m.length)), p..strokeWidth = 2.2);
          }
        }
        break;
      case 'washitop':
        if (f != null) canvas.drawRRect(RRect.fromRectAndRadius(r.deflate(2), const Radius.circular(18)), f);
        canvas.drawRRect(RRect.fromRectAndRadius(r.deflate(2), const Radius.circular(18)), p..strokeWidth = 2);
        final tw = min(size.width * .45, 180.0);
        final tape = Rect.fromLTWH(size.width / 2 - tw / 2, -10, tw, 22);
        canvas.save();
        canvas.translate(tape.center.dx, tape.center.dy);
        canvas.rotate(-0.03);
        canvas.translate(-tape.center.dx, -tape.center.dy);
        canvas.drawRect(tape, Paint()..color = c.withValues(alpha: .45));
        final sp = Paint()..color = c.withValues(alpha: .35);
        for (var x = tape.left; x < tape.right; x += 12) {
          canvas.drawRect(Rect.fromLTWH(x, tape.top, 6, tape.height), sp);
        }
        canvas.restore();
        break;
      case 'corners':
        final k = min(size.width, size.height) * .16;
        final cp = Paint()..color = c;
        for (final (o, a, b) in [
          (r.topLeft, const Offset(1, 0), const Offset(0, 1)),
          (r.topRight, const Offset(-1, 0), const Offset(0, 1)),
          (r.bottomLeft, const Offset(1, 0), const Offset(0, -1)),
          (r.bottomRight, const Offset(-1, 0), const Offset(0, -1)),
        ]) {
          canvas.drawPath(Path()..moveTo(o.dx, o.dy)..lineTo(o.dx + a.dx * k, o.dy + a.dy * k)..lineTo(o.dx + b.dx * k, o.dy + b.dy * k)..close(), cp);
        }
        break;
      default:
        if (f != null) canvas.drawRect(r, f);
        canvas.drawRect(r.deflate(1.5), p);
    }
  }

  @override
  bool shouldRepaint(FramePainter o) => o.pattern != pattern || o.c != c || o.fill != fill;
}

/// Où poser un nouvel élément : à l'endroit prévu s'il est visible, sinon au milieu de ce qu'on voit de la page.
Offset visibleSpot(String page, Offset wanted) {
  for (final s in _PageSheetState._live) {
    if (!s.mounted || s.widget.pageKey != page) continue;
    final b = s.box, r = s.seen;
    if (b == null || r == null) continue;
    final v = Rect.fromPoints(b.globalToLocal(r.topLeft), b.globalToLocal(r.bottomRight));
    return v.deflate(min(40.0, v.shortestSide / 3)).contains(wanted) ? wanted : v.center;
  }
  return wanted;
}

/// Un élément posé : déplacer, tourner, agrandir (aux doigts ou avec les poignées).
class _DecoView extends StatefulWidget {
  final Deco deco;
  final bool selected, locked;
  const _DecoView({super.key, required this.deco, required this.selected, this.locked = false});
  @override
  State<_DecoView> createState() => _DecoViewState();
}

class _DecoViewState extends State<_DecoView> {
  Offset _grab = Offset.zero; // du doigt au centre de l'élément, en unités de page
  _PageSheetState? _over; // page survolée, quand ce n'est pas la sienne
  OverlayEntry? _ghost; // l'élément suivi du doigt par-dessus l'autre page
  Offset _ghostAt = Offset.zero;

  void _dropGhost() {
    _ghost?.remove();
    _ghost?.dispose();
    _ghost = null;
    _over = null;
  }

  @override
  void dispose() {
    _dropGhost();
    super.dispose();
  }

  double _w0 = 0, _h0 = 0, _r0 = 0;
  bool _snap = false;

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final desk = DeskScope.of(context);
    final d = widget.deco;
    // un élément sorti de la page revient au bord, pour qu'on puisse toujours le toucher
    d.x = d.x.clamp(8.0, pageW - 8);
    d.y = d.y.clamp(8.0, pageH - 8);
    final scale = PageScale.of(context);
    final pal = Pal.byId(store.theme);

    void begin() {
      if (!_snap) {
        store.snapshot(d.page);
        _snap = true;
      }
    }

    const m = 64.0; // marge pour les poignées (dans la zone touchable)
    // l'élément touché part avant que la feuille ne se mette à défiler
    final media = MediaQuery.of(context);
    return Positioned(
      left: d.x - d.w / 2 - m,
      top: d.y - d.h / 2 - m,
      width: d.w + 2 * m,
      height: d.h + 2 * m,
      child: MediaQuery(data: media.copyWith(gestureSettings: const DeviceGestureSettings(touchSlop: 5)), child: IgnorePointer(
        ignoring: widget.locked,
        child: Transform.rotate(
        angle: d.rot,
        child: Stack(clipBehavior: Clip.none, children: [
          Positioned(
            left: m,
            top: m,
            width: d.w,
            height: d.h,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () {
                if (desk.washi != null) desk.arm(null);
                desk.focus(d.page);
                desk.select(d.id);
              },
              onLongPress: () async {
                desk.select(d.id);
                final ok = await showDialog<bool>(
                  context: context,
                  builder: (ctx) => AlertDialog(
                    title: const Text('Enlever cet élément ?'),
                    actions: [
                      TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Garder')),
                      FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Enlever')),
                    ],
                  ),
                );
                if (ok == true) {
                  desk.select('');
                  await store.removeDeco(d);
                }
              },
              onScaleStart: (e) {
                if (desk.washi != null) desk.arm(null);
                desk.focus(d.page);
                if (desk.selected != d.id) desk.select(d.id);
                final b = context.findAncestorStateOfType<_PageSheetState>()?.box;
                _grab = b == null ? Offset.zero : Offset(d.x, d.y) - b.globalToLocal(e.focalPoint);
                _w0 = d.w;
                _h0 = d.h;
                _r0 = d.rot;
                _snap = false;
              },
              onScaleUpdate: (e) {
                begin();
                final mine = context.findAncestorStateOfType<_PageSheetState>();
                final b = mine?.box;
                if (b == null) return;
                final to = b.globalToLocal(e.focalPoint) + _grab;
                d.x = to.dx.clamp(8.0, pageW - 8);
                d.y = to.dy.clamp(8.0, pageH - 8);
                // le doigt est passé sur une autre page : l'élément le suit, et s'y collera
                final under = _PageSheetState.at(e.focalPoint);
                _over = under == null || under.widget.pageKey == d.page ? null : under;
                if (_over != null) {
                  final overlay = Overlay.of(context);
                  _ghostAt = (overlay.context.findRenderObject() as RenderBox).globalToLocal(b.localToGlobal(to));
                  if (_ghost == null) {
                    _ghost = OverlayEntry(
                      builder: (_) => Positioned(
                        left: _ghostAt.dx - d.w / 2,
                        top: _ghostAt.dy - d.h / 2,
                        width: d.w,
                        height: d.h,
                        child: IgnorePointer(child: Transform.scale(scale: scale, child: Transform.rotate(angle: d.rot, child: Material(type: MaterialType.transparency, child: renderDeco(d, store))))),
                      ),
                    );
                    overlay.insert(_ghost!);
                  } else {
                    _ghost!.markNeedsBuild();
                  }
                } else if (_ghost != null) {
                  _dropGhost();
                }
                if (e.pointerCount >= 2) {
                  d.w = max(20, _w0 * e.scale);
                  d.h = d.type == 'washi' ? _h0 : max(20, _h0 * e.scale);
                  d.rot = _r0 + e.rotation;
                }
                store.touchDeco(d, save: false);
              },
              onScaleEnd: (_) {
                _snap = false;
                final over = _over, mine = context.findAncestorStateOfType<_PageSheetState>()?.box;
                final b = over?.box;
                if (over != null && b != null && mine != null) {
                  final g = (Overlay.of(context).context.findRenderObject() as RenderBox).localToGlobal(_ghostAt);
                  final p = b.globalToLocal(g);
                  d.z = store.topZ(over.widget.pageKey);
                  d.page = over.widget.pageKey;
                  d.x = p.dx.clamp(8.0, pageW - 8);
                  d.y = p.dy.clamp(8.0, pageH - 8);
                  desk.focus(d.page);
                }
                _dropGhost();
                store.touchDeco(d);
              },
              child: Opacity(opacity: _over == null ? 1 : 0, child: renderDeco(d, store)),
            ),
          ),
          if (widget.selected) ...[
            Positioned(
              left: m - 6,
              top: m - 6,
              width: d.w + 12,
              height: d.h + 12,
              child: IgnorePointer(child: CustomPaint(painter: FramePainter('dashed', pal.acc, null))),
            ),
            // agrandir
            Positioned(
              left: m + d.w - 20,
              top: m + d.h - 20,
              child: GestureDetector(
                onPanStart: (_) => _snap = false,
                onPanUpdate: (e) {
                  begin();
                  d.w = max(20, d.w + e.delta.dx * 2);
                  d.h = max(12, d.h + e.delta.dy * 2);
                  final round = d.type == 'emoji' || (d.type == 'sticker' && (d.style['shape'] ?? 'round') == 'round');
                  if (round) d.h = d.w;
                  store.touchDeco(d, save: false);
                },
                onPanEnd: (_) => store.touchDeco(d),
                child: _handle(Icons.open_in_full_rounded, pal),
              ),
            ),
            // tourner
            Positioned(
              left: m + d.w / 2 - 20,
              top: m - 56,
              child: GestureDetector(
                onPanStart: (_) => _snap = false,
                onPanUpdate: (e) {
                  begin();
                  d.rot += e.delta.dx / (d.h / 2 + 56);
                  store.touchDeco(d, save: false);
                },
                onPanEnd: (_) => store.touchDeco(d),
                child: _handle(Icons.rotate_right_rounded, pal),
              ),
            ),
          ],
        ]),
      ))),
    );
  }

  Widget _handle(IconData i, Pal pal) => Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(color: pal.acc, shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 3)),
        child: Icon(i, color: Colors.white, size: 20),
      );
}

/// Les actions sur l'élément sélectionné.
class _DecoBar extends StatelessWidget {
  final Deco deco;
  const _DecoBar({required this.deco});

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final desk = DeskScope.of(context);
    final d = deco;
    Widget b(String tip, IconData i, VoidCallback f) => IconButton(tooltip: tip, onPressed: f, icon: Icon(i, size: 24, color: const Color(0xFF3B3346)));
    final colorable = d.type == 'washi' || d.type == 'frame' || d.type == 'text' || d.type == 'sticker' || d.type == 'image' || d.type == 'doodle' || d.type == 'postit' || d.type == 'shape' || d.type == 'kit';
    return Material(
      color: Colors.white,
      elevation: 6,
      borderRadius: BorderRadius.circular(16),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (colorable)
            b('Couleur', Icons.palette_rounded, () async {
              final c = await pickColor(context, store, title: d.type == 'sticker' || d.type == 'image' ? 'Couleur du bord' : 'Couleur');
              if (c == null) return;
              store.snapshot(d.page);
              d.style[d.type == 'sticker' || d.type == 'image' ? 'border' : 'color'] = c;
              store.touchDeco(d);
            }),
          if (d.type == 'frame' || d.type == 'text')
            b('Fond', Icons.format_color_fill_rounded, () async {
              final c = await pickColor(context, store, title: 'Fond', allowNone: true);
              if (c == null) return;
              store.snapshot(d.page);
              final key = d.type == 'frame' ? 'fill' : 'bg';
              if (c == 0) {
                d.style.remove(key);
              } else {
                d.style[key] = (c & 0x00FFFFFF) | 0x66000000;
              }
              store.touchDeco(d);
            }),
          if (d.type == 'washi')
            b('Motif', Icons.texture_rounded, () {
              store.snapshot(d.page);
              final i = washiPatterns.indexOf((d.style['pattern'] as String?) ?? 'stripes');
              d.style['pattern'] = washiPatterns[(i + 1) % washiPatterns.length];
              store.touchDeco(d);
            }),
          if (d.type == 'frame')
            b('Style', Icons.crop_square_rounded, () {
              store.snapshot(d.page);
              final i = framePatterns.indexOf((d.style['pattern'] as String?) ?? 'solid');
              d.style['pattern'] = framePatterns[(i + 1) % framePatterns.length];
              store.touchDeco(d);
            }),
          if (d.type == 'sticker' || d.type == 'image')
            b('Forme', Icons.interests_rounded, () {
              store.snapshot(d.page);
              const shapes = ['round', 'polaroid', 'square', 'plain'];
              final i = shapes.indexOf((d.style['shape'] as String?) ?? 'round');
              d.style['shape'] = shapes[(i + 1) % shapes.length];
              if (d.style['shape'] == 'polaroid') d.h = d.w * 1.2;
              if (d.style['shape'] == 'round') d.h = d.w;
              store.touchDeco(d);
            }),
          if (d.type == 'text' || (d.type == 'kit' && artHasText(d.style['k'] as String?)) || ((d.type == 'sticker' || d.type == 'image') && d.style['shape'] == 'polaroid'))
            b('Texte', Icons.edit_rounded, () async {
              final t = await askText(context, d.type == 'text' || d.type == 'kit' ? 'Texte' : 'Légende', initial: (d.style['text'] as String?) ?? '');
              if (t == null) return;
              store.snapshot(d.page);
              if (t.isEmpty && d.type != 'text') {
                d.style.remove('text');
              } else {
                d.style['text'] = t;
              }
              store.touchDeco(d);
            }),
          if (d.type == 'text')
            b('Police', Icons.font_download_rounded, () {
              store.snapshot(d.page);
              d.style['font'] = d.style['font'] == 'title' ? 'hand' : 'title';
              store.touchDeco(d);
            }),
          b('En sélectionner d’autres', Icons.highlight_alt_rounded, () => desk.startGroup(Group(d.page, decos: {d.id}))),
          b('Devant', Icons.flip_to_front_rounded, () => store.toFront(d, true)),
          b('Derrière', Icons.flip_to_back_rounded, () => store.toFront(d, false)),
          b('Dupliquer', Icons.copy_rounded, () async {
            final c = d.copyTo(d.page, dx: 24, dy: 24);
            await store.addDeco(c);
            desk.select(c.id);
          }),
          b('Favori', Icons.favorite_border_rounded, () async {
            await store.saveFavorite(d);
            if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Ajouté aux favoris de l’atelier')));
          }),
          b('Supprimer', Icons.delete_outline_rounded, () {
            store.removeDeco(d);
            desk.select('');
          }),
        ]),
      ),
    );
  }
}

/// Choisir une couleur : ta palette, puis toutes les couleurs. 0 = aucune (si permis).
Future<int?> pickColor(BuildContext context, Store store, {String title = 'Couleur', bool allowNone = false}) {
  Widget dot(int c, VoidCallback onTap) => GestureDetector(
        onTap: onTap,
        child: Container(
          width: 40,
          height: 40,
          margin: const EdgeInsets.all(4),
          decoration: BoxDecoration(color: Color(c), shape: BoxShape.circle, border: Border.all(color: const Color(0x33000000), width: 2)),
        ),
      );
  return showModalBottomSheet<int>(
    context: context,
    builder: (ctx) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title, style: titleFont(20, const Color(0xFF3B3346))),
          const SizedBox(height: 8),
          Text('MA PALETTE', style: body(11, const Color(0xFF8B8197), w: FontWeight.w800)),
          Wrap(children: [
            for (final c in store.settings.palette) dot(c, () => Navigator.pop(ctx, c)),
            if (allowNone)
              GestureDetector(
                onTap: () => Navigator.pop(ctx, 0),
                child: Container(
                  width: 40,
                  height: 40,
                  margin: const EdgeInsets.all(4),
                  decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: const Color(0x55000000), width: 2)),
                  child: const Icon(Icons.block_rounded, size: 20, color: Color(0x88000000)),
                ),
              ),
          ]),
          const SizedBox(height: 8),
          Text('TOUTES LES COULEURS', style: body(11, const Color(0xFF8B8197), w: FontWeight.w800)),
          Wrap(children: [for (final c in colorChoices) dot(c, () => Navigator.pop(ctx, c))]),
        ]),
      ),
    ),
  );
}

Future<String?> askText(BuildContext context, String title, {String initial = '', String hint = '', bool multi = false}) async {
  final c = TextEditingController(text: initial);
  final r = await showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: TextField(
        controller: c,
        autofocus: true,
        maxLines: multi ? 5 : 1,
        textCapitalization: TextCapitalization.sentences,
        decoration: InputDecoration(hintText: hint),
        onSubmitted: multi ? null : (v) => Navigator.pop(ctx, v.trim()),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Annuler')),
        FilledButton(onPressed: () => Navigator.pop(ctx, c.text.trim()), child: const Text('OK')),
      ],
    ),
  );
  return r;
}

/// Image d'un sticker perso (déjà réduite par le sélecteur) encodée en base64.
String encodeImage(Uint8List bytes) => base64Encode(bytes);


/// Le post-it qui rappelle les signes du bullet journal.
class PostitSigns extends StatelessWidget {
  final Color color;
  final double w, h;
  const PostitSigns({super.key, required this.color, required this.w, required this.h});
  @override
  Widget build(BuildContext context) {
    const ink = Color(0xFF4B4260);
    Widget sign(String kind, String t) => Padding(
          padding: const EdgeInsets.only(bottom: 3),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            SizedBox(width: 18, height: 18, child: CustomPaint(painter: SignPainter(kind, ink))),
            const SizedBox(width: 8),
            Text(t, style: hand(17, ink)),
          ]),
        );
    return SizedBox(
      width: w,
      height: h,
      child: FittedBox(
        child: Container(
          width: 150,
          height: 172,
          padding: const EdgeInsets.fromLTRB(14, 12, 10, 8),
          decoration: BoxDecoration(color: color, boxShadow: const [BoxShadow(color: Color(0x2A000000), blurRadius: 8, offset: Offset(0, 3))]),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.topLeft,
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('mes signes', style: hand(19, const Color(0xFFB0707A))),
            const SizedBox(height: 4),
            sign('task', 'à faire'),
            sign('done', 'fait'),
            sign('moved', 'reporté'),
            sign('event', 'rendez-vous'),
            sign('note', 'note'),
            sign('important', 'important'),
          ]),
          ),
        ),
      ),
    );
  }
}

/// Un signe du bullet journal dessiné à la main.
class SignPainter extends CustomPainter {
  final String kind;
  final Color c;
  SignPainter(this.kind, this.c);
  @override
  void paint(Canvas canvas, Size s) {
    final p = Paint()
      ..color = c
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    final m = s.center(Offset.zero);
    switch (kind) {
      case 'task':
        canvas.drawCircle(m, 3, Paint()..color = c);
      case 'done':
        canvas.drawLine(m + const Offset(-5, -5), m + const Offset(5, 5), p);
        canvas.drawLine(m + const Offset(5, -5), m + const Offset(-5, 5), p);
      case 'moved':
        canvas.drawPath(Path()..moveTo(m.dx - 4, m.dy - 6)..lineTo(m.dx + 4, m.dy)..lineTo(m.dx - 4, m.dy + 6), p);
      case 'event':
        canvas.drawCircle(m, 5, p);
      case 'note':
        canvas.drawLine(m + const Offset(-6, 0), m + const Offset(6, 0), p);
      default:
        canvas.drawLine(m + const Offset(0, -7), m + const Offset(0, 3), p);
        canvas.drawCircle(m + const Offset(0, 7), 1.2, Paint()..color = c);
    }
  }

  @override
  bool shouldRepaint(SignPainter o) => o.kind != kind || o.c != c;
}


/// Les rubans de marque-page d'une page ; le dernier, en pointillés, en ajoute un.
class BookmarkRibbons extends StatelessWidget {
  final String page;
  final bool active;
  const BookmarkRibbons({super.key, required this.page, required this.active});
  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final pal = Pal.byId(store.theme);
    final list = store.pageBookmarks(page);
    Widget ribbon(Color c, {bool ghost = false, String tip = ''}) => Tooltip(
          message: tip,
          child: SizedBox(
            width: 22,
            height: ghost ? 40 : 62,
            child: CustomPaint(painter: _RibbonPainter(c, ghost)),
          ),
        );
    return IgnorePointer(
      ignoring: !active,
      child: Row(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        for (final b in list)
          Padding(
            padding: const EdgeInsets.only(left: 4),
            child: GestureDetector(
              onTap: () => editBookmark(context, store, page, b),
              child: ribbon(Color((store.bmCat(b.cat)?['color'] as num?)?.toInt() ?? 0xFFC07A55), tip: '${store.bmCat(b.cat)?['name'] ?? ''}${b.note.isEmpty ? '' : ' · ${b.note}'}'),
            ),
          ),
        if (active)
          Padding(
            padding: const EdgeInsets.only(left: 4),
            child: GestureDetector(onTap: () => editBookmark(context, store, page, null), child: ribbon(pal.soft, ghost: true, tip: 'Ajouter un marque-page')),
          ),
      ]),
    );
  }
}

class _RibbonPainter extends CustomPainter {
  final Color c;
  final bool ghost;
  _RibbonPainter(this.c, this.ghost);
  @override
  void paint(Canvas canvas, Size s) {
    final p = Path()
      ..moveTo(0, 0)
      ..lineTo(s.width, 0)
      ..lineTo(s.width, s.height)
      ..lineTo(s.width / 2, s.height - 8)
      ..lineTo(0, s.height)
      ..close();
    if (ghost) {
      final dash = Paint()
        ..color = c.withValues(alpha: .5)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4;
      for (final m in p.computeMetrics()) {
        for (var d = 0.0; d < m.length; d += 6) {
          canvas.drawPath(m.extractPath(d, min(d + 3, m.length)), dash);
        }
      }
      return;
    }
    canvas.drawShadow(p, Colors.black, 2, false);
    canvas.drawPath(p, Paint()..color = c);
    canvas.drawLine(Offset(3, 0), Offset(3, s.height - 3), Paint()..color = Colors.white.withValues(alpha: .25)..strokeWidth = 1.2);
  }

  @override
  bool shouldRepaint(_RibbonPainter o) => o.c != c || o.ghost != ghost;
}

/// Poser, changer ou enlever un marque-page.
Future<void> editBookmark(BuildContext context, Store store, String page, Bookmark? b) async {
  final pal = Pal.byId(store.theme);
  var cat = b?.cat ?? (store.settings.bmCats.isEmpty ? '' : '${store.settings.bmCats.first['id']}');
  final note = TextEditingController(text: b?.note ?? '');
  final r = await showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    backgroundColor: pal.paper,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setS) => Padding(
        padding: EdgeInsets.fromLTRB(20, 16, 20, 20 + MediaQuery.of(ctx).viewInsets.bottom),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(b == null ? 'Marque-page' : 'Ce marque-page', style: titleFont(28, pal.ink)),
          const SizedBox(height: 10),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final c in store.settings.bmCats)
              ChoiceChip(
                avatar: CircleAvatar(backgroundColor: Color((c['color'] as num).toInt())),
                label: Text('${c['name']}'),
                selected: cat == c['id'],
                onSelected: (_) => setS(() => cat = '${c['id']}'),
              ),
          ]),
          const SizedBox(height: 8),
          TextField(controller: note, decoration: const InputDecoration(labelText: 'Un petit mot (facultatif)')),
          const SizedBox(height: 6),
          Text('Ton code couleur se règle dans Mon style.', style: body(11.5, pal.soft, w: FontWeight.w600)),
          const SizedBox(height: 12),
          Row(children: [
            if (b != null) TextButton(onPressed: () => Navigator.pop(ctx, 'del'), child: const Text('Enlever')),
            const Spacer(),
            FilledButton(onPressed: () => Navigator.pop(ctx, 'ok'), child: Text(b == null ? 'Poser' : 'OK')),
          ]),
        ]),
      ),
    ),
  );
  if (r == null) return;
  final x = b ?? Bookmark(page: page, cat: cat);
  if (r == 'del') {
    x.del = true;
  } else {
    x
      ..cat = cat
      ..note = note.text.trim();
  }
  await store.touchBookmark(x);
}
