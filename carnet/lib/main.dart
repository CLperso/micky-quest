import 'dart:async';
import 'dart:math';
import 'dart:ui' show PlatformDispatcher, PointerDeviceKind;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'atelier.dart';
import 'bac.dart';
import 'canvas.dart';
import 'couture.dart';
import 'index.dart';
import 'ink.dart';
import 'kit.dart';
import 'model.dart';
import 'pages/day.dart';
import 'pages/free.dart';
import 'pages/shelf.dart';
import 'pages/future.dart';
import 'pages/goals.dart';
import 'pages/journal.dart';
import 'pages/suivi.dart';
import 'pages/week.dart' show isoWeek;
import 'store.dart';
import 'style_panel.dart';
import 'sync.dart';
import 'theme.dart';
import 'widgets.dart';

/// Garde les dernières erreurs pour pouvoir les retrouver dans les Réglages.
Future<void> logError(Object e, StackTrace? st) async {
  try {
    final p = await SharedPreferences.getInstance();
    final l = p.getStringList('carnet_errors') ?? [];
    l.insert(0, '${DateTime.now().toIso8601String().substring(0, 16)} — $e\n${(st ?? StackTrace.empty).toString().split('\n').take(8).join('\n')}');
    await p.setStringList('carnet_errors', l.take(12).toList());
  } catch (_) {}
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  FlutterError.onError = (d) {
    FlutterError.presentError(d);
    logError(d.exception, d.stack);
  };
  PlatformDispatcher.instance.onError = (e, st) {
    logError(e, st);
    return true;
  };
  final store = Store();
  await store.load();
  Tex.source = store.imageBytes;
  InkReader.install();
  runApp(StoreScope(store: store, child: const CarnetApp()));
}

class CarnetApp extends StatelessWidget {
  const CarnetApp({super.key});
  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    gCustomPal = Pal.custom(store.settings.customPal);
    final pal = Pal.byId(store.theme);
    gTitleStyle = store.settings.titleStyle;
    return MaterialApp(
      title: 'Carnet Micky',
      debugShowCheckedModeBanner: false,
      // le stylet sert à écrire : il ne fait jamais défiler (le doigt, si)
      scrollBehavior: const MaterialScrollBehavior().copyWith(dragDevices: {PointerDeviceKind.touch, PointerDeviceKind.trackpad, PointerDeviceKind.mouse}),
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(seedColor: pal.acc, brightness: pal.dark ? Brightness.dark : Brightness.light),
        scaffoldBackgroundColor: pal.desk,
        fontFamily: 'Nunito',
      ),
      home: const Shell(),
    );
  }
}

/// Numéro de la version installée (donné à la construction), affiché à côté de « Bibliothèque ».
const appVersion = String.fromEnvironment('VERSION', defaultValue: 'dev');

// onglets de l'agenda
const tCover = 0, tDay = 1, tWeek = 2, tMonth = 3, tFuture = 4, tGoals = 5, tColls = 6, tPages = 7, tTrack = 8, tJournal = 9, tLib = 10;
const tabNames = ['Couverture', 'Jour', 'Semaine', 'Mois', 'Futur', 'Objectifs', 'Collections', 'Pages', 'Suivi', 'Journal', 'Bibliothèque'];

/// Les vues d'un carnet. Elles se choisissent dans l'en-tête : sur le carnet, il n'y a que
/// quatre onglets (Bibliothèque, Journal, Agenda, Suivi).
List<int> viewsFor(String kind) => switch (kind) { 'agenda' => [tDay, tWeek, tMonth, tFuture], 'journal' => [tJournal], 'suivi' => [tTrack], _ => [tPages] };
List<int> moreViewsFor(String kind) => kind == 'agenda' ? [tGoals, tCover] : [tCover];
bool dayTab(int t) => t == tDay || t == tTrack || t == tJournal;

class Shell extends StatefulWidget {
  const Shell({super.key});
  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> with WidgetsBindingObserver {
  final desk = Desk();
  int tab = tCover; // on arrive devant la couverture décorée de l'agenda
  String nbId = 'agenda'; // carnet ouvert
  String shelfSel = 'agenda';
  DateTime day = dateOnly(DateTime.now());
  DateTime monday = mondayOf(DateTime.now());
  DateTime month = DateTime(DateTime.now().year, DateTime.now().month, 1);
  String goalSel = '';
  String collSel = '';
  String freeSel = '';
  int narrowPage = 0;
  bool styleOpen = false;
  Span span = Span.week; // période des graphiques
  bool jrnOpen = false; // journal déverrouillé
  int jrnSpread = 1; // double page regardée, dans la journée
  int _swipeDir = 0;
  Timer? _tick, _syncTick;
  String? _syncMsg;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    Desk.main = desk;
    desk.addListener(() {
      _lockScreen(desk.mode != Mode.use);
      if (mounted) setState(() {});
    });
    _tick = Timer.periodic(const Duration(seconds: 30), (_) {
      _rollDay();
      if (mounted) setState(() {});
    });
    _syncTick = Timer.periodic(const Duration(minutes: 3), (_) {
      if (!PenGuard.idle(15)) return; // jamais pendant qu'on écrit
      _sync();
      _boards();
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => _sync());
    Bac.it.load().then((_) => _boards()); // range ce qui a été partagé vers le carnet
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _tick?.cancel();
    _syncTick?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _rollDay();
      Bac.it.sweep();
      _boards();
    }
    if (state == AppLifecycleState.paused || state == AppLifecycleState.hidden || state == AppLifecycleState.inactive) StoreScope.read(context).flush();
    if (state == AppLifecycleState.paused || state == AppLifecycleState.hidden) {
      if (jrnOpen) setState(() => jrnOpen = false);
    }
    if (state == AppLifecycleState.resumed || state == AppLifecycleState.paused) _sync();
  }

  /// Les nouvelles épingles des tableaux Pinterest reliés à mes carnets.
  void _boards() {
    if (mounted) Bac.it.syncBoards([for (final n in StoreScope.read(context).activeNotebooks) n.board]);
  }

  String _today = dayKey(DateTime.now());

  /// Après minuit (ou au retour dans l'appli le lendemain), on passe au nouveau jour,
  /// sauf si on regardait volontairement un autre jour.
  void _rollDay() {
    final now = DateTime.now();
    final k = dayKey(now);
    if (k == _today || !mounted) return;
    final old = parseDay(_today);
    setState(() {
      if (dayKey(day) == _today) {
        day = dateOnly(now);
        jrnSpread = 1;
      }
      if (dayKey(monday) == dayKey(mondayOf(old))) monday = mondayOf(now);
      if (month.year == old.year && month.month == old.month) month = DateTime(now.year, now.month, 1);
      _today = k;
    });
  }

  Future<void> _sync({bool manual = false}) async {
    final store = StoreScope.read(context);
    if (!Sync.configured(store)) {
      if (manual) setState(() => _syncMsg = 'Synchro pas réglée');
      return;
    }
    final err = await Sync.run(store);
    if (mounted) setState(() => _syncMsg = err);
  }

  String get jrnPrefix => nbId == 'journal' || nbId == 'agenda' || nbId == 'pages' ? 'jrn' : 'jrn.$nbId';

  /// Ouvrir un carnet de la bibliothèque.
  void _openNb(String id) {
    final store = StoreScope.read(context);
    final n = store.notebooks[id];
    if (n == null) return;
    setState(() {
      nbId = id;
      shelfSel = id;
      store.themeOverride = n.theme;
      jrnOpen = false;
      jrnSpread = 1;
      desk.select('');
      desk.clearSel(notify: false);
      tab = switch (n.kind) { 'agenda' => tDay, 'journal' => tJournal, 'suivi' => tTrack, _ => tPages };
      desk.panel = '';
      if (n.kind == 'agenda' || n.kind == 'suivi') day = dateOnly(DateTime.now());
      narrowPage = 0;
    });
  }

  // ---------- carnet de création ----------
  bool get _atelier => StoreScope.read(context).notebooks[nbId]?.kind == 'atelier';

  /// Ouvre une page libre du carnet, dans le mode voulu.
  void _openPage(String id, Mode m, {String panel = ''}) {
    desk.setMode(m);
    desk.focus('free:$id');
    desk.open(panel);
    setState(() {
      tab = tPages;
      freeSel = id;
      narrowPage = 1;
    });
  }

  /// La page où poser une photo : celle qu'on regarde, ou une neuve s'il n'y en a pas.
  Future<String> _target() async {
    final store = StoreScope.read(context);
    final p = desk.focusPage.split(':');
    if (p[0] == 'free' && p.length > 1 && store.freePages[p[1]]?.nb == nbId && !store.freePages[p[1]]!.del) return desk.focusPage;
    return 'free:${(await store.addFreePage(paper: 'plain', nb: nbId)).id}';
  }

  /// Montre la page [key] (sans changer de double page si elle est déjà ouverte).
  void _show(String key, Mode m, String panel) {
    _openPage(key.split(':')[1], m, panel: panel);
    desk.focus(key);
  }

  /// Une photo en transparence sous la page ouverte, stylet prêt.
  Future<void> _trace(BacItem i) async {
    final page = await _target();
    if (!mounted) return;
    await traceOn(StoreScope.read(context), page, i);
    if (mounted) _show(page, Mode.pen, 'calques');
  }

  /// Une photo collée sur la page ouverte, ou là où on l'a lâchée.
  Future<void> _paste(BacItem i, {(String, Offset)? at}) async {
    final store = StoreScope.read(context);
    final page = at?.$1 ?? await _target();
    if (!page.startsWith('free:')) return;
    final w = i.ratio >= 1 ? 280.0 : 280 * i.ratio;
    final d = await store.addDeco(Deco(page: page, type: 'image', x: at?.$2.dx ?? pageW / 2, y: at?.$2.dy ?? pageH * .4, w: w, h: w / i.ratio, style: {'img': await keepImage(store, i), 'shape': 'plain'}));
    if (!mounted) return;
    _show(page, Mode.deco, 'photos');
    desk.select(d.id);
  }

  Future<void> _addPage() async {
    final p = await StoreScope.read(context).addFreePage(paper: 'plain', nb: nbId);
    if (!mounted) return;
    desk.focus('free:${p.id}');
    setState(() => freeSel = p.id);
  }

  /// Carnet de création : tourner les pages. Après la dernière, une place pour la suivante.
  int _leaf(Store store) {
    final l = store.nbPages(nbId);
    return freeSel == '+' ? l.length : max(0, l.indexWhere((p) => p.id == freeSel));
  }

  void _turn(int dir) {
    final store = StoreScope.read(context);
    final l = store.nbPages(nbId);
    final step = MediaQuery.sizeOf(context).width < 900 ? 1 : 2;
    final at = _leaf(store) ~/ step * step + dir * step;
    if (at < 0 || at > l.length) return;
    setState(() {
      _swipeDir = dir;
      freeSel = at < l.length ? l[at].id : '+';
    });
    desk.focus(at < l.length ? 'free:$freeSel' : 'plus:L');
  }

  /// Décliner le dessin ouvert.
  Future<void> _decline() async {
    final store = StoreScope.read(context);
    final page = desk.focusPage;
    final p = store.freePages[page.startsWith('free:') ? page.split(':')[1] : ''];
    if (p == null) return;
    final n = await declineSheet(context, p, page);
    if (n != null && mounted) {
      final keep = desk.panel;
      _openPage(n.id, Mode.pen, panel: keep);
    }
  }

  /// Régler le style d'un carnet sans quitter la bibliothèque.
  void _styleNb(String id) {
    setState(() => shelfSel = id); // la bibliothèque prend sa palette : on voit le résultat
    showNotebookStyle(context, id, onCover: () => _openCover(id), onDeleted: () => setState(() {
          shelfSel = 'agenda';
          if (nbId == id) nbId = 'agenda';
        }));
  }

  /// Voir (et décorer) la couverture d'un carnet.
  void _openCover(String id) {
    setState(() {
      nbId = id;
      shelfSel = id;
    });
    _setTab(tCover);
  }

  /// Aller à une page d'après sa clé (marque-pages).
  void goToPage(String key) {
    final store0 = StoreScope.read(context);
    final p = key.split(':');
    if (p.length < 2) return;
    setState(() {
      switch (p[0]) {
        case 'day':
        case 'track':
          nbId = p[0] == 'day' ? 'agenda' : 'suivi';
          day = parseDay(p[1]);
          tab = p[0] == 'day' ? tDay : tTrack;
          narrowPage = key.endsWith(':R') ? 1 : 0;
        case 'suivi':
          nbId = 'suivi';
          tab = tTrack;
          narrowPage = p[1] == 'R' ? 1 : 0;
        case 'week':
          nbId = 'agenda';
          day = parseDay(p[1]);
          tab = tWeek;
        case 'month':
          nbId = 'agenda';
          day = parseDay('${p[1]}-01');
          tab = tMonth;
        case 'bac':
        case 'fab':
          final n = store0.activeNotebooks.where((n) => n.kind == 'atelier').firstOrNull;
          if (n != null) {
            nbId = n.id;
            tab = tPages;
            desk.panel = p[0] == 'bac' ? 'photos' : 'tissus';
          }
        case 'free':
          nbId = store0.freePages[p[1]]?.nb ?? 'pages';
          tab = tPages;
          freeSel = p[1];
          narrowPage = 1;
          if (_atelier) desk.focusPage = key;
        default:
          if (p[0].startsWith('jrn')) {
            nbId = p[0] == 'jrn' ? 'journal' : p[0].substring(4);
            day = parseDay(p[1]);
            tab = tJournal;
            jrnSpread = p.length == 4 ? int.tryParse(p[2]) ?? 1 : 1;
            narrowPage = key.endsWith(':R') ? 1 : 0;
          }
      }
    });
  }

  void openDay(String k) => setState(() {
        tab = tDay;
        day = parseDay(k);
        narrowPage = 0;
      });

  void _setTab(int i) => setState(() {
        if (i != tJournal) jrnOpen = false;
        if (i == tLib && desk.mode != Mode.use) desk.setMode(Mode.use);
        if (i == tLib) desk.panel = '';
        tab = i;
        narrowPage = 0;
        desk.select('');
        desk.clearSel(notify: false);
      });

  (String, Widget, String, Widget?, String, String) _spread(Store store) {
    switch (tab) {
      case tLib:
        return ('lib:L', Shelf(onOpen: _openNb, onStyle: _styleNb), '', null, 'Carnets', '');
      case tCover:
        // toucher la couverture ouvre le carnet
        return (coverKey(nbId), GestureDetector(behavior: HitTestBehavior.opaque, onTap: () => _openNb(nbId), child: coverPage(nbId)), '', null, 'Couverture', '');
      case tWeek:
        final k = dayKey(monday);
        // des pages blanches : on y pose le modèle qu'on veut
        return ('week:$k:L', const SizedBox.expand(), 'week:$k:R', const SizedBox.expand(), 'Gauche', 'Droite');
      case tMonth:
        final m = monthKey(month);
        return ('month:$m:L', const SizedBox.expand(), 'month:$m:R', const SizedBox.expand(), 'Gauche', 'Droite');
      case tFuture:
        return ('future:L', const FuturePage(fromOffset: 1, count: 3), 'future:R', const FuturePage(fromOffset: 4, count: 3, withSomeday: true), '3 mois', 'Plus loin');
      case tGoals:
        final sel = goalSel.isNotEmpty ? goalSel : (store.activeGoals.isEmpty ? '' : store.activeGoals.first.id);
        return (
          'goals:L',
          GoalsIndex(
              selected: sel,
              onSelect: (id) => setState(() {
                    goalSel = id;
                    narrowPage = 1;
                  })),
          'goal:$sel',
          GoalDetail(goalId: sel),
          'Objectifs',
          'Détail'
        );
      case tColls:
        final sel = collSel.isNotEmpty ? collSel : (store.activeColls.isEmpty ? '' : store.activeColls.first.id);
        return (
          'colls:L',
          CollIndex(
              selected: sel,
              onSelect: (id) => setState(() {
                    collSel = id;
                    narrowPage = 1;
                  })),
          'coll:$sel',
          CollPage(collId: sel),
          'Index',
          'Collection'
        );
      case tPages when store.notebooks[nbId]?.kind == 'atelier':
        // de vraies pages côte à côte : tout le carnet est pour le dessin
        final l = store.nbPages(nbId);
        final at = _leaf(store);
        (String, Widget) leaf(int i, String side) => i < l.length ? ('free:${l[i].id}', FreePageView(id: l[i].id)) : ('plus:$side', const SizedBox());
        if (MediaQuery.sizeOf(context).width < 900) {
          final (k, w) = leaf(at, 'L');
          return (k, w, '', null, 'Page', '');
        }
        final (a, wa) = leaf(at ~/ 2 * 2, 'L');
        final (b, wb) = leaf(at ~/ 2 * 2 + 1, 'R');
        return (a, wa, b, wb, 'Gauche', 'Droite');
      case tPages:
        final free = store.nbPages(nbId);
        final sel = free.any((p) => p.id == freeSel) ? freeSel : (free.isEmpty ? '' : free.first.id);
        return (
          'pages:L',
          FreeIndex(
              nb: nbId,
              selected: sel,
              onSelect: (id) => setState(() {
                    freeSel = id;
                    narrowPage = 1;
                  })),
          'free:$sel',
          FreePageView(id: sel),
          'Index',
          'Page'
        );
      case tTrack:
        final k = dayKey(day);
        // les décorations restent d'un jour à l'autre ; les réponses, elles, changent
        return (
          'suivi:L',
          Larger(child: DayQuestions(key: ValueKey('dq$k'), day: k)),
          'suivi:R',
          Larger(child: TrackCharts(day: day, span: span, onSpan: (s) => setState(() => span = s), onDay: (d) => setState(() => day = dateOnly(d)))),
          'Ma journée',
          'Graphiques'
        );
      case tJournal:
        final k = dayKey(day);
        final jp = jrnPrefix;
        // les doubles pages ajoutées sont entièrement libres
        final extra = jrnSpread > 1;
        return (
          journalKey(jp, k, jrnSpread, 'L'),
          extra ? const SizedBox.expand() : JournalPage(day: k, left: true),
          journalKey(jp, k, jrnSpread, 'R'),
          extra ? const SizedBox.expand() : JournalPage(day: k, left: false),
          'Gauche',
          'Droite'
        );
      default:
        final k = dayKey(day);
        return ('day:$k:L', DayFreeL(day: k), 'day:$k:R', DayFreeR(day: k), 'Matin', 'Soir');
    }
  }

  /// Une ligne écrite à la main devient une vraie ligne du carnet.
  Future<void> _inkTo(String page, List<String> lines) async {
    final store = StoreScope.read(context);
    final parts = page.split(':');
    for (final l in lines) {
      switch (parts.first) {
        case 'day':
          if (parts.last == 'R') {
            final log = store.log(parts[1]);
            log.journal = log.journal.isEmpty ? l : '${log.journal}\n$l';
            await store.touchLog(log);
          } else {
            await store.addEntry(l, when: parts[1]);
          }
          break;
        case 'month':
          await store.addEntry(l, when: parts[1]);
          break;
        case 'coll':
          await store.addEntry(l, coll: parts[1]);
          break;
        case 'goal':
          await store.addEntry(l, when: 'someday', goal: parts[1]);
          break;
        case 'jrn':
          final js = store.dayJournal(parts[1]).where((j) => j.kind == 'libre').toList();
          if (js.isEmpty) {
            await store.addJournal(parts[1], moment: DateTime.now().hour < 14 ? 'matin' : 'soir', text: l);
          } else {
            js.first.text = js.first.text.isEmpty ? l : '${js.first.text}\n$l';
            await store.touchJournal(js.first);
          }
          break;
        case 'track':
        case 'flowers':
          break;
        default:
          await store.addEntry(l, when: 'someday');
      }
    }
  }

  Future<void> _recognize() async {
    final store = StoreScope.read(context);
    final page = desk.focusPage;
    final lines = await recognizeInk(store, desk, page);
    if (!mounted) return;
    if (lines == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Reconnaissance indisponible pour l’instant (modèle à télécharger, connexion ?)')));
      return;
    }
    if (lines.isEmpty) return;
    await _inkTo(page, lines);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('${lines.length} ligne${lines.length > 1 ? 's' : ''} ajoutée${lines.length > 1 ? 's' : ''}')));
    }
  }

  bool _locked = false;

  /// En mode dessin ou déco : plein écran « collant » — les barres système se cachent, et un geste
  /// sur le bord ne fait d'abord que les montrer (il faut un 2e geste pour quitter).
  void _lockScreen(bool on) {
    if (on == _locked) return;
    _locked = on;
    if (kIsWeb) return;
    SystemChrome.setEnabledSystemUIMode(on ? SystemUiMode.immersiveSticky : SystemUiMode.edgeToEdge);
  }

  void _deleteSelected() {
    if (desk.mode != Mode.deco || desk.selected.isEmpty) return;
    final store = StoreScope.read(context);
    final d = store.decos[desk.selected];
    desk.select('');
    if (d != null) store.removeDeco(d);
  }

  /// Dans un journal, on saute les jours passés restés vides.
  DateTime _journalStep(int dir) {
    final today = dateOnly(DateTime.now());
    if (dir > 0 ? !day.isBefore(today) : day.isAfter(today)) return DateTime(day.year, day.month, day.day + dir);
    final days = [for (final k in StoreScope.read(context).writtenDays(jrnPrefix)) parseDay(k), today]..sort();
    return dir > 0 ? days.firstWhere((d) => d.isAfter(day), orElse: () => today) : days.lastWhere((d) => d.isBefore(day), orElse: () => day);
  }

  /// Coller un modèle sur une page de l'agenda.
  Future<void> _putModel(String page) async {
    final store = StoreScope.read(context);
    final m = await pickModel(context, title: 'Coller un modèle', cat: 'agenda', image: true);
    if (m == null || m.$2.isEmpty || !mounted) return;
    desk.focus(page);
    await applyModel(store, page, m.$2);
  }

  void _nav(int dir) => tab == tPages ? _turn(dir) : setState(() {
        _swipeDir = dir;
        if (tab == tJournal) {
          // d'abord les doubles pages du jour, puis le jour d'à côté
          final store = StoreScope.read(context);
          if (dir > 0 ? jrnSpread < store.journalSpreads(jrnPrefix, dayKey(day)) : jrnSpread > 1) {
            jrnSpread += dir;
          } else {
            final d = _journalStep(dir);
            if (dayKey(d) != dayKey(day)) {
              day = d;
              jrnSpread = dir > 0 ? 1 : store.journalSpreads(jrnPrefix, dayKey(d));
            }
          }
          narrowPage = dir > 0 ? 0 : 1;
        } else if (dayTab(tab)) {
          day = day.add(Duration(days: dir));
        }
        if (tab == tWeek) monday = monday.add(Duration(days: 7 * dir));
        if (tab == tMonth) month = DateTime(month.year, month.month + dir, 1);
      });

  void _home() => setState(() {
        jrnSpread = 1;
        day = dateOnly(DateTime.now());
        monday = mondayOf(DateTime.now());
        month = DateTime(DateTime.now().year, DateTime.now().month, 1);
      });

  String _navLabel() {
    if (dayTab(tab)) {
      final t = dateOnly(DateTime.now());
      final diff = day.difference(t).inDays;
      if (diff == 0) return 'Aujourd’hui';
      if (diff == -1) return 'Hier';
      if (diff == 1) return 'Demain';
      return '${dayNames[day.weekday - 1]} ${day.day} ${monthNames[day.month - 1]}';
    }
    if (tab == tWeek) return 'Sem. ${isoWeek(monday)}';
    return niceMonth(monthKey(month));
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    store.themeOverride = store.notebooks[tab == tLib ? shelfSel : nbId]?.theme ?? '';
    final pal = Pal.byId(store.theme);
    final (lk, lw, rk, rw, ln, rn) = _spread(store);
    // la page active : celle qu'on a touchée ou vers laquelle on a glissé, parmi celles affichées
    // (une page libre peut avoir plusieurs feuilles : free:<id>, free:<id>:2…)
    final atelier = tab == tPages && _atelier;
    if (atelier) {
      bool on(String k) => desk.focusPage == k || k.startsWith('free:') && desk.focusPage.startsWith('$k:');
      if (!on(lk) && !(rk.isNotEmpty && on(rk))) desk.focusPage = rk == 'free:$freeSel' ? rk : lk;
      if (desk.focusPage.startsWith('free:')) freeSel = desk.focusPage.split(':')[1]; // la page touchée devient la page courante
    }
    final onLeft = desk.focusPage == lk;
    final onRight = rk.isNotEmpty && (desk.focusPage == rk || (tab == tPages && rk != 'free:' && desk.focusPage.startsWith('$rk:')));
    final single = rw != null && MediaQuery.sizeOf(context).width < 900; // une seule page à l'écran
    if (atelier) {
      // déjà réglé
    } else if (single ? !(narrowPage == 0 ? onLeft : onRight) : !(onLeft || onRight)) {
      final right = single ? narrowPage == 1 : tab == tPages && store.freePages[rk.substring(5)] != null;
      desk.focusPage = right ? rk : lk;
    }
    final android = !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

    Widget modeBtn(String tip, IconData icon, bool on, VoidCallback? f) => Tooltip(
          message: tip,
          child: InkWell(
            borderRadius: BorderRadius.circular(999),
            onTap: f,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 140),
              width: 42,
              height: 38,
              decoration: BoxDecoration(color: on ? pal.acc : Colors.transparent, borderRadius: BorderRadius.circular(999)),
              child: Icon(icon, size: 20, color: on ? Colors.white : (f == null ? pal.line : pal.ink)),
            ),
          ),
        );

    final kind = store.notebooks[nbId]?.kind ?? 'agenda';
    final views = viewsFor(kind), more = moreViewsFor(kind);

    /// Le nom d'une vue, dans le menu.
    PopupMenuItem<int> viewItem(int t) => PopupMenuItem(value: t, child: Text(tabNames[t], style: body(14, t == tab ? pal.acc : pal.ink, w: FontWeight.w800)));

    /// Jour, Semaine, Mois, Futur : toujours visibles, dans l'en-tête ou juste dessous si la place manque.
    List<Widget> viewPills() => [
            for (final t in views)
              InkWell(
                borderRadius: BorderRadius.circular(999),
                onTap: () => _setTab(t),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                  decoration: BoxDecoration(color: t == tab ? pal.tint : Colors.transparent, borderRadius: BorderRadius.circular(999)),
                  child: Text(tabNames[t], style: body(13, t == tab ? pal.ink : pal.soft, w: FontWeight.w800)),
                ),
              ),
            if (tab == tDay || tab == tWeek || tab == tMonth)
              Builder(builder: (ctx) {
                final pill = Container(
                  margin: const EdgeInsets.only(left: 8),
                  padding: const EdgeInsets.fromLTRB(8, 6, 12, 6),
                  decoration: BoxDecoration(color: pal.card, borderRadius: BorderRadius.circular(999), border: Border.all(color: pal.line)),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [Icon(Icons.add_rounded, size: 17, color: pal.acc), Text(' modèle', style: body(13, pal.ink, w: FontWeight.w800))]),
                );
                if (MediaQuery.sizeOf(ctx).width < 900) return InkWell(borderRadius: BorderRadius.circular(999), onTap: () => _putModel(narrowPage == 0 ? lk : rk), child: pill);
                return PopupMenuButton<String>(
                  tooltip: 'Coller un modèle',
                  color: pal.card,
                  onSelected: _putModel,
                  itemBuilder: (_) => [
                    PopupMenuItem(value: lk, child: Text('Sur la page de gauche', style: body(14, pal.ink))),
                    PopupMenuItem(value: rk, child: Text('Sur la page de droite', style: body(14, pal.ink))),
                  ],
                  child: pill,
                );
              }),
        ];

    Widget viewPicker(bool wide) => Row(mainAxisSize: MainAxisSize.min, children: [
          if (wide && views.length > 1) ...viewPills(),
          PopupMenuButton<int>(
            tooltip: 'Autres vues',
            color: pal.card,
            icon: Icon(views.length > 1 ? Icons.more_horiz_rounded : Icons.expand_more_rounded, color: more.contains(tab) ? pal.acc : pal.soft),
            onSelected: _setTab,
            itemBuilder: (_) => [for (final t in [if (views.length == 1) ...views, ...more]) viewItem(t)],
          ),
        ]);

    final header = SizedBox(
      height: 50,
      child: LayoutBuilder(builder: (context, hb) => Row(children: [
        const SizedBox(width: 14),
        // le titre et les vues prennent la place libre, les outils restent à droite
        Expanded(child: Row(children: [
        if (dayTab(tab) || tab == tWeek || tab == tMonth) ...[
          IconButton(onPressed: () => _nav(-1), icon: Icon(Icons.chevron_left_rounded, color: pal.ink)),
          if (tab == tMonth)
            PopupMenuButton<int>(
              tooltip: 'Choisir un mois',
              color: pal.card,
              onSelected: (m) => setState(() => month = DateTime(month.year, m, 1)),
              itemBuilder: (_) => [for (var m = 1; m <= 12; m++) PopupMenuItem(value: m, height: 38, child: Text(monthNames[m - 1], style: body(14, m == month.month ? pal.acc : pal.ink)))],
              child: Text(_navLabel(), style: titleFont(22, pal.ink)),
            )
          else
            Flexible(child: GestureDetector(onTap: _home, child: Text(_navLabel(), maxLines: 1, overflow: TextOverflow.ellipsis, style: titleFont(22, pal.ink)))),
          IconButton(onPressed: () => _nav(1), icon: Icon(Icons.chevron_right_rounded, color: pal.ink)),
        ] else if (atelier) ...[
          Flexible(child: Text(store.notebooks[nbId]!.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: titleFont(22, pal.ink))),
          IconButton(tooltip: 'Page précédente', visualDensity: VisualDensity.compact, onPressed: () => _turn(-1), icon: Icon(Icons.chevron_left_rounded, color: pal.ink)),
          IconButton(tooltip: 'Page suivante', visualDensity: VisualDensity.compact, onPressed: () => _turn(1), icon: Icon(Icons.chevron_right_rounded, color: pal.ink)),
          for (final (k, i, t) in const [('photos', Icons.photo_library_outlined, 'Inspirations'), ('tissus', Icons.texture_rounded, 'Tissus')])
            Tooltip(
              message: t,
              child: InkWell(
                borderRadius: BorderRadius.circular(999),
                onTap: () => setState(() {
                  styleOpen = false;
                  desk.togglePanel(k);
                }),
                child: Container(
                  margin: const EdgeInsets.only(left: 4),
                  padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
                  decoration: BoxDecoration(color: desk.panel == k ? pal.tint : pal.card, borderRadius: BorderRadius.circular(999), border: Border.all(color: desk.panel == k ? pal.acc : pal.line)),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(i, size: 19, color: pal.ink),
                    if (hb.maxWidth >= 1000) Text(' $t', style: body(13, pal.ink, w: FontWeight.w800)),
                  ]),
                ),
              ),
            ),
        ] else
          Flexible(child: Text(tab == tPages || tab == tCover ? (store.notebooks[nbId]?.title ?? tabNames[tab]) : tabNames[tab], maxLines: 1, overflow: TextOverflow.ellipsis, style: titleFont(22, pal.ink))),
        if (tab == tLib) Padding(padding: const EdgeInsets.only(left: 10, top: 6), child: Text('version $appVersion', style: body(11, pal.soft, w: FontWeight.w700))),
        if (tab != tLib) viewPicker(hb.maxWidth >= 1160),
        ])),
        if (store.timerStart != 0)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: ActionChip(
              avatar: const Icon(Icons.timer_outlined, size: 18),
              label: Text('${store.timerMinutes} min'),
              onPressed: () async {
                final m = await store.stopTimer();
                if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$m min ajoutées au temps pro')));
              },
            ),
          ),
        Container(
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(color: pal.card, borderRadius: BorderRadius.circular(999), boxShadow: const [BoxShadow(color: Color(0x14000000), blurRadius: 8, offset: Offset(0, 2))]),
          child: Row(children: [
            modeBtn('Utiliser', Icons.touch_app_outlined, desk.mode == Mode.use, () => desk.setMode(Mode.use)),
            if (desk.mode == Mode.use) modeBtn('Gomme à texte : frotte les mots à effacer', Icons.cleaning_services_outlined, desk.textEraser, desk.toggleTextEraser),
            modeBtn('Écrire et dessiner', Icons.edit_outlined, desk.mode == Mode.pen, () => desk.setMode(Mode.pen)),
            modeBtn('Décorer', Icons.auto_awesome_outlined, desk.mode == Mode.deco, () => desk.setMode(Mode.deco)),
            modeBtn('Annuler', Icons.undo_rounded, false, store.canUndo ? () => store.undo() : null),
          ]),
        ),
        const SizedBox(width: 6),
        IconButton(
          tooltip: 'Mon style',
          onPressed: () => setState(() {
            styleOpen = !styleOpen;
            desk.panel = '';
          }),
          icon: Icon(Icons.palette_outlined, color: styleOpen ? pal.acc : pal.soft),
        ),
        IconButton(
          tooltip: _syncMsg ?? (store.settings.lastSync == 0 ? 'Synchroniser' : 'Synchronisé'),
          onPressed: () => _sync(manual: true),
          icon: Icon(_syncMsg == null ? Icons.cloud_done_outlined : Icons.cloud_off_outlined, color: _syncMsg == null ? pal.soft : pal.acc),
        ),
        IconButton(tooltip: 'Réglages', onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const SettingsScreen())), icon: Icon(Icons.tune_rounded, color: pal.soft)),
        const SizedBox(width: 6),
      ])),
    );

    return DeskScope(
      desk: desk,
      child: CallbackShortcuts(
        bindings: {
          const SingleActivator(LogicalKeyboardKey.keyK, control: true): () => quickCapture(context),
          const SingleActivator(LogicalKeyboardKey.space, control: true): () => quickCapture(context),
          if (desk.mode == Mode.deco && desk.selected.isNotEmpty) ...{
            const SingleActivator(LogicalKeyboardKey.delete): _deleteSelected,
            const SingleActivator(LogicalKeyboardKey.backspace): _deleteSelected,
          },
        },
        child: Focus(
          autofocus: true,
          child: PopScope(
            // le bouton retour ne fait pas quitter le carnet : en mode dessin il ne fait rien,
            // sinon il revient d'abord au mode normal
            canPop: false,
            onPopInvokedWithResult: (didPop, _) {
              if (didPop) return;
              if (desk.mode == Mode.pen) {
                ScaffoldMessenger.of(context).hideCurrentSnackBar();
                ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                  duration: Duration(seconds: 2),
                  content: Text('Mode dessin verrouillé : touche ✋ pour en sortir.'),
                ));
              } else if (desk.mode == Mode.deco) {
                desk.setMode(Mode.use);
              } else {
                SystemNavigator.pop();
              }
            },
            child: Scaffold(
            backgroundColor: pal.desk,
            floatingActionButton: desk.mode == Mode.use && !styleOpen && !atelier && tab != tTrack
                ? FloatingActionButton(
                    tooltip: 'Noter vite (Ctrl + K)',
                    backgroundColor: pal.acc,
                    foregroundColor: Colors.white,
                    onPressed: () => quickCapture(context),
                    child: const Icon(Icons.edit_note_rounded),
                  )
                : null,
            body: SafeArea(
              child: Column(children: [
                header,
                if (tab != tLib && views.length > 1 && MediaQuery.sizeOf(context).width < 1160)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: FittedBox(fit: BoxFit.scaleDown, child: Row(mainAxisSize: MainAxisSize.min, children: viewPills())),
                  ),
                Expanded(
                  child: LayoutBuilder(builder: (context, box) {
                    final wide = box.maxWidth >= 900;
                    final drawer = atelier && desk.panel.isNotEmpty && (desk.mode == Mode.pen || Desk.drawer(desk.panel));
                    final side = drawer ? CouturePanel(nb: nbId, onTrace: _trace, onPaste: _paste) : desk.mode == Mode.deco
                        ? const Atelier()
                        : styleOpen
                            ? StylePanel(onClose: () => setState(() => styleOpen = false))
                            : null;
                    const sideW = 340.0;
                    final locked = tab == tJournal && !jrnOpen;
                    Widget leaf(String k, Widget w, int half) {
                      if (k.startsWith('plus:')) return NextPage(half: half, onAdd: _addPage);
                      final sheet = PageSheet(pageKey: k, flat: true, half: half, onInkLines: (l) => _inkTo(k, l), child: w);
                      final id = k.substring(5);
                      return (store.freePages[id]?.sheets ?? 1) > 1 ? FreeSheets(id: id, first: sheet) : sheet;
                    }

                    final Widget planner0 = _Planner(
                      wide: wide,
                      cover: locked ? JournalLock(onUnlock: () => setState(() => jrnOpen = true)) : null,
                      pageId: '$lk|$rk',
                      swipeDir: _swipeDir,
                      onSwipe: (dayTab(tab) || atelier) && desk.mode == Mode.use && !locked ? (d) {
                        if (!ZoomBox.busy) _nav(d); // un zoom à deux doigts ne tourne pas la page
                      } : null,
                      strip: atelier
                          ? (desk.mode == Mode.pen
                              ? null // en dessinant, toute la hauteur est pour la page
                              : PageStrip(
                                  nb: nbId,
                                  open: [for (final k in [lk, rk]) if (k.startsWith('free:')) k.substring(5)],
                                  onAdd: _addPage,
                                  onOpen: (id) {
                                    desk.focus('free:$id');
                                    setState(() => freeSel = id);
                                  },
                                ))
                          : dayTab(tab) && !locked
                          ? DayStrip(
                              day: day,
                              pagePrefix: tab == tJournal ? jrnPrefix : (tab == tTrack ? 'suivi' : 'day'),
                              onPick: (d) => setState(() {
                                _swipeDir = d.isAfter(day) ? 1 : -1;
                                day = d;
                                jrnSpread = 1;
                              }),
                              spread: jrnSpread,
                              onSpread: (n) => setState(() {
                                _swipeDir = n > jrnSpread ? 1 : -1;
                                jrnSpread = n;
                                narrowPage = 0;
                              }),
                              onIndex: () => showIndex(context, onOpenDay: openDay, onOpenPage: (id) => setState(() {
                                    tab = tPages;
                                    freeSel = id;
                                    narrowPage = 1;
                                  }), onOpenKey: goToPage),
                            )
                          : null,
                      book: tab == tLib ? '' : nbId,
                      onLibrary: () => _setTab(tLib),
                      onBook: _openNb,
                      left: atelier ? leaf(lk, lw, wide ? -1 : 0) : PageSheet(pageKey: lk, flat: true, half: wide && rw != null ? -1 : 0, bare: tab == tCover, paperOverride: tab == tCover ? (coverStyles[store.settings.coverStyle] ?? pal.cover) : null, onInkLines: (l) => _inkTo(lk, l), child: lw),
                      right: rw == null
                          ? null
                          : atelier
                              ? leaf(rk, rw, 1)
                          : (tab == tPages && store.freePages[rk.substring(5)] != null)
                              ? FreeSheets(id: rk.substring(5), first: PageSheet(pageKey: rk, flat: true, half: wide ? 1 : 0, onInkLines: (l) => _inkTo(rk, l), child: rw))
                              : PageSheet(pageKey: rk, flat: true, half: wide ? 1 : 0, onInkLines: (l) => _inkTo(rk, l), child: rw),
                      leftName: ln,
                      rightName: rn,
                      narrowPage: narrowPage,
                      onNarrow: (i) => setState(() {
                        narrowPage = i;
                        desk.focus(i == 0 ? lk : rk);
                      }),
                      penBar: desk.mode == Mode.pen ? PenBar(onRecognize: android ? _recognize : null, atelier: atelier, onVariant: desk.focusPage.startsWith('free:') ? _decline : null) : null,
                      zoom: desk.mode != Mode.deco && tab != tLib,
                    );
                    // gomme à texte : on frotte n'importe où sur la page (bouton gomme, ou bouton du S Pen appuyé)
                    final planner = Listener(
                      behavior: HitTestBehavior.translucent,
                      onPointerDown: (e) {
                        if (desk.mode == Mode.use) TextScrub.down(e, desk.textEraser);
                      },
                      onPointerMove: TextScrub.move,
                      onPointerUp: (_) => TextScrub.up(),
                      onPointerCancel: (_) => TextScrub.up(),
                      child: AbsorbPointer(absorbing: desk.textEraser && desk.mode == Mode.use, child: planner0),
                    );
                    if (wide) {
                      return Row(children: [
                        Expanded(child: planner),
                        if (side != null) Padding(padding: const EdgeInsets.fromLTRB(0, 6, 12, 12), child: SizedBox(width: sideW, child: side)),
                      ]);
                    }
                    return Column(children: [
                      Expanded(child: planner),
                      if (side != null) SizedBox(height: drawer ? 380 : 320, child: side),
                    ]);
                  }),
                ),
              ]),
            ),
          ),
          ),
        ),
      ),
    );
  }
}

/// Le carnet ouvert : la couverture autour, trois onglets, deux pages côte à côte.
class _Planner extends StatelessWidget {
  final bool wide;
  final Widget? cover; // remplace les pages (cadenas du journal)
  final Widget? strip; // bande des pages en bas
  final String pageId;
  final int swipeDir;
  final ValueChanged<int>? onSwipe;
  final String book; // carnet ouvert (vide = bibliothèque)
  final VoidCallback onLibrary;
  final ValueChanged<String> onBook;
  final Widget left;
  final Widget? right;
  final String leftName, rightName;
  final int narrowPage;
  final ValueChanged<int> onNarrow;
  final Widget? penBar;
  final bool zoom;
  const _Planner(
      {required this.wide,
      this.cover,
      this.strip,
      this.pageId = '',
      this.swipeDir = 0,
      this.onSwipe,
      required this.book,
      required this.onLibrary,
      required this.onBook,
      required this.left,
      required this.right,
      required this.leftName,
      required this.rightName,
      required this.narrowPage,
      required this.onNarrow,
      required this.penBar,
      required this.zoom});

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final pal = Pal.byId(store.theme);
    final open = store.notebooks[book];
    // un carnet de création a sa propre couleur autour des pages
    final coverColor = open?.kind == 'atelier' ? Color.lerp(Color(open!.color), pal.card, .12)! : coverStyles[store.settings.coverStyle] ?? pal.cover;
    final tabs = pal.tabs;

    final small = MediaQuery.sizeOf(context).width < 480; // les quatre onglets tiennent sur un téléphone
    Widget bookTab(String label, bool on, Color c, VoidCallback f) => GestureDetector(
          onTap: f,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            margin: EdgeInsets.only(right: small ? 3 : 5),
            padding: EdgeInsets.fromLTRB(small ? 11 : 18, on ? 10 : 6, small ? 11 : 18, 8),
            decoration: BoxDecoration(color: c.withValues(alpha: on ? 1 : 0.75), borderRadius: const BorderRadius.vertical(top: Radius.circular(12))),
            child: Text(label, style: body(12.5, pal.dark ? Colors.white : pal.ink, w: FontWeight.w800)),
          ),
        );
    final topTabs = SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
        bookTab('Bibliothèque', book.isEmpty, pal.card, onLibrary),
        for (final (i, id) in const ['journal', 'agenda', 'suivi'].indexed) bookTab(store.notebooks[id]?.title ?? id, book == id, tabs[i + 1], () => onBook(id)),
        // un autre carnet : son onglet n'apparaît que lorsqu'il est ouvert
        if (store.notebooks[book] case final n? when !const {'journal', 'agenda', 'suivi'}.contains(book)) bookTab(n.title, true, Color.lerp(Color(n.color), pal.card, .45)!, () => onBook(book)),
      ]),
    );

    Widget pages;
    if (right == null) {
      pages = Center(child: left);
    } else if (wide) {
      pages = LayoutBuilder(builder: (context, b) {
        final ph = min(b.maxHeight, b.maxWidth / 2 * pageH / pageW);
        final pw = ph * pageW / pageH;
        return Center(
          child: SizedBox(
            height: ph,
            width: pw * 2,
            // deux pages qui se touchent : juste un fin trait pour le pli
            child: Stack(children: [
              Row(children: [SizedBox(width: pw, child: left), SizedBox(width: pw, child: right)]),
              Positioned(left: pw - .5, top: 0, bottom: 0, width: 1, child: IgnorePointer(child: ColoredBox(color: pal.line))),
            ]),
          ),
        );
      });
    } else {
      pages = Column(children: [
        SegmentedButton<int>(
          segments: [ButtonSegment(value: 0, label: Text(leftName)), ButtonSegment(value: 1, label: Text(rightName))],
          selected: {narrowPage},
          onSelectionChanged: (v) => onNarrow(v.first),
        ),
        const SizedBox(height: 8),
        Expanded(child: Center(child: narrowPage == 0 ? left : right!)),
      ]);
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
      child: Stack(children: [
        // la couverture qui dépasse autour des pages
        Positioned.fill(
          top: 30,
          child: Container(
            decoration: BoxDecoration(
              color: coverColor,
              borderRadius: BorderRadius.circular(24),
              boxShadow: const [BoxShadow(color: Color(0x33000000), blurRadius: 30, offset: Offset(0, 12))],
            ),
          ),
        ),
        Positioned(left: 22, right: 22, top: 0, height: 34, child: topTabs),
        Positioned.fill(
          top: penBar != null ? 128 : 44,
          left: 14,
          right: 14,
          bottom: strip != null ? 96 : 14,
          child: cover != null
              ? Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 560), child: cover!))
              : ZoomBox(
                  enabled: zoom,
                  oneFinger: DeskScope.of(context).mode == Mode.use,
                  onPan: DeskScope.of(context).mode != Mode.pen
                      ? null
                      : (dy) {
                          final c = Desk.sheet;
                          if (c != null && c.hasClients) c.jumpTo((c.offset - dy).clamp(0.0, c.position.maxScrollExtent));
                        },
                  child: GestureDetector(
                    onHorizontalDragEnd: onSwipe == null
                        ? null
                        : (d) {
                            final v = d.primaryVelocity ?? 0;
                            if (v < -250) onSwipe!(1);
                            if (v > 250) onSwipe!(-1);
                          },
                    child: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 260),
                      transitionBuilder: (child, anim) {
                        final fromRight = (child.key == ValueKey(pageId)) == (swipeDir >= 0);
                        return FadeTransition(
                          opacity: anim,
                          child: SlideTransition(position: Tween(begin: Offset(fromRight ? .06 : -.06, 0), end: Offset.zero).animate(anim), child: child),
                        );
                      },
                      child: KeyedSubtree(key: ValueKey(pageId), child: pages),
                    ),
                  ),
                ),
        ),
        if (strip != null)
          Positioned(left: 14, right: 14, bottom: 8, height: 84, child: strip!),
        if (penBar != null)
          Positioned(
            top: 42,
            left: 30,
            right: 30,
            child: Center(child: penBar!),
          ),
      ]),
    );
  }
}

/// Noter vite : une ligne, Entrée, rangée où il faut. Rien d'obligatoire.
Future<void> quickCapture(BuildContext context) async {
  final store = StoreScope.read(context);
  final pal = Pal.byId(store.theme);
  final c = TextEditingController();
  final now = DateTime.now();
  var when = dayKey(now);
  var kind = 'task';
  var coll = '';
  var goal = '';
  final months = [for (var i = 0; i < 6; i++) monthKey(DateTime(now.year, now.month + i, 1))];
  Future<void> save(BuildContext ctx) async {
    final t = c.text.trim();
    if (t.isEmpty) return;
    await store.addEntry(t, when: when, kind: kind, coll: coll, goal: goal);
    if (ctx.mounted) Navigator.pop(ctx);
  }

  await showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: pal.paper,
    builder: (ctx) => StatefulBuilder(builder: (ctx, setState) {
      Widget chip(String label, bool on, VoidCallback f) => Padding(
            padding: const EdgeInsets.only(right: 6, bottom: 6),
            child: ChoiceChip(label: Text(label), selected: on, onSelected: (_) => setState(f)),
          );
      return Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 14),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                const Text('🐾 ', style: TextStyle(fontSize: 22)),
                Expanded(
                  child: TextField(
                    controller: c,
                    autofocus: true,
                    style: body(18, pal.ink),
                    textCapitalization: TextCapitalization.sentences,
                    decoration: InputDecoration(hintText: 'vaccins, inscription colloque, idée…', hintStyle: body(18, pal.soft, w: FontWeight.w600), border: InputBorder.none),
                    onSubmitted: (_) => save(ctx),
                  ),
                ),
                IconButton(onPressed: () => save(ctx), icon: Icon(Icons.send_rounded, color: pal.acc)),
              ]),
              Wrap(children: [
                chip('• tâche', kind == 'task', () => kind = 'task'),
                chip('○ rendez-vous', kind == 'event', () => kind = 'event'),
                chip('– note', kind == 'note', () => kind = 'note'),
              ]),
              Label('Quand', pal.soft),
              Wrap(children: [
                chip('Aujourd’hui', when == dayKey(now), () => when = dayKey(now)),
                chip('Demain', when == dayKey(now.add(const Duration(days: 1))), () => when = dayKey(now.add(const Duration(days: 1)))),
                for (final m in months) chip(niceMonth(m), when == m, () => when = m),
                chip('Un jour', when == 'someday', () => when = 'someday'),
                if (coll.isNotEmpty) chip('Juste dans la collection', when.isEmpty, () => when = ''),
              ]),
              if (store.activeColls.isNotEmpty) ...[
                Label('Collection', pal.soft),
                Wrap(children: [for (final x in store.activeColls) chip('${x.emoji} ${x.title}', coll == x.id, () => coll = coll == x.id ? '' : x.id)]),
              ],
              if (store.activeGoals.isNotEmpty) ...[
                Label('Vers un objectif', pal.soft),
                Wrap(children: [for (final g in store.activeGoals) chip('${g.emoji} ${g.title}', goal == g.id, () => goal = goal == g.id ? '' : g.id)]),
              ],
              Text('Entrée pour ranger · Ctrl + K pour ouvrir depuis n’importe où', style: body(11, pal.soft)),
            ]),
          ),
        ),
      );
    }),
  );
}

/// Réglages : ambiance, stylet, habitudes, synchro.
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});
  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late final _repo = TextEditingController(text: StoreScope.read(context).settings.syncRepo);
  late final _tok = TextEditingController(text: StoreScope.read(context).settings.syncToken);
  String _msg = '';

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final pal = Pal.byId(store.theme);
    return Scaffold(
      backgroundColor: pal.paper,
      appBar: AppBar(title: const Text('Réglages'), backgroundColor: pal.paper),
      body: ListView(padding: const EdgeInsets.all(20), children: [
        Label('Habitudes suivies au feu de camp', pal.soft),
        for (final h in store.activeHabits)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Text(h.emoji, style: const TextStyle(fontSize: 22)),
            title: Text(h.name),
            subtitle: Text('${h.perWeek} jours par semaine'),
            onTap: () => _editHabit(h),
          ),
        TextButton.icon(onPressed: () => _editHabit(null), icon: const Icon(Icons.add_rounded), label: const Text('Une habitude')),
        Label('Synchronisation tablette ↔ PC', pal.soft),
        Text('Un dépôt GitHub privé et un jeton (le même que pour Micky Quest convient). Le carnet y est rangé dans carnet-micky.json.', style: body(12, pal.soft, w: FontWeight.w600)),
        TextField(controller: _repo, decoration: const InputDecoration(labelText: 'Dépôt (ex. CLperso/mes-donnees)')),
        TextField(controller: _tok, obscureText: true, decoration: const InputDecoration(labelText: 'Jeton GitHub')),
        const SizedBox(height: 10),
        Row(children: [
          FilledButton(
            onPressed: () async {
              store.settings.syncRepo = _repo.text.trim();
              store.settings.syncToken = _tok.text.trim();
              await store.save();
              setState(() => _msg = 'Synchro…');
              final e = await Sync.run(store);
              setState(() => _msg = e ?? 'Synchronisé ✓');
            },
            child: const Text('Enregistrer et synchroniser'),
          ),
          const SizedBox(width: 12),
          Expanded(child: Text(_msg, style: body(13, pal.ink))),
        ]),
        if (store.settings.lastSync > 0)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text('Dernière synchro : ${DateTime.fromMillisecondsSinceEpoch(store.settings.lastSync).toString().substring(0, 16)}', style: body(12, pal.soft)),
          ),
        const ErrorLog(),
      ]),
    );
  }

  Future<void> _editHabit(Habit? h) async {
    final store = StoreScope.read(context);
    final name = TextEditingController(text: h?.name ?? '');
    final emoji = TextEditingController(text: h?.emoji ?? '🌱');
    var per = h?.perWeek ?? 7;
    final r = await showDialog<String>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: Text(h == null ? 'Une habitude' : 'Modifier'),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(controller: name, autofocus: true, decoration: const InputDecoration(labelText: 'Nom')),
            TextField(controller: emoji, decoration: const InputDecoration(labelText: 'Emoji')),
            Row(children: [
              const Text('Jours par semaine'),
              const Spacer(),
              IconButton(onPressed: () => setState(() => per = (per - 1).clamp(1, 7)), icon: const Icon(Icons.remove)),
              Text('$per'),
              IconButton(onPressed: () => setState(() => per = (per + 1).clamp(1, 7)), icon: const Icon(Icons.add)),
            ]),
          ]),
          actions: [
            if (h != null) TextButton(onPressed: () => Navigator.pop(ctx, 'del'), child: const Text('Supprimer')),
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Annuler')),
            FilledButton(onPressed: () => Navigator.pop(ctx, 'ok'), child: const Text('OK')),
          ],
        ),
      ),
    );
    if (r == null) return;
    if (r == 'del' && h != null) {
      h.del = true;
      h.mod = nowMs();
    } else if (name.text.trim().isNotEmpty) {
      final x = h ?? Habit(name: '');
      x
        ..name = name.text.trim()
        ..emoji = emoji.text.trim().isEmpty ? '🌱' : emoji.text.trim()
        ..perWeek = per
        ..mod = nowMs();
      store.habits[x.id] = x;
    }
    await store.commit();
    setState(() {});
  }
}

/// Le journal des erreurs, à copier pour me l'envoyer.
class ErrorLog extends StatefulWidget {
  const ErrorLog({super.key});
  @override
  State<ErrorLog> createState() => _ErrorLogState();
}

class _ErrorLogState extends State<ErrorLog> {
  List<String> _l = [];
  @override
  void initState() {
    super.initState();
    SharedPreferences.getInstance().then((p) {
      if (mounted) setState(() => _l = p.getStringList('carnet_errors') ?? []);
    });
  }

  @override
  Widget build(BuildContext context) {
    final pal = Pal.byId(StoreScope.of(context).theme);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const SizedBox(height: 20),
      Label('Journal des erreurs', pal.soft),
      if (_l.isEmpty) Text('Aucune erreur enregistrée.', style: body(13, pal.soft, w: FontWeight.w600)),
      if (_l.isNotEmpty) ...[
        Container(
          constraints: const BoxConstraints(maxHeight: 220),
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(color: pal.card, borderRadius: BorderRadius.circular(10), border: Border.all(color: pal.line)),
          child: SingleChildScrollView(child: SelectableText(_l.join('\n\n'), style: const TextStyle(fontSize: 11, fontFamily: 'monospace'))),
        ),
        Row(children: [
          TextButton.icon(
            onPressed: () => Clipboard.setData(ClipboardData(text: _l.join('\n\n'))),
            icon: const Icon(Icons.copy_rounded, size: 18),
            label: const Text('Copier'),
          ),
          TextButton(
            onPressed: () async {
              final p = await SharedPreferences.getInstance();
              await p.remove('carnet_errors');
              setState(() => _l = []);
            },
            child: const Text('Vider'),
          ),
        ]),
      ],
    ]);
  }
}
