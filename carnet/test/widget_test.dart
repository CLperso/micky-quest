import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:archive/archive.dart';

import 'package:carnet_micky/art.dart';
import 'package:carnet_micky/bac.dart';
import 'package:carnet_micky/couture.dart';
import 'package:carnet_micky/silhouettes.dart';
import 'package:carnet_micky/stickers.dart';
import 'package:carnet_micky/canvas.dart';
import 'package:carnet_micky/group.dart';
import 'package:carnet_micky/index.dart';
import 'package:carnet_micky/ink.dart';
import 'package:carnet_micky/kit.dart';
import 'package:carnet_micky/theme.dart';
import 'package:carnet_micky/main.dart';
import 'package:carnet_micky/model.dart';
import 'package:carnet_micky/packs.dart';
import 'package:carnet_micky/pages/cover.dart';
import 'package:carnet_micky/pages/free.dart';
import 'package:carnet_micky/pages/shelf.dart';
import 'package:carnet_micky/store.dart';
import 'package:carnet_micky/pages/suivi.dart';
import 'package:carnet_micky/seams.dart';
import 'package:carnet_micky/tidy.dart';
import 'package:carnet_micky/tissus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('le carnet s’ouvre et on peut noter une ligne', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1400, 1000));
    final store = Store();
    await tester.runAsync(() => store.load());
    final a = await store.addEntry('Faire mes vaccins', when: '2026-11');
    expect(store.monthEntries('2026-11').any((e) => e.id == a.id), isTrue);
    await tester.pumpWidget(StoreScope(store: store, child: const CarnetApp()));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(Shell), findsOneWidget);
    expect(find.byType(CoverPage), findsOneWidget);
    Future<void> open(String book) async {
      await tester.tap(find.text('Bibliothèque').first);
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.descendant(of: find.byType(Shelf), matching: find.text(book)));
      await tester.pump(const Duration(milliseconds: 400));
    }

    // les textes de la bibliothèque s'enlèvent
    await tester.tap(find.text('Bibliothèque').first);
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('Mes carnets'));
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    await tester.tap(find.text('Masquer cette partie'));
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    expect(find.text('Mes carnets'), findsNothing);
    expect(find.textContaining('deux fois pour'), findsNothing);
    // la couverture décorée se voit sur l'étagère, et s'ouvre d'un toucher
    await store.addDeco(Deco(page: 'cover', type: 'kit', x: 300, y: 200, w: 120, h: 120, style: {'k': 'noeud', 'color': 0xFFE9A9A6}));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(CoverMini), findsWidgets);
    await tester.tap(find.byTooltip('Style du carnet').first);
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    expect(find.text('Renommer'), findsOneWidget);
    await tester.tap(find.text('Couverture'));
    await tester.pumpAndSettle(const Duration(milliseconds: 100)); // la page précédente finit de glisser
    expect(find.byType(CoverPage), findsOneWidget);
    await tester.tapAt(tester.getBottomLeft(find.byType(CoverPage)) + const Offset(60, -60));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Semaine'), findsWidgets);
    await tester.tap(find.byTooltip('Écrire et dessiner'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(PenBar), findsOneWidget);
    await tester.tap(find.text('Semaine').first);
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('Mois').first);
    await tester.pump(const Duration(milliseconds: 300));
    await tester.ensureVisible(find.byTooltip('Calque'));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.byTooltip('Calque'));
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    await tester.tap(find.text('Calligraphie'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Transparence'), findsOneWidget);
    await tester.tap(find.text('Motifs à dessiner'));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('Lettrage'));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    await open('Mes pages');
    expect(find.text('une page'), findsOneWidget);
    await open('Journal');
    expect(find.text('Mon journal'), findsOneWidget);
    await tester.tap(find.text('Agenda').first);
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Couverture'), findsNothing);
    // à la verticale, les vues de l'agenda restent visibles
    await tester.binding.setSurfaceSize(const Size(820, 1180));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('Mois'));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byTooltip('Choisir un mois'), findsOneWidget);
    await tester.binding.setSurfaceSize(const Size(1400, 1000));
    await tester.pump(const Duration(milliseconds: 300));
    // l'onglet Suivi : on répond d'un toucher, le graphique suit, un second toucher retire la réponse
    await tester.tap(find.text('Suivi').first);
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    expect(find.text('Ma journée'), findsOneWidget);
    expect(find.text('rien encore'), findsNWidgets(6));
    await tester.tap(find.byKey(const ValueKey('a-mood-3')));
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    expect(find.text('rien encore'), findsNWidgets(5));
    expect(find.text('bien'), findsNWidgets(2)); // la réponse, et le résumé
    await tester.tap(find.byKey(const ValueKey('a-mood-3')));
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    expect(find.text('rien encore'), findsNWidgets(6));
    for (final v in ['Mois', 'Année', 'Semaine']) {
      await tester.tap(find.text(v).last);
      await tester.pumpAndSettle(const Duration(milliseconds: 100));
      expect(find.text({'Mois': 'Mon mois', 'Année': 'Mon année', 'Semaine': 'Ma semaine'}[v]!), findsOneWidget);
    }
    await tester.tap(find.text('choisir mes suivis'));
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    expect(find.text('Mes suivis'), findsOneWidget);
    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    await tester.tap(find.byTooltip('Mon style'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Mon style'), findsWidgets);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });

  Future<List<int>> pixels(Stroke s) async {
    final rec = ui.PictureRecorder();
    paintStroke(Canvas(rec), s);
    final img = await rec.endRecording().toImage(120, 120);
    return (await img.toByteData())!.buffer.asUint8List();
  }

  List<double> wave(double Function(int i) pressure) => [
        for (var i = 0; i <= 40; i++) ...[10 + i * 2.5, 60 + 30 * math.sin(i / 5), pressure(i)]
      ];

  testWidgets('l’épaisseur ne dépend pas de la pression, sauf pour le pinceau et le crayon à papier', (tester) async {
    await tester.runAsync(() async {
      for (final n in nibs) {
        final soft = await pixels(Stroke(color: 0xFF000000, width: n.width, tool: n.id, pts: wave((_) => .5)));
        final hard = await pixels(Stroke(color: 0xFF000000, width: n.width, tool: n.id, pts: wave((i) => i.isEven ? .1 : 1)));
        expect(soft.any((v) => v != 0), isTrue, reason: n.id);
        if (n.pressure == 0 && n.id != 'crayon') expect(listEquals(soft, hard), isTrue, reason: n.id);
      }
    });
  });

  testWidgets('la plume large est fine dans son axe et large en travers', (tester) async {
    await tester.runAsync(() async {
      int ink(List<int> px) => [for (var i = 3; i < px.length; i += 4) px[i]].fold(0, (a, b) => a + b);
      Stroke line(double dy) => Stroke(color: 0xFF000000, width: 12, tool: 'calligraphie', pts: [for (var i = 0; i <= 20; i++) ...[30 + i * 3.0, 60 + dy * (i - 10) * 3, .5]]);
      final thin = ink(await pixels(line(-1))), wide = ink(await pixels(line(1)));
      expect(wide, greaterThan(thin * 2.5));
    });
  });

  test('le trait reste sous la pointe, même dans les petites boucles', () {
    final pts = <double>[];
    for (var i = 0; i <= 60; i++) {
      pts.addAll([100 + 10 * math.cos(i / 4), 100 + 10 * math.sin(i / 4), .5]);
    }
    final c = centerLine(Stroke(color: 0xFF000000, width: 2, tool: 'bille', pts: pts));
    for (final o in c) {
      expect(((o - const Offset(100, 100)).distance - 10).abs(), lessThan(0.4));
    }
    expect(c.last.dx, closeTo(pts[pts.length - 3], 1e-9));
  });

  testWidgets('la paume ne déplace pas la page pendant qu’on écrit', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: ZoomBox(child: SizedBox.expand(key: Key('page'), child: ColoredBox(color: Color(0xFFFFFFFF))))));
    Offset at() => tester.getTopLeft(find.byKey(const Key('page')));
    double width() => tester.getBottomRight(find.byKey(const Key('page'))).dx - at().dx;
    final w0 = width();
    final pen = await tester.startGesture(const Offset(300, 200), pointer: 1, kind: ui.PointerDeviceKind.stylus);
    final palmA = await tester.startGesture(const Offset(400, 300), pointer: 2);
    final palmB = await tester.startGesture(const Offset(460, 340), pointer: 3);
    await palmA.moveBy(const Offset(-80, -60));
    await palmB.moveBy(const Offset(80, 60));
    await pen.moveBy(const Offset(20, 0));
    await tester.pump();
    expect(width(), w0);
    for (final g in [pen, palmA, palmB]) {
      await g.up();
    }
  });

  testWidgets('deux doigts zooment ; une paume, non', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: Material(child: ZoomBox(child: SizedBox.expand(key: Key('page'), child: ColoredBox(color: Color(0xFFFFFFFF)))))));
    double width() => tester.getBottomRight(find.byKey(const Key('page'))).dx - tester.getTopLeft(find.byKey(const Key('page'))).dx;
    Future<void> spread(double by, {bool third = false}) async {
      final a = await tester.startGesture(const Offset(300, 300), pointer: 11);
      final b = await tester.startGesture(const Offset(400, 300), pointer: 12);
      final c = third ? await tester.startGesture(const Offset(420, 360), pointer: 13) : null;
      for (var i = 0; i < 5; i++) {
        await a.moveBy(Offset(-by / 5, 0));
        await b.moveBy(Offset(by / 5, 0));
      }
      await a.up();
      await b.up();
      await c?.up();
      await tester.pump();
    }

    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 700))); // le stylet du test précédent est loin
    final w0 = width();
    await spread(6); // la main qui se pose bouge un peu
    expect(width(), w0);
    await spread(100, third: true); // trois contacts : une paume
    expect(width(), w0);
    await spread(100);
    expect(width(), greaterThan(w0 * 1.3));
    await tester.tap(find.byTooltip('Revenir à la page entière'));
    await tester.pump();
    expect(width(), w0);
  });

  test('l’anticipation suit un geste droit, et se tait dans un virage', () {
    Duration ms(int m) => Duration(milliseconds: m);
    final straight = [for (var i = 0; i < 8; i++) (ms(i * 4), Offset(i * 4.0, 0))];
    final a = aheadOf(straight)!;
    expect(a.dx, inInclusiveRange(34, 43));
    expect(a.dy, 0);
    final turn = [for (var i = 0; i < 5; i++) (ms(i * 4), Offset(i * 4.0, 0)), for (var i = 1; i < 3; i++) (ms(16 + i * 4), Offset(16, i * 4.0))];
    expect(aheadOf(turn), isNull);
  });

  testWidgets('l’encre gardée en image est la même que l’encre dessinée', (tester) async {
    await tester.runAsync(() async {
      final strokes = [
        for (var i = 0; i < 60; i++)
          Stroke(color: 0xFF4A3F3C, width: 2.6, tool: 'bille', pts: [for (var j = 0; j < 8; j++) ...[10.0 + j * 10, 4.0 + i * 1.8 + (j.isEven ? 1 : 0), .5]]),
      ];
      Future<int> total(InkCache? cache, List<Stroke> l) async {
        final rec = ui.PictureRecorder();
        InkPainter(l, null, 0, cache: cache, ratio: 2).paint(Canvas(rec), const Size(120, 120));
        final img = await rec.endRecording().toImage(120, 120);
        final px = (await img.toByteData())!.buffer.asUint8List();
        return [for (var i = 3; i < px.length; i += 4) px[i]].fold<int>(0, (a, b) => a + b);
      }

      final cache = InkCache();
      for (final n in [10, 30, 40, 60]) {
        final l = strokes.sublist(0, n);
        final plain = await total(null, l), cached = await total(cache, l);
        expect((plain - cached).abs() / plain, lessThan(.03), reason: '$n traits');
      }
      expect(cache.count, greaterThan(30));
      // un trait effacé disparaît aussi de l'image
      final less = strokes.sublist(5);
      expect((await total(cache, less) - await total(null, less)).abs() / await total(null, less), lessThan(.03));
      cache.clear();
    });
  });

  testWidgets('l’encre enregistrée à part est retrouvée, puis fondue dans le carnet', (tester) async {
    await tester.runAsync(() async {
      final a = Store();
      await a.load();
      await a.save();
      a.ink('day:2026-12-20:L').strokes.add(Stroke(color: 0xFF000000, width: 2, pts: [1, 1, .5, 5, 5, .5]));
      await a.touchInk('day:2026-12-20:L', quiet: true);
      await a.saveInk(); // seulement la page écrite
      final b = Store();
      await b.load();
      expect(b.ink('day:2026-12-20:L').strokes.length, 1);
      await b.flush();
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getKeys().where((k) => k.contains('_ink_')), isEmpty);
      final c = Store();
      await c.load();
      expect(c.ink('day:2026-12-20:L').strokes.length, 1);
      await Future<void>.delayed(const Duration(milliseconds: 800));
    });
  });

  testWidgets('journal : décors d’office enlevés, jours écrits retrouvés, annuler un trait', (tester) async {
    final store = Store();
    await tester.runAsync(() async {
      await store.load();
      for (final d in [...seedDoodles('jrn:2026-12-01:L', 1), ...seedDoodles('week:2026-12-14:R', 2), Deco(page: 'day:2026-12-01:L', type: 'postit', x: pageW - 104, y: pageH - 150, w: 150, h: 172, rot: 0.05, style: {'color': 0xFFF6E7A8})]) {
        store.decos[d.id] = d;
      }
      final mine = Deco(page: 'jrn:2026-12-02:L', type: 'doodle', x: 200, y: 200, w: 40, h: 40, style: {'kind': 'lune'});
      store.decos[mine.id] = mine;
      store.ink('jrn:2026-12-03:R').strokes.add(Stroke(color: 0xFF000000, width: 2, pts: [1, 1, .5, 5, 5, .5]));
      await store.save();
      final again = Store();
      await again.load();
      for (final k in ['jrn:2026-12-01:L', 'week:2026-12-14:R', 'day:2026-12-01:L']) {
        expect(again.pageDecos(k), isEmpty);
      }
      expect(again.pageDecos('jrn:2026-12-02:L').length, 1);
      expect(again.writtenDays('jrn'), {'2026-12-02', '2026-12-03'});
      final s = Stroke(color: 0xFF000000, width: 2, pts: [1, 1, .5]);
      again.snapshotStroke('jrn:2026-12-03:R', s);
      again.ink('jrn:2026-12-03:R').strokes.add(s);
      await again.undo();
      expect(again.ink('jrn:2026-12-03:R').strokes.length, 1);
      // plusieurs doubles pages dans la même journée
      expect(journalKey('jrn', '2026-12-03', 1, 'R'), 'jrn:2026-12-03:R');
      expect(again.journalSpreads('jrn', '2026-12-03'), 1);
      again.ink(journalKey('jrn', '2026-12-04', 3, 'L')).strokes.add(s);
      expect(again.journalSpreads('jrn', '2026-12-04'), 3);
      expect(again.writtenDays('jrn'), contains('2026-12-04'));
      await again.flush();
    });
  });

  testWidgets('on ajoute une double page au jour', (tester) async {
    await tester.binding.setSurfaceSize(const Size(820, 1180));
    final store = Store();
    await tester.runAsync(() => store.load());
    final got = <int>[];
    Widget strip(int spread) => StoreScope(
        store: store,
        child: MaterialApp(home: Material(child: SizedBox(height: 84, child: DayStrip(day: DateTime(2026, 12, 16), pagePrefix: 'jrn', onPick: (_) {}, onIndex: () {}, spread: spread, onSpread: got.add)))));
    await tester.pumpWidget(strip(1));
    expect(find.text('1 / 2'), findsNothing);
    await tester.tap(find.text('page'));
    expect(got, [2]);
    await tester.pumpWidget(strip(2));
    expect(find.text('2 / 2'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('les nouveaux stickers se dessinent', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1400, 1000));
    await tester.pumpWidget(MaterialApp(home: SingleChildScrollView(child: Wrap(children: [for (final k in artKits.values.expand((e) => e)) artThumb(k)]))));
    expect(tester.takeException(), isNull);
  });

  testWidgets('les modèles et les kits se dessinent', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1400, 1000));
    final store = Store();
    await tester.runAsync(() => store.load());
    final pal = Pal.byId('automne');
    await tester.pumpWidget(StoreScope(
        store: store,
        child: MaterialApp(
            home: SingleChildScrollView(
                child: Wrap(children: [
          for (final m in pageModels) SizedBox(width: 120, height: 172, child: ModelPreview(items: m.build(pal), paper: pal.paper)),
          for (final k in stickerKits.values.expand((e) => e)) kitThumb(k, pal),
        ])))));
    await tester.pump(const Duration(milliseconds: 300));
    expect(tester.takeException(), isNull);
    await applyModel(store, 'free:x', pageModels[1].build(pal));
    expect(store.pageDecos('free:x').length, greaterThan(3));
  });

  test('les formes donnent des points', () {
    for (final f in ['ligne', 'rect', 'ovale', 'fleche']) {
      expect(shapePoints(f, const Offset(0, 0), const Offset(50, 40)).first.length, greaterThan(3), reason: f);
    }
  });

  test('un zip de stickers se range par dossier', () {
    final a = Archive()
      ..addFile(ArchiveFile('Études/01.webp', 3, [1, 2, 3]))
      ..addFile(ArchiveFile('../../piege/02.png', 2, [4, 5]))
      ..addFile(ArchiveFile('__MACOSX/._01.webp', 1, [0]))
      ..addFile(ArchiveFile('lisez-moi.txt', 1, [0]))
      ..addFile(ArchiveFile('seul.png', 1, [9]));
    final l = Packs.unpack('Mon paquet.zip', Uint8List.fromList(ZipEncoder().encode(a)));
    expect(l.map((e) => (e.$1, e.$2)).toList(), [('Études', '01.webp'), ('piege', '02.png'), ('Mon paquet', 'seul.png')]);
    expect(l.first.$3, [1, 2, 3]);
    expect(Packs.unpack('x.pdf', Uint8List.fromList([1, 2, 3, 4])), isEmpty);
  });

  test('un sticker collé devient net quand son paquet est réimporté', () async {
    final store = Store();
    await store.load();
    final id = await store.addImage('AAAA', as: 'stk-Bureau-01.webp-3');
    expect(store.imageBytes(id), [0, 0, 0]);
    expect(await store.refreshStickers({'Bureau': {'01.webp': Uint8List.fromList([7, 8]), '02.webp': Uint8List.fromList([1])}}), 1);
    expect(store.imageBytes(id), [7, 8]);
  });

  testWidgets('les stickers vont sur la feuille active, et passent d’une page à l’autre', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1400, 1000));
    final store = Store();
    await tester.runAsync(() => store.load());
    final desk = Desk();
    final p = FreePage(title: 'Craft');
    store.freePages[p.id] = p..sheets = 2;
    final k1 = 'free:${p.id}', k2 = 'free:${p.id}:2';
    await tester.pumpWidget(StoreScope(
      store: store,
      child: DeskScope(
        desk: desk,
        child: MaterialApp(home: Scaffold(body: Center(child: SizedBox(width: 600, height: 900, child: FreeSheets(id: p.id, first: PageSheet(pageKey: k1, flat: true, child: const SizedBox.expand())))))),
      ),
    ));
    desk.setMode(Mode.deco);
    await tester.pump(const Duration(milliseconds: 300));
    await tester.drag(find.byType(ListView), const Offset(0, -700));
    await tester.pumpAndSettle();
    expect(desk.focusPage, k2);
    // un sticker posé sur la deuxième feuille, puis tiré sur la première
    final d = Deco(page: k2, type: 'emoji', x: 300, y: 200, w: 80, h: 80, style: {'emoji': '🌸'});
    await store.addDeco(d);
    await tester.pumpAndSettle();
    final g = await tester.startGesture(tester.getCenter(find.text('🌸')));
    for (var i = 0; i < 12; i++) {
      await g.moveBy(const Offset(0, -30));
      await tester.pump(const Duration(milliseconds: 16));
    }
    await g.up();
    await tester.pumpAndSettle();
    expect(d.page, k1);
    expect(desk.focusPage, k1);
    expect(tester.takeException(), isNull);
    await store.undo();
    expect(store.pageDecos(k2).length, 1);
    expect(store.pageDecos(k1), isEmpty);
  });

  // ------------------------------------------------------------ carnet de couture
  Future<Uint8List> photo(int w, int h, Color c) async {
    final rec = ui.PictureRecorder();
    Canvas(rec)
      ..drawRect(Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble()), Paint()..color = c)
      ..drawCircle(Offset(w / 2, h / 2), w / 5, Paint()..color = const Color(0xFFFFFFFF));
    final im = await rec.endRecording().toImage(w, h);
    return (await im.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List();
  }

  Stroke loop(Offset c, double r, {double gap = 0}) =>
      Stroke(color: 0xFF000000, width: 2.6, tool: 'bille', pts: [for (var i = 0; i <= 100; i++) ...[c.dx + r * math.cos(gap / 2 + i * (2 * math.pi - gap) / 100), c.dy + r * math.sin(gap / 2 + i * (2 * math.pi - gap) / 100), .5]]);

  test('l’image d’un lien partagé est trouvée', () async {
    expect(linkIn('Regarde https://pin.it/4abCD !'), 'https://pin.it/4abCD');
    expect(imageInHtml('<meta content="https://i.pinimg.com/236x/a/b.jpg?x=1&amp;y=2" property="og:image">'), 'https://i.pinimg.com/736x/a/b.jpg?x=1&y=2');
    expect(imageInHtml(r'{"url":"https:\/\/i.pinimg.com\/474x\/c\/d.jpg"}'), 'https://i.pinimg.com/736x/c/d.jpg');
    expect(imageInHtml('<p>rien</p>'), isNull);
    final big = Uint8List(600);
    final got = await imageFromLink('https://pin.it/x',
        client: MockClient((r) async => r.url.host == 'i.pinimg.com' ? http.Response.bytes(big, 200, headers: {'content-type': 'image/jpeg'}) : http.Response('<meta property="og:image" content="https://i.pinimg.com/736x/a.jpg">', 200)));
    expect(got!.length, 600);
    expect(await imageFromLink('https://exemple.fr', client: MockClient((_) async => http.Response('rien', 200))), isNull);
  });

  testWidgets('les photos sont allégées, détourées, et gardent leurs proportions', (tester) async {
    await tester.runAsync(() async {
      final raw = await photo(1800, 900, const Color(0xFF3366AA));
      final (b, w, h) = await lighten(raw, 1400);
      expect((w, h), (1400, 700));
      expect(b.sublist(0, 2), [0xFF, 0xD8]); // JPEG
      final back = await decodeImage(b);
      expect((back.width, back.height), (1400, 700));
      final avg = await averageColor(await photo(40, 40, const Color(0xFF204060)));
      expect(avg >> 24 & 0xFF, 255);
      final cut = await cutOut(raw, const [Offset(.25, .25), Offset(.75, .25), Offset(.75, .75), Offset(.25, .75)]);
      final c = await decodeImage(cut!);
      expect(c.width, lessThan(560));
      expect(await cutOut(raw, const [Offset(.1, .1), Offset(.2, .2)]), isNull);
      final i = BacItem.of('1766-abc_1400x700.jpg', b)!;
      expect((i.w, i.h, i.png, i.file), (1400, 700, false, '1766-abc_1400x700.jpg'));
    });
  });

  testWidgets('un tissu remplit un dessin, même mal fermé, sans déborder', (tester) async {
    await tester.runAsync(() async {
      const size = Size(300, 300), c = Offset(150, 150);
      final closed = (await computeFill([loop(c, 60)], size, c, 0xFF112233, tex: 'fab-x', scale: 2))!;
      expect(closed.tex, 'fab-x');
      expect(closed.contains(const Offset(150, 100)), isTrue);
      expect(closed.contains(const Offset(20, 20)), isFalse);
      final open = (await computeFill([loop(c, 60, gap: .2)], size, c, 0xFF112233))!; // 12 unités d'ouverture
      expect(open.contains(const Offset(150, 100)), isTrue);
      expect(open.contains(const Offset(20, 20)), isFalse);
      final wide = (await computeFill([loop(c, 60, gap: 2.5)], size, c, 0xFF112233))!; // vraiment ouvert : tout se remplit
      expect(wide.contains(const Offset(20, 20)), isTrue);
      final again = Fill.fromJson(closed.toJson());
      expect((again.tex, again.scale), ('fab-x', 2));
      // le motif s'affiche
      final tex = await photo(40, 40, const Color(0xFFCC2222));
      Tex.source = (id) => id == 'fab-x' ? tex : null;
      Tex.of('fab-x');
      for (var i = 0; i < 40 && Tex.of('fab-x') == null; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
      final rec = ui.PictureRecorder();
      paintFill(Canvas(rec), closed);
      final im = await rec.endRecording().toImage(300, 300);
      final px = (await im.toByteData())!.buffer.asUint8List();
      final reds = [for (var i = 0; i < px.length; i += 4) if (px[i + 3] > 200 && px[i] > 180 && px[i + 1] < 80) i].length;
      expect(reds, greaterThan(500));
      Tex.source = null;
    });
  });

  test('le miroir reflète un trait, et l’annuler enlève les deux', () async {
    final store = Store();
    await store.load();
    final s = Stroke(color: 0xFF000000, width: 3, tool: 'calligraphie', angle: 30, pts: [100, 50, .5, 120, 60, .7]);
    final m = mirrored(s, 300);
    expect(m.pts, [500, 50, .5, 480, 60, .7]);
    expect(m.angle, 150);
    store.snapshotStroke('free:m', s, m);
    store.ink('free:m').strokes.addAll([s, m]);
    await store.undo();
    expect(store.ink('free:m').strokes, isEmpty);
    expect(store.mirrorAxis('free:m'), pageW / 2);
    await store.touchGuide(Guide(page: 'free:m#sil', type: 'silhouette', motif: 'face', x: .4));
    expect(store.mirrorAxis('free:m'), closeTo(240, .01));
    await store.flush();
  });

  test('décliner : copie entière, ou six petits dans la page', () async {
    final store = Store();
    await store.load();
    expect(store.notebooks.values.where((n) => n.kind == 'atelier').length, 1);
    final p = await store.addFreePage(title: 'Trousse', paper: 'plain', nb: 'couture');
    final key = 'free:${p.id}';
    store.ink(key).strokes.add(loop(const Offset(300, 400), 200));
    store.ink(key).fills.add(Fill(color: 1, runs: [400, 200, 300], tex: 'fab-a'));
    await store.touchGuide(Guide(page: '$key#sil', type: 'silhouette', motif: 'dos'));
    final c = await duplicatePage(store, p);
    expect(store.ink('free:${c.id}').fills.single.tex, 'fab-a');
    expect(store.guide('free:${c.id}#sil')!.motif, 'dos');
    store.ink('free:${c.id}').strokes.first.pts[0] = 0;
    expect(store.ink(key).strokes.first.pts[0], isNot(0));
    final six = (await sheetOfSix(store, p, key))!;
    final l = store.ink('free:${six.id}').strokes;
    expect(l.length, 6);
    expect((Offset.zero & const Size(pageW, pageH)).contains(strokesBounds(l).topLeft), isTrue);
    expect((Offset.zero & const Size(pageW, pageH)).contains(strokesBounds(l).bottomRight), isTrue);
    expect(store.nbPages('couture').length, 3);
    await store.flush();
  });

  test('un tableau Pinterest se retrouve d’après son lien', () async {
    expect(boardPath('https://fr.pinterest.com/charlotte/couture-%C3%A9t%C3%A9/?invite_code=1'), 'charlotte/couture-été');
    expect(boardPath('https://www.pinterest.co.uk/a_b/robes/manches/'), 'a_b/robes');
    for (final u in ['https://www.pinterest.com/pin/123/', 'https://www.pinterest.com/charlotte/', 'https://www.pinterest.com/charlotte/_saved/', 'https://exemple.fr/a/b']) {
      expect(boardPath(u), isNull);
    }
    expect(await findBoard('@charlotte/Mes Trousses'), 'charlotte/mes-trousses');
    final hops = MockClient((r) async => switch (r.url.host) {
          'pin.it' => http.Response('', 302, headers: {'location': 'https://api.pinterest.com/url_shortener/x/redirect/'}),
          'api.pinterest.com' => http.Response('', 302, headers: {'location': 'https://www.pinterest.com/charlotte/couture/?invite_code=z'}),
          _ => http.Response('', 404),
        });
    expect(await findBoard('Regarde mon tableau https://pin.it/abc', client: hops), 'charlotte/couture');
    expect(() => fetchBoard('a/b', client: MockClient((_) async => http.Response('non', 404))), throwsA(isA<BoardMissing>()));
    final rss = MockClient((r) async => r.url.path.endsWith('.rss')
        ? http.Response('<item><link>https://www.pinterest.com/pin/77/</link><description>&lt;img src="https://i.pinimg.com/236x/a/b.jpg"&gt;</description></item>', 200)
        : http.Response('', 500));
    expect(await fetchBoard('a/b', client: rss), [('77', 'https://i.pinimg.com/236x/a/b.jpg')]);
  });

  testWidgets('les épingles d’un tableau arrivent une seule fois', (tester) async {
    final dir = Directory.systemTemp.createTempSync('board');
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('plugins.flutter.io/path_provider'), (_) async => dir.path);
    await tester.runAsync(() async {
      final pic = await photo(300, 400, const Color(0xFF99AA88));
      var ids = ['2', '1'];
      final c = MockClient((r) async => r.url.host == 'i.pinimg.com'
          ? http.Response.bytes(pic, 200, headers: {'content-type': 'image/png'})
          : http.Response(jsonEncode({
              'data': {
                'pins': [for (final i in ids) {'id': i, 'images': {'564x': {'url': 'https://i.pinimg.com/564x/$i.jpg'}}}]
              }
            }), 200));
      final bac = Bac();
      await bac.syncBoards(['a/b'], every: 0, client: c);
      expect([for (final i in bac.items) i.id.split('-p').last], ['2', '1']); // la plus récente d'abord
      await bac.remove(bac.items.first);
      ids = ['3', '2', '1'];
      await bac.syncBoards(['a/b'], every: 0, client: c);
      expect([for (final i in bac.items) i.id.split('-p').last], ['3', '1']); // l'enlevée ne revient pas
      expect(bac.boardNote, '');
      final again = Bac(); // après un redémarrage
      await again.syncBoards(['a/b'], every: 0, client: c);
      expect(again.items.length, 2);
    });
    dir.deleteSync(recursive: true);
  });

  test('un tissu composé s’écrit en une ligne, et suit mes réglages', () async {
    final c = Cloth(base: 'lin', color: 0xFF112233, pat: 'pois', patColor: 0xFF445566, patScale: .5, opacity: .4);
    final d = Cloth.of(c.id);
    expect((d.base, d.color, d.pat, d.patColor, d.patScale, d.opacity, d.sheer), ('lin', 0xFF112233, 'pois', 0xFF445566, .5, .4, true));
    expect(Cloth.of('fab-x').plainPhoto, isTrue);
    expect(Fabric.fromJson(Fabric(tex: c.id).toJson()).look, c.id);
    expect(Notebook.fromJson(Notebook(title: 'x', board: 'a/b').toJson()).board, 'a/b');
    for (final (k, _) in textures.skip(1)) {
      expect(File('assets/tissus/$k.webp').existsSync(), isTrue, reason: k);
    }
    for (final (k, _, _) in patterns) {
      expect(File('assets/tissus/m_$k.webp').existsSync(), isTrue, reason: k);
    }
    for (final f in readyFabrics) {
      final k = Cloth.of(f.look);
      expect(textures.any((t) => t.$1 == k.base) && (k.pat.isEmpty || patterns.any((t) => t.$1 == k.pat)), isTrue, reason: f.name);
    }
  });

  testWidgets('verser, régler en direct, superposer un voile, vider', (tester) async {
    await tester.runAsync(() async {
      final store = Store();
      await store.load();
      final desk = Desk();
      const at = Offset(300, 400);
      store.ink('free:z').strokes.add(loop(at, 100));
      final fills = store.ink('free:z').fills;
      desk.pour(readyFabrics.firstWhere((f) => f.id == 'std-lin'));
      expect(await pourAt(store, desk, 'free:z', at), isTrue);
      desk.retouch(store, (f) => f.tex = (Cloth.of(f.look).copy()..pat = 'vichy').id);
      expect(Cloth.of(fills.single.tex).pat, 'vichy');
      expect(readyFabrics.firstWhere((f) => f.id == 'std-lin').look, isNot(contains('vichy'))); // l'original ne bouge pas
      desk.pour(readyFabrics.firstWhere((f) => f.id == 'std-tulle'));
      await pourAt(store, desk, 'free:z', at);
      expect(fills.length, 2); // le tulle se pose par-dessus
      await pourAt(store, desk, 'free:z', at);
      expect(fills.length, 2); // le même tissu au même endroit : on le reprend, sans l'empiler
      // les couches : choisir celle du dessous, la recolorer, la monter, l'enlever
      expect(desk.layers(store).length, 2);
      desk.take(store, fills.first);
      desk.retouch(store, (f) => f.tex = (Cloth.of(f.look).copy()..color = 0xFF112233).id);
      expect((Cloth.of(fills.first.tex).color, Cloth.of(fills.last.tex).base), (0xFF112233, 'tulle'));
      await desk.moveLayer(store, fills.first, 1);
      expect([for (final f in fills) Cloth.of(f.tex).base], ['tulle', 'lin']);
      await desk.dropLayer(store, fills.last);
      expect(Cloth.of(fills.single.tex).base, 'tulle');
      expect(desk.pick(store, 'free:z', at), isTrue);
      expect(Cloth.of(desk.look!.look).base, 'tulle');
      expect(desk.pick(store, 'free:z', const Offset(5, 5)), isFalse);
      desk
        ..pour(readyFabrics.firstWhere((f) => f.id == 'std-roses'))
        ..setOver(true);
      await pourAt(store, desk, 'free:z', at);
      expect(fills.length, 2); // « Par-dessus » vaut pour n'importe quel tissu
      desk.pour(readyFabrics.firstWhere((f) => f.id == 'std-cuir'));
      await pourAt(store, desk, 'free:z', at);
      expect(fills.length, 1);
      desk.pour(null);
      await pourAt(store, desk, 'free:z', at);
      expect(fills, isEmpty);
      await store.flush();
    });
  });

  testWidgets('le crayon fonce quand on appuie, et s’élargit quand on le couche', (tester) async {
    for (final (p, d) in [(.0, 0.0), (.37, 45.0), (1.0, 90.0)]) {
      expect(leadOf(packLead(p, d)), (p, d));
    }
    expect(leadOf(.5), (.5, 0)); // un ancien trait garde sa pression
    await tester.runAsync(() async {
      for (final t in ['t:grain', 't:mine', 't:meplat']) {
        Tex.of(t);
      }
      for (var i = 0; i < 50 && ['t:grain', 't:mine', 't:meplat'].any((t) => Tex.of(t) == null); i++) {
        await Future<void>.delayed(const Duration(milliseconds: 40));
      }
      expect(Tex.of('t:grain'), isNotNull);
      Stroke line(double p, double deg) => Stroke(color: 0xFF000000, width: 2.2, tool: 'crayon', pts: [for (var x = 20.0; x <= 180; x += 4) ...[x, 100, packLead(p, deg)]]);
      Future<(double, int)> look(Stroke s) async {
        final rec = ui.PictureRecorder();
        paintStroke(Canvas(rec), s);
        final im = await rec.endRecording().toImage(200, 200);
        final px = (await im.toByteData())!.buffer.asUint8List();
        var on = 0.0, high = 0;
        for (var x = 40; x < 160; x++) {
          on += math.max(px[(99 * 200 + x) * 4 + 3], px[(100 * 200 + x) * 4 + 3]);
        }
        for (var y = 0; y < 200; y++) {
          var row = 0;
          for (var x = 40; x < 160; x++) {
            row += px[(y * 200 + x) * 4 + 3];
          }
          if (row / 120 > 6) high++;
        }
        return (on / 120, high);
      }

      final (light, thin) = await look(line(.1, 20));
      final (mid, _) = await look(line(.45, 20));
      final (hard, _) = await look(line(1, 20));
      expect(light, greaterThan(15)); // léger, mais visible
      expect(mid, greaterThan(light * 1.3));
      expect(hard, greaterThan(mid * 1.2));
      final (shade, wide) = await look(line(.45, 75));
      expect(wide, greaterThan(thin * 3));
      expect(shade, lessThan(hard));
      expect((line(.5, 75).shading, line(.5, 25).shading), (true, false));
    });
  });

  testWidgets('le flou adoucit un trait, l’estompe l’étire', (tester) async {
    await tester.runAsync(() async {
      Future<int> alpha(String? tool, Offset at) async {
        final ink = [
          Stroke(color: 0xFF000000, width: 6, tool: 'gel', pts: [for (var x = 40.0; x <= 160; x += 5) ...[x, 100, .5]]),
          if (tool != null) Stroke(color: 0, width: 40, tool: tool, angle: 90, pts: [for (var y = 90.0; y <= 140; y += 4) ...[100, y, .5]]),
        ];
        final rec = ui.PictureRecorder();
        InkPainter(ink, null, 0, ratio: 1).paint(Canvas(rec), const Size(200, 200));
        final im = await rec.endRecording().toImage(200, 200);
        final px = (await im.toByteData())!.buffer.asUint8List();
        return px[(at.dy.round() * 200 + at.dx.round()) * 4 + 3];
      }

      const on = Offset(100, 100), below = Offset(100, 116), far = Offset(50, 100);
      expect(await alpha(null, on), greaterThan(240));
      expect(await alpha(null, below), 0);
      for (final t in ['flou', 'estompe']) {
        expect(await alpha(t, on), lessThan(200), reason: t);
        expect(await alpha(t, below), greaterThan(4), reason: t);
        expect(await alpha(t, far), greaterThan(240), reason: t); // le reste du trait ne bouge pas
      }
      // il ne sert pas de mur au pot de peinture
      final f = await computeFill([loop(const Offset(150, 150), 60), Stroke(color: 0, width: 40, tool: 'flou', pts: [100, 150, .5, 200, 150, .5])], const Size(300, 300), const Offset(150, 100), 1);
      expect(f!.contains(const Offset(150, 200)), isTrue);
    });
  });

  testWidgets('le carnet couture : les pages, et les tiroirs à côté', (tester) async {
    tester.view
      ..physicalSize = const Size(1400, 1000)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final dir = Directory.systemTemp.createTempSync('bac');
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('plugins.flutter.io/path_provider'), (_) async => dir.path);
    addTearDown(() => dir.deleteSync(recursive: true));
    final store = Store();
    await tester.runAsync(() async {
      await store.load();
      Tex.source = store.imageBytes;
      Bac.it.items.clear();
      await Bac.it.load();
      for (final c in const [Color(0xFF99AA88), Color(0xFFCC8866), Color(0xFF6688AA)]) {
        await Bac.it.add(await photo(300, 400, c));
      }
      // un partage venu d'une autre appli est rangé au retour
      File('${dir.path}/bac_inbox/1_0.img').writeAsBytesSync(await photo(200, 200, const Color(0xFF333333)));
      await Bac.it.sweep();
      expect(Directory('${dir.path}/bac_inbox').listSync(), isEmpty);
      final f = Fabric(name: 'Nappe', size: '50 × 50');
      await store.addImage(encodeImage((await lighten(await photo(60, 60, const Color(0xFFBB6644)), 60)).$1), as: f.img);
      await store.touchFabric(f);
    });
    await tester.pumpWidget(StoreScope(store: store, child: const CarnetApp()));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('Bibliothèque').first);
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.descendant(of: find.byType(Shelf), matching: find.text('Couture')));
    await tester.pump(const Duration(milliseconds: 400));
    // on arrive sur ses pages, sans page à part pour les photos ou les tissus
    expect(find.byType(NextPage), findsNWidgets(2));
    expect(find.byType(PhotoDrawer), findsNothing);
    await tester.tap(find.byType(NextPage).first);
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 400));
    expect(store.nbPages('couture').length, 1);
    final page = 'free:${store.nbPages('couture').single.id}';
    // tiroir Inspirations, à côté de la page
    await tester.tap(find.byTooltip('Inspirations'));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.descendant(of: find.byType(PhotoDrawer), matching: find.byType(BacPic)), findsNWidgets(4));
    expect(find.text('Relier un tableau Pinterest'), findsOneWidget);
    // coller sur la page ouverte
    await tester.tap(find.byType(BacPic).first);
    await tester.pump(const Duration(milliseconds: 400));
    await tester.runAsync(() async {
      await tester.tap(find.text('Coller'));
      await Future<void>.delayed(const Duration(seconds: 1));
    });
    await tester.pump(const Duration(milliseconds: 400));
    expect(store.pageDecos(page).single.type, 'image');
    expect(find.byType(PhotoDrawer), findsOneWidget);
    // tirer une photo jusqu'à la page
    await tester.runAsync(() async {
      final g = await tester.startGesture(tester.getCenter(find.byType(BacPic).last));
      await g.moveBy(const Offset(-60, 0));
      await tester.pump();
      await g.moveTo(const Offset(300, 500));
      await tester.pump();
      await g.up();
      await Future<void>.delayed(const Duration(seconds: 1));
    });
    await tester.pump(const Duration(milliseconds: 400));
    expect(store.pageDecos(page).length, 2);
    // décalquer
    await tester.runAsync(() async {
      await tester.tap(find.text('Décalquer'));
      await Future<void>.delayed(const Duration(seconds: 1));
    });
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(CouturePanel), findsOneWidget);
    expect(store.nbPages('couture').length, 1);
    expect(store.guide(page)!.type, 'image');
    expect(find.text('Rotation'), findsOneWidget);
    // silhouettes : femme et homme, largeur réglable
    await tester.tap(find.byTooltip('Silhouette'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Dos'), findsNWidgets(2));
    await tester.tap(find.text('Dos').first);
    await tester.pump(const Duration(milliseconds: 300));
    expect(store.guide('$page#sil')!.motif, 'dos');
    expect(find.text('Largeur'), findsOneWidget);
    // tissus : le pot de peinture prend le tissu touché, et ses réglages s'ouvrent
    await tester.tap(find.byTooltip('Tissus'));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('Matières'));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('Lin naturel'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(tester.takeException(), isNull, reason: 'réglages du tissu');
    expect((Desk.main!.tool, Desk.main!.fabric), ('pot', 'std-lin'));
    await tester.tap(find.text('Motif'));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('Roses').first);
    await tester.pump(const Duration(milliseconds: 300));
    expect(Cloth.of(Desk.main!.look!.look).pat, 'roses');
    await tester.tap(find.text('Feuilles'));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('Texture'));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('Couches'));
    await tester.pump(const Duration(milliseconds: 300));
    final before = store.activeFabrics.length;
    await tester.tap(find.text('Garder'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(store.activeFabrics.length, before + 1);
    await tester.tap(find.byTooltip('Miroir'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(Desk.main!.mirror, isTrue);
    // le tiroir reste ouvert en quittant le stylet ; la bande montre les pages
    await tester.tap(find.byTooltip('Utiliser'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(FabricDrawer), findsOneWidget);
    expect(find.byType(PageStrip), findsOneWidget);
    await tester.tap(find.byTooltip('Page suivante'));
    await tester.pump(const Duration(milliseconds: 400));
    expect(tester.takeException(), isNull);
    // en portrait : une page à la fois, le tiroir dessous
    tester.view.physicalSize = const Size(800, 1240);
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(FabricDrawer), findsOneWidget);
    await tester.tap(find.byTooltip('Inspirations'));
    await tester.pump(const Duration(milliseconds: 400));
    expect(tester.takeException(), isNull);
    tester.view.physicalSize = const Size(1400, 1000);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
    Bac.it.items.clear();
    Tex.source = null;
    Desk.main!.mirror = false;
  });

  test('un trait gardé immobile se redresse', () {
    double wob(int i) => 1.6 * math.sin(i * 1.9);
    // presque horizontal : d'aplomb
    final (k1, l1) = tidy([for (var i = 0; i <= 40; i++) Offset(50 + i * 5, 100 + i * .2 + wob(i))])!;
    expect(k1, 'line');
    expect(l1.every((o) => (o.dy - l1.first.dy).abs() < .01), isTrue);
    // un rond tremblé
    final (k2, l2) = tidy([for (var i = 0; i <= 60; i++) Offset(200 + (60 + wob(i)) * math.cos(i * math.pi / 30), 200 + (58 + wob(i)) * math.sin(i * math.pi / 30))])!;
    expect(k2, 'oval');
    final r = [for (final o in l2) (o - const Offset(200, 200)).distance];
    expect(r.reduce(math.max) - r.reduce(math.min), lessThan(4));
    // un angle droit : deux droites, et un vrai coin
    final (k3, l3) = tidy([for (var i = 0; i <= 30; i++) Offset(100 + wob(i), 100 + i * 5), for (var i = 1; i <= 30; i++) Offset(100 + i * 5, 250 + wob(i))])!;
    expect(k3, 'curve');
    expect(l3.map((o) => (o - const Offset(100, 250)).distance).reduce(math.min), lessThan(5));
    expect(l3.where((o) => o.dy < 230).every((o) => (o.dx - 100).abs() < 3), isTrue);
    // une courbe d'emmanchure reste une courbe, sans trembler, et garde ses bouts
    final raw = [for (var i = 0; i <= 50; i++) Offset(100 + 120 * math.sin(i * math.pi / 100) + wob(i), 100 + i * 3.0)];
    final (k4, l4) = tidy(raw)!;
    expect(k4, 'curve');
    expect((l4.first - raw.first).distance + (l4.last - raw.last).distance, lessThan(.01));
    final mid = l4.reduce((a, b) => (a.dy - 175).abs() < (b.dy - 175).abs() ? a : b);
    expect((mid.dx - 184.8).abs(), lessThan(4));
    expect(tidy([for (var i = 0; i < 9; i++) Offset(i * 3, 0)]), isNull); // trop court
  });

  testWidgets('un trait reste dans la forme où il commence', (tester) async {
    final store = Store();
    await tester.runAsync(() async {
      await store.load();
      const page = 'free:dedans';
      final ink = store.ink(page);
      final frame = Stroke(color: 0xFF000000, width: 3, tool: 'bille', pts: [
        for (final o in shapePoints('rect', const Offset(100, 100), const Offset(200, 200)).first) ...[o.dx, o.dy, .5],
      ]);
      ink.strokes.add(frame);
      expect(await shapeAt(store, page, const Offset(400, 400)), isNull); // dehors : libre
      final f = (await shapeAt(store, page, const Offset(150, 150)))!;
      expect(identical(await shapeAt(store, page, const Offset(120, 180)), f), isTrue);
      final s = Stroke(color: 0xFFCC0000, width: 6, tool: 'marqueur', pts: [for (var x = 150.0; x <= 300; x += 5) ...[x, 150, .5]], clip: f);
      ink.strokes.add(s);
      Future<Uint8List> look(List<Stroke> l) async {
        final rec = ui.PictureRecorder();
        final c = Canvas(rec);
        for (final s in l) {
          paintStroke(c, s);
        }
        return (await (await rec.endRecording().toImage(600, 400)).toByteData())!.buffer.asUint8List();
      }

      int at(Uint8List p, int x, int y) => p[(y * 600 + x) * 4 + 3];
      var p = await look([s]);
      expect((at(p, 170, 150) > 0, at(p, 240, 150)), (true, 0));
      final core = coreOf(f, 4); // le flou laisse le contour tranquille
      expect((core.contains(const Offset(150, 150)), f.contains(const Offset(102, 150)), core.contains(const Offset(102, 150))), (true, true, false));
      // le reflet et le déplacement emportent la forme
      p = await look([mirrored(s, 300)]);
      expect((at(p, 430, 150) > 0, at(p, 340, 150)), (true, 0));
      final again = InkPage.fromJson(jsonDecode(jsonEncode(ink.toJson())) as Map<String, dynamic>);
      expect(again.strokes.first.clip, isNull);
      expect(listEquals(again.strokes.last.clip!.runs, f.runs), isTrue);
      p = await look([again.strokes.last]);
      expect((at(p, 170, 150) > 0, at(p, 240, 150)), (true, 0));
    });
  });

  testWidgets('le suivi garde les anciennes réponses et calcule seul', (tester) async {
    await tester.runAsync(() async {
      final store = Store();
      await store.load();
      expect([for (final t in store.activeTrackers) t.id], ['mood', 'energy', 'sleep', 'work', 'move', 'create']);
      Tracker t(String id) => store.trackers[id]!;
      expect(t('water').active, isFalse); // gardé dans la liste, avec ses réponses
      expect(t('h:h-kannada').active, isFalse);
      final day = DateTime(2026, 12, 23); // mercredi
      String k(int d) => dayKey(DateTime(2026, 12, d));
      await store.setHabitAnswer(k(21), 'h-kannada', true);
      await store.setTval(k(22), 'h:h-kannada', false);
      expect((store.answer(k(21), t('h:h-kannada')), store.answer(k(22), t('h:h-kannada')), store.answer(k(23), t('h:h-kannada'))), (1, 0, null));
      for (final (d, v) in const [(21, 420), (22, 300), (23, 480), (2, 540)]) {
        await store.setTval(k(d), 'sleep', v);
      }
      var s = TrackStats.of(store, t('sleep'), day, Span.week);
      expect(s.values.take(4), [420, 300, 480, null]);
      expect((s.values.length, s.summary(t('sleep'), Span.week)), (7, '6 h 40 par nuit'));
      s = TrackStats.of(store, t('sleep'), day, Span.month);
      expect((s.values.length, s.values[1], s.values[20]), (31, 540, 420));
      s = TrackStats.of(store, t('sleep'), day, Span.year);
      expect((s.days.length, s.days.last), (365, DateTime(2026, 12, 31)));
      expect((s.months(t('sleep'))[10], s.months(t('sleep'))[11]), (null, 435));
      expect(TrackStats.of(store, t('sleep'), DateTime(2028, 3, 1), Span.year).days.length, 366);
      // pas de travail : c'est une réponse ; ne rien dire n'en est pas une
      expect(store.answer(k(21), t('work')), isNull);
      await store.setTval(k(21), 'work', 0);
      expect(store.answer(k(21), t('work')), 0);
      await store.clearTval(k(21), 'work');
      expect(store.answer(k(21), t('work')), isNull);
      await store.setTval(k(21), 'mood', 5);
      await store.setTval(k(22), 'mood', 2);
      await store.setTval(k(21), 'move', true);
      await store.setTval(k(21), 'period', 2);
      expect(TrackStats.of(store, t('move'), day, Span.week).summary(t('move'), Span.week), '1 jour sur 7');
      expect([for (final o in quickAnswers(store, t('work'))) o.$1], [0, 60, 120, 180, 240]);
      expect([for (final o in quickAnswers(store, t('water'))) o.$1], [0, 2, 4, 6, 8]);
      // chaque sorte de suivi se dessine sur chaque période, et un toucher retrouve le bon jour
      for (final x in store.allTrackers) {
        for (final sp in Span.values) {
          final p = ChartPainter(t: x, stats: TrackStats.of(store, x, day, sp), span: sp, color: trackColor(x, Pal.rose), pal: Pal.rose, goal: store.goalOf(x).toDouble(), day: day);
          final rec = ui.PictureRecorder();
          p.paint(Canvas(rec), Size(532, p.height));
          rec.endRecording();
        }
      }
      ChartPainter p(String id, Span sp) => ChartPainter(t: t(id), stats: TrackStats.of(store, t(id), day, sp), span: sp, color: Colors.black, pal: Pal.rose, goal: 1, day: day);
      expect(p('move', Span.month).dayAt(const Offset(532 / 7 * 1.5, 12), const Size(532, 130)), DateTime(2026, 12, 1)); // un mardi
      expect(p('sleep', Span.week).dayAt(const Offset(520, 50), const Size(532, 118)), DateTime(2026, 12, 27));
      expect(p('mood', Span.year).dayAt(const Offset(30, 11 * 16 + 5), const Size(532, 218)), DateTime(2026, 12, 1));
    });
  });

  test('un volant pend du bon côté et s’étire jusqu’à une jupe', () {
    List<Offset> line(Offset a, Offset b, [double wob = 0]) => [for (var i = 0; i <= 60; i++) Offset.lerp(a, b, i / 60)! + Offset(0, wob * math.sin(i * 1.7))];
    // vers la droite ou vers la gauche, il pend vers le bas
    for (final l in [line(const Offset(200, 100), const Offset(320, 100), 1.5), line(const Offset(320, 100), const Offset(200, 100), 1.5)]) {
      final path = Path()..addPolygon(l, false);
      final h = Hang.of(path, 300 * Hang.side(l), 80)!;
      final a = h.at(0, 1), b = h.at(h.len, 1);
      expect(a.dy, closeTo(400, 8));
      expect(b.dy, closeTo(400, 8));
      expect((a.dx - b.dx).abs(), closeTo(120 + 160, 14)); // évasé de 80 de chaque côté
      // le bas ne suit pas les tremblements du haut
      final hem = [for (var i = 0; i <= 40; i++) h.at(h.len * i / 40, 1).dy];
      expect(hem.reduce(math.max) - hem.reduce(math.min), lessThan(6));
    }
    // autour d'un rond : vers l'extérieur, dans les deux sens
    for (final way in [1, -1]) {
      final l = [for (var i = 0; i <= 60; i++) Offset(300 + 50 * math.cos(way * i * math.pi / 30), 300 + 50 * math.sin(way * i * math.pi / 30))];
      final h = Hang.of(Path()..addPolygon(l, false), 20 * Hang.side(l), 0)!;
      for (var i = 0; i <= 8; i++) {
        expect((h.at(h.len * i / 8, 1) - const Offset(300, 300)).distance, closeTo(70, 4));
      }
    }
    final s = Stroke(color: 0xFFEBC4C4, width: 34, tool: 'volant', drop: -120, flare: 12.5, pts: [1, 2, .5]);
    final j = Stroke.fromJson(jsonDecode(jsonEncode(s.toJson())) as Map<String, dynamic>);
    expect((j.drop, j.flare, mirrored(j, 300).drop), (-120, 12.5, 120));
  });

  test('le contour d’une zone garde sa forme et ses trous', () {
    final p = outlineOf(Fill(color: 0, runs: [
      for (var y = 10; y < 60; y++)
        if (y >= 30 && y < 40) ...[y, 10, 29, y, 40, 59] else ...[y, 10, 59],
    ]));
    expect(p.getBounds(), const Rect.fromLTRB(10, 10, 60, 60));
    expect((p.contains(const Offset(20, 35)), p.contains(const Offset(35, 35)), p.contains(const Offset(35, 50))), (true, false, true));
  });

  testWidgets('plusieurs éléments se déplacent, se raccourcissent et se suppriment ensemble', (tester) async {
    final store = Store();
    await tester.runAsync(() async {
      await store.load();
      const page = 'free:groupe';
      final a = await store.addDeco(Deco(page: page, type: 'frame', x: 150, y: 200, w: 100, h: 80));
      final b = await store.addDeco(Deco(page: page, type: 'image', x: 150, y: 400, w: 60, h: 60));
      final far = await store.addDeco(Deco(page: page, type: 'frame', x: 480, y: 700, w: 100, h: 80));
      final s = Stroke(color: 0xFF000000, width: 2, tool: 'bille', pts: [for (var x = 120.0; x <= 180; x += 5) ...[x, 300, .5]]);
      final f = Fill(color: 0xFFFF0000, runs: [for (var y = 290; y < 310; y++) ...[y, 120, 179]]);
      store.ink(page)
        ..strokes.add(s)
        ..fills.add(f);
      final g = Group.inside(store, page, const [Offset(60, 100), Offset(260, 100), Offset(260, 500), Offset(60, 500)]);
      expect(g.decos, {a.id, b.id});
      expect((g.strokes.length, g.fills.length), (1, 1));
      store.snapshot(page);
      final box = g.box(store)!;
      final h = Haul(store, g, box);
      h.apply(store, 1, 1, const Offset(0, 100));
      expect((a.y, b.y, s.pts[1], store.ink(page).fills.single.box.top, far.y), (300, 500, 400, 390, 700));
      // raccourci de moitié : le cadre s'aplatit, l'image garde ses proportions, tout se rapproche
      h.apply(store, 1, .5, Offset.zero);
      expect((a.w, a.h, b.w, b.h), (100, 40, 30, 30));
      expect(b.y - a.y, closeTo(100, .01));
      expect(g.box(store)!.height, closeTo(box.height / 2, 12));
      expect(store.ink(page).fills.single.box.height, closeTo(10, 1));
      expect(Group.all(store, page).decos.length, 3);
      await store.undo();
      expect(g.alive(store).strokes, isEmpty); // les traits annulés sont d'autres objets : le groupe s'oublie
      expect((store.decos[a.id]!.y, store.ink(page).strokes.single.pts[1]), (200, 300));
    });
  });

  test('repasser sur l’écriture change sa couleur là où l’on passe', () {
    Stroke line() => Stroke(color: 0xFF000000, width: 2, tool: 'bille', pts: [for (var x = 0.0; x <= 100; x += 5) ...[x, 50, .5]]);
    final l = [line()];
    expect(recolor(l, const Offset(50, 50), 12, 0xFFCC0000), 1);
    expect([for (final s in l) s.color], [0xFF000000, 0xFFCC0000, 0xFF000000]);
    expect(l[0].pts[l[0].pts.length - 3], l[1].pts[0]); // aucun trou à la jointure
    expect((l.first.pts.first, l.last.pts[l.last.pts.length - 3]), (0, 100));
    expect(recolor(l, const Offset(50, 50), 12, 0xFFCC0000), 0);
    final w = [line()];
    recolor(w, const Offset(50, 50), 12, 0xFFCC0000, whole: true);
    expect((w.length, w.single.color), (1, 0xFFCC0000));
  });

  testWidgets('les finitions de couture se dessinent et suivent leur trait', (tester) async {
    await tester.runAsync(() async {
      for (final (id, _, w, c) in seams) {
        for (final n in [1, 40]) {
          final s = Stroke(color: c, width: w, tool: id, pts: [for (var i = 0; i < n; i++) ...[60 + i * 3.0, 100, .5]]);
          expect((s.seam, s.wall), (true, false));
          final rec = ui.PictureRecorder();
          final cv = Canvas(rec);
          paintStroke(cv, s);
          paintStroke(cv, mirrored(s, 200));
          final px = (await (await rec.endRecording().toImage(400, 200)).toByteData())!.buffer.asUint8List();
          expect(px.any((v) => v != 0), isTrue, reason: '$id $n');
          if (n == 40 && const {'dentelle', 'volant', 'frange'}.contains(id)) {
            final y = (100 + w * .5).round(), z = (100 - w * .5).round();
            int row(int y, int a, int b) => [for (var x = a; x < b; x++) px[(y * 400 + x) * 4 + 3]].reduce((a, b) => a + b);
            expect((row(y, 60, 180) > 0, row(z, 60, 180)), (true, 0), reason: id);
            expect((row(y, 220, 340) > 0, row(z, 220, 340)), (true, 0), reason: id); // le reflet pend du même côté
          }
        }
      }
    });
  });

  testWidgets('les silhouettes se dessinent', (tester) async {
    await tester.pumpWidget(MaterialApp(home: Wrap(children: [for (final (k, _, _) in silhouettes) CustomPaint(size: const Size(120, 140), painter: SilhouettePainter(k, Pal.automne))])));
    expect(tester.takeException(), isNull);
  });
}
