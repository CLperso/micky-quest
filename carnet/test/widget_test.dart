import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:archive/archive.dart';

import 'package:carnet_micky/art.dart';
import 'package:carnet_micky/stickers.dart';
import 'package:carnet_micky/canvas.dart';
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
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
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
    await tester.tap(find.byTooltip('Autres vues'));
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    await tester.tap(find.text('Suivis').last);
    await tester.pump(const Duration(milliseconds: 300));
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

  testWidgets('l’épaisseur ne dépend pas de la pression, sauf pour le pinceau', (tester) async {
    await tester.runAsync(() async {
      for (final n in nibs) {
        final soft = await pixels(Stroke(color: 0xFF000000, width: n.width, tool: n.id, pts: wave((_) => .5)));
        final hard = await pixels(Stroke(color: 0xFF000000, width: n.width, tool: n.id, pts: wave((i) => i.isEven ? .1 : 1)));
        expect(soft.any((v) => v != 0), isTrue, reason: n.id);
        if (n.pressure == 0) expect(listEquals(soft, hard), isTrue, reason: n.id);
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
}
