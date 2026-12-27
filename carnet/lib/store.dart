import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'canvas.dart' show pageH, pageW, seedDoodles;
import 'model.dart';

const _key = 'carnet_v1';
const _imgKey = 'carnet_img_v1';

/// Clé d'une page de journal. La première double page garde la clé d'origine ; les suivantes portent leur numéro.
String journalKey(String prefix, String day, int spread, String side) => spread <= 1 ? '$prefix:$day:$side' : '$prefix:$day:$spread:$side';

/// Page d'un journal (celui d'origine, ou un journal ajouté à la bibliothèque).
bool isJournalPage(String page) => page.startsWith('jrn:') || page.startsWith('jrn.');

class Store extends ChangeNotifier {
  late SharedPreferences _prefs;
  Settings settings = Settings();
  final Map<String, Entry> entries = {};
  final Map<String, DayLog> logs = {};
  final Map<String, Goal> goals = {};
  final Map<String, Habit> habits = {};
  final Map<String, Collection> colls = {};
  final Map<String, Deco> decos = {};
  final Map<String, InkPage> inks = {};
  final Map<String, PaperStyle> papers = {};
  final Map<String, DecoTemplate> templates = {};
  final Map<String, FreePage> freePages = {};
  final Map<String, Guide> guides = {}; // page → calque
  final Map<String, Tracker> trackers = {};
  final Map<String, JEntry> journals = {};
  final Map<String, Bookmark> bookmarks = {};
  final Map<String, Notebook> notebooks = {};
  final Map<String, Fabric> fabrics = {};
  /// Palette du carnet ouvert (non enregistrée) ; sinon celle de « Mon style ».
  String themeOverride = '';
  String get theme => themeOverride.isNotEmpty ? themeOverride : settings.theme;
  /// Ce que le carnet a lu de l'écriture à la main, par page (« signe|texte » par ligne) : recherche, index, Micky.
  final Map<String, String> inkText = {};
  /// Appelé quand l'encre d'une page change (lecture en arrière-plan).
  static void Function(Store, String)? onInk;
  final Set<String> seeded = {}; // pages qui ont déjà reçu leurs petits dessins
  final Map<String, String> images = {}; // id → base64 (jpeg)
  final Map<String, int> imageMod = {};
  int timerStart = 0; // session de travail en cours (local)

  Future<void> load() async {
    _prefs = await SharedPreferences.getInstance();
    try {
      final raw = _prefs.getString(_key);
      if (raw != null) _apply(jsonDecode(raw) as Map<String, dynamic>, replace: true);
      _readDeltas();
      final s = _prefs.getString('${_key}_settings');
      if (s != null) settings = Settings.fromJson(jsonDecode(s) as Map<String, dynamic>);
      final im = _prefs.getString(_imgKey);
      if (im != null) {
        final m = jsonDecode(im) as Map<String, dynamic>;
        for (final e in m.entries) {
          final v = e.value as Map;
          images[e.key] = v['d'] as String;
          imageMod[e.key] = (v['mod'] as num).toInt();
        }
      }
      timerStart = _prefs.getInt('${_key}_timer') ?? 0;
    } catch (e) {
      debugPrint('Chargement : $e');
    }
    if (habits.isEmpty && goals.isEmpty && entries.isEmpty) _seed();
    if (trackers.isEmpty) _seedTrackers();
    _seedSuivi();
    trackers['anxiety']?.low = true;
    _migrateColls();
    _seedNotebooks();
    _clearSeeds();
  }

  /// Enlève les petits dessins et le post-it des signes que l'appli posait d'office sur les pages
  /// (jamais ce qui a été ajouté, déplacé ou recoloré).
  void _clearSeeds() {
    bool near(double a, double b) => (a - b).abs() < 1;
    for (final d in decos.values) {
      if (d.del) continue;
      final auto = switch (d.type) {
        'doodle' => d.rot == 0 && d.style.length == 1 && seedDoodles(d.page, 2).any((s) => s.style['kind'] == d.style['kind'] && near(s.x, d.x) && near(s.y, d.y) && near(s.w, d.w)),
        'postit' => d.page.startsWith('day:') && d.rot == 0.05 && near(d.x, pageW - 104) && near(d.y, pageH - 150) && d.style.length == 1 && d.style['color'] == 0xFFF6E7A8,
        _ => false,
      };
      if (auto) {
        d.del = true;
        d.mod = nowMs();
      }
    }
  }

  /// Combien de doubles pages ce jour-là dans un journal (au moins une).
  /// On compte jusqu'à la dernière où il y a quelque chose : une page ajoutée puis laissée vide ne reste pas.
  int journalSpreads(String prefix, String day) {
    var n = 1;
    void page(String key) {
      final p = key.split(':');
      if (p.length == 4 && p[0] == prefix && p[1] == day) n = max(n, int.tryParse(p[2]) ?? 1);
    }

    for (final i in inks.values) {
      if (i.strokes.isNotEmpty || i.fills.isNotEmpty) page(i.id);
    }
    for (final d in decos.values) {
      if (!d.del) page(d.page);
    }
    for (final b in bookmarks.values) {
      if (!b.del) page(b.page);
    }
    return n;
  }

  /// Les jours d'un journal où il y a quelque chose : encre, déco, texte ou marque-page.
  Set<String> writtenDays(String prefix) {
    final out = <String>{};
    void page(String key) {
      if (key.startsWith('$prefix:')) out.add(key.split(':')[1]);
    }

    for (final i in inks.values) {
      if (i.strokes.isNotEmpty || i.fills.isNotEmpty) page(i.id);
    }
    for (final d in decos.values) {
      if (!d.del) page(d.page);
    }
    for (final b in bookmarks.values) {
      if (!b.del) page(b.page);
    }
    for (final j in journals.values) {
      if (!j.del && j.text.trim().isNotEmpty) out.add(j.day);
    }
    return out;
  }

  void _seed() {
    habits['h-kannada'] = Habit(id: 'h-kannada', name: 'Kannada', emoji: '🗣', perWeek: 5, order: 1);
    goals['g-these'] = Goal(id: 'g-these', title: 'Avancer la thèse', why: 'apporter quelque chose de juste sur l’alimentation émotionnelle', emoji: '🎓', color: 0xFF7FA99B, kind: 'pro', perWeek: 5, order: 1);
    goals['g-corps'] = Goal(id: 'g-corps', title: 'Courir', why: 'prendre soin de mon corps', emoji: '🏃', color: 0xFFE9B949, kind: 'perso', perWeek: 3, order: 2);
    colls['c-colloques'] = Collection(id: 'c-colloques', title: 'Colloques & candidatures', emoji: '🎤', color: 0xFFE8896B, order: 1);
    colls['c-sante'] = Collection(id: 'c-sante', title: 'Santé', emoji: '🌿', color: 0xFF7FA99B, order: 2);
    colls['c-idees'] = Collection(id: 'c-idees', title: 'Thèse · idées', emoji: '💡', color: 0xFFE9B949, order: 3);
    save();
  }

  Map<String, dynamic> _dump({bool withImages = false}) => {
        'v': 1,
        'entries': entries.values.map((e) => e.toJson()).toList(),
        'logs': logs.values.map((e) => e.toJson()).toList(),
        'goals': goals.values.map((e) => e.toJson()).toList(),
        'habits': habits.values.map((e) => e.toJson()).toList(),
        'colls': colls.values.map((e) => e.toJson()).toList(),
        'decos': decos.values.map((e) => e.toJson()).toList(),
        'inks': inks.values.map((e) => e.toJson()).toList(),
        'papers': papers.values.map((e) => e.toJson()).toList(),
        'tpl': templates.values.map((e) => e.toJson()).toList(),
        'free': freePages.values.map((e) => e.toJson()).toList(),
        'guides': guides.values.map((e) => e.toJson()).toList(),
        'itx': inkText,
        'trk': trackers.values.map((e) => e.toJson()).toList(),
        'jrn': journals.values.map((e) => e.toJson()).toList(),
        'bm': bookmarks.values.map((e) => e.toJson()).toList(),
        'nbk': notebooks.values.map((e) => e.toJson()).toList(),
        'fab': fabrics.values.map((e) => e.toJson()).toList(),
        'seeded': seeded.toList(),
        if (withImages) 'imgs': {for (final k in images.keys) k: {'d': images[k], 'mod': imageMod[k] ?? 0}},
        if (withImages) 'settings': settings.syncJson(),
      };

  List<Map<String, dynamic>> _list(Map<String, dynamic> j, String k) =>
      j[k] is List ? (j[k] as List).map((e) => Map<String, dynamic>.from(e as Map)).toList() : [];

  /// Applique des données (chargement, ou fusion avec la synchro : le plus récent gagne).
  void _apply(Map<String, dynamic> j, {bool replace = false}) {
    void merge<T>(Map<String, T> into, List<Map<String, dynamic>> list, T Function(Map<String, dynamic>) from, String Function(T) id, int Function(T) mod) {
      for (final m in list) {
        final x = from(m);
        final cur = into[id(x)];
        if (replace || cur == null || mod(x) > mod(cur)) into[id(x)] = x;
      }
    }

    merge<Entry>(entries, _list(j, 'entries'), Entry.fromJson, (e) => e.id, (e) => e.mod);
    merge<DayLog>(logs, _list(j, 'logs'), DayLog.fromJson, (e) => e.id, (e) => e.mod);
    merge<Goal>(goals, _list(j, 'goals'), Goal.fromJson, (e) => e.id, (e) => e.mod);
    merge<Habit>(habits, _list(j, 'habits'), Habit.fromJson, (e) => e.id, (e) => e.mod);
    merge<Collection>(colls, _list(j, 'colls'), Collection.fromJson, (e) => e.id, (e) => e.mod);
    merge<Deco>(decos, _list(j, 'decos'), Deco.fromJson, (e) => e.id, (e) => e.mod);
    merge<InkPage>(inks, _list(j, 'inks'), InkPage.fromJson, (e) => e.id, (e) => e.mod);
    merge<PaperStyle>(papers, _list(j, 'papers'), PaperStyle.fromJson, (e) => e.id, (e) => e.mod);
    merge<DecoTemplate>(templates, _list(j, 'tpl'), DecoTemplate.fromJson, (e) => e.id, (e) => e.mod);
    merge<FreePage>(freePages, _list(j, 'free'), FreePage.fromJson, (e) => e.id, (e) => e.mod);
    merge<Guide>(guides, _list(j, 'guides'), Guide.fromJson, (e) => e.page, (e) => e.mod);
    if (j['itx'] is Map) {
      (j['itx'] as Map).forEach((k, v) => inkText.putIfAbsent('$k', () => '$v'));
    }
    merge<Tracker>(trackers, _list(j, 'trk'), Tracker.fromJson, (e) => e.id, (e) => e.mod);
    merge<JEntry>(journals, _list(j, 'jrn'), JEntry.fromJson, (e) => e.id, (e) => e.mod);
    merge<Bookmark>(bookmarks, _list(j, 'bm'), Bookmark.fromJson, (e) => e.id, (e) => e.mod);
    merge<Notebook>(notebooks, _list(j, 'nbk'), Notebook.fromJson, (e) => e.id, (e) => e.mod);
    merge<Fabric>(fabrics, _list(j, 'fab'), Fabric.fromJson, (e) => e.id, (e) => e.mod);
    if (j['seeded'] is List) seeded.addAll((j['seeded'] as List).map((e) => '$e'));
    if (j['imgs'] is Map) {
      for (final e in (j['imgs'] as Map).entries) {
        final v = e.value as Map;
        final m = (v['mod'] as num).toInt();
        if ((imageMod[e.key] ?? -1) < m) {
          images[e.key as String] = v['d'] as String;
          imageMod[e.key as String] = m;
        }
      }
    }
    if (j['settings'] is Map) {
      final s = Map<String, dynamic>.from(j['settings'] as Map);
      final m = (s['mod'] as num?)?.toInt() ?? 0;
      if (m > settings.mod) settings.applySync(s);
    }
  }

  Timer? _later, _bell;
  final Set<String> _dirty = {}; // pages d'encre pas encore enregistrées
  final Set<String> _deltas = {}; // pages enregistrées à part, en attendant l'enregistrement complet

  /// À la première pause, on n'enregistre que les pages où l'on vient d'écrire.
  /// Réenregistrer tout le carnet prenait assez de temps pour bloquer le stylet.
  void _saveSoon(String page) {
    _dirty.add(page);
    _later?.cancel();
    _later = Timer(const Duration(milliseconds: 1500), saveInk);
  }

  Future<void> saveInk() async {
    _later?.cancel();
    final pages = _dirty.toList();
    _dirty.clear();
    _deltas.addAll(pages);
    await _prefs.setStringList('${_key}_deltas', _deltas.toList());
    for (final p in pages) {
      final i = inks[p];
      if (i != null && _deltas.contains(p)) await _prefs.setString('${_key}_ink_$p', jsonEncode(i.toJson()));
    }
  }

  /// Reprend l'encre enregistrée à part, si l'appli a été fermée avant l'enregistrement complet.
  void _readDeltas() {
    for (final p in _prefs.getStringList('${_key}_deltas') ?? const <String>[]) {
      final raw = _prefs.getString('${_key}_ink_$p');
      _deltas.add(p);
      if (raw == null) continue;
      try {
        final i = InkPage.fromJson(jsonDecode(raw) as Map<String, dynamic>);
        if (i.mod >= (inks[p]?.mod ?? 0)) inks[p] = i;
      } catch (e) {
        debugPrint('Encre $p : $e');
      }
    }
  }

  /// Avant que l'appli passe en arrière-plan : ne rien laisser en attente.
  Future<void> flush() async {
    if (_dirty.isEmpty && _deltas.isEmpty) return;
    if (_dirty.isNotEmpty) await saveInk(); // d'abord le plus rapide
    await save();
  }

  Future<void> save() async {
    _later?.cancel();
    final done = {..._deltas};
    _deltas.clear();
    _dirty.clear();
    await _prefs.setString(_key, jsonEncode(_dump()));
    await _prefs.setString('${_key}_settings', jsonEncode(settings.toJson()));
    await _prefs.setInt('${_key}_timer', timerStart);
    // tout est dans l'enregistrement complet : les morceaux ne servent plus (sauf ceux écrits entre-temps)
    if (done.isNotEmpty) {
      await _prefs.setStringList('${_key}_deltas', _deltas.toList());
      for (final p in done.difference(_deltas)) {
        await _prefs.remove('${_key}_ink_$p');
      }
    }
  }

  Future<void> saveImages() async {
    await _prefs.setString(_imgKey, jsonEncode({for (final k in images.keys) k: {'d': images[k], 'mod': imageMod[k] ?? 0}}));
  }

  Future<void> commit() async {
    notifyListeners();
    await save();
  }

  Map<String, dynamic> syncPayload() => _dump(withImages: true);

  Future<void> mergeRemote(Map<String, dynamic> j) async {
    _apply(j);
    _clearSeeds();
    await save();
    await saveImages();
    notifyListeners();
  }

  void refresh() => notifyListeners();

  // ---------- dates ----------
  String get todayKey => dayKey(DateTime.now());

  // ---------- lignes ----------
  List<Entry> _sorted(Iterable<Entry> l) => l.toList()..sort((a, b) => a.order.compareTo(b.order));

  List<Entry> dayEntries(String day) => _sorted(entries.values.where((e) => !e.del && e.when == day));
  List<Entry> monthEntries(String month) => _sorted(entries.values.where((e) => !e.del && e.when == month));
  List<Entry> somedayEntries() => _sorted(entries.values.where((e) => !e.del && e.isSomeday && !e.dropped));
  List<Entry> collEntries(String c) => _sorted(entries.values.where((e) => !e.del && e.coll == c));
  List<Entry> goalEntries(String g) => _sorted(entries.values.where((e) => !e.del && e.goal == g));

  /// Tâches d'avant restées ouvertes (à reprendre, sans dette : on choisit).
  List<Entry> leftovers() {
    final t = todayKey;
    return _sorted(entries.values.where((e) => !e.del && !e.done && !e.dropped && e.kind == 'task' && e.isDay && e.when.compareTo(t) < 0));
  }

  /// Ce qui était prévu pour ce mois-ci et pas encore fait.
  List<Entry> monthOpen(String month) => monthEntries(month).where((e) => !e.done && !e.dropped && e.kind == 'task').toList();

  Future<Entry> addEntry(String text, {String when = '', String kind = 'task', String coll = '', String goal = ''}) async {
    final e = Entry(text: text.trim(), when: when, kind: kind, coll: coll, goal: goal);
    entries[e.id] = e;
    await commit();
    return e;
  }

  Future<void> updateEntry(Entry e) async {
    e.mod = nowMs();
    await commit();
  }

  Future<void> toggleDone(Entry e) async {
    e.done = !e.done;
    if (e.done) e.dropped = false;
    await updateEntry(e);
  }

  Future<void> moveEntry(Entry e, String when) async {
    e.when = when;
    e.dropped = false;
    e.order = nowMs().toDouble();
    await updateEntry(e);
  }

  Future<void> dropEntry(Entry e) async {
    e.dropped = true;
    await updateEntry(e);
  }

  Future<void> deleteEntry(Entry e) async {
    e.del = true;
    await updateEntry(e);
  }

  Future<void> reorder(List<Entry> list, int from, int to) async {
    final l = [...list];
    final x = l.removeAt(from);
    l.insert(to.clamp(0, l.length), x);
    for (var i = 0; i < l.length; i++) {
      l[i].order = i.toDouble();
      l[i].mod = nowMs();
    }
    await commit();
  }

  // ---------- journées ----------
  DayLog log(String id) => logs.putIfAbsent(id, () => DayLog(id: id));

  Future<void> touchLog(DayLog l) async {
    l.mod = nowMs();
    await commit();
  }

  /// Jour du cycle (1 = premier jour des règles), ou null si pas de repère récent.
  int? cycleDay(String day) {
    var d = parseDay(day);
    for (var i = 0; i < 45; i++) {
      final k = dayKey(d);
      final prev = dayKey(d.subtract(const Duration(days: 1)));
      if ((logs[k]?.period ?? 0) > 0 && (logs[prev]?.period ?? 0) == 0) return i + 1;
      d = d.subtract(const Duration(days: 1));
    }
    return null;
  }

  // ---------- suivis ----------
  static const _rose = 0xFFD7A6A8, _deep = 0xFFB0707A, _sage = 0xFFA9B8A0, _mauve = 0xFFB9A7C2, _gold = 0xFFC6A26A, _sky = 0xFFA9BCD3;

  void _seedTrackers() {
    var o = 0.0;
    Tracker t(String id, String name, String type, String group, int color, {String unit = '', int max = 8, bool on = true, bool flower = false}) =>
        Tracker(id: id, name: name, type: type, group: group, color: color, unit: unit, max: max, active: on, flower: flower, order: o++, mod: 1);
    for (final x in [
      t('mood', 'Humeur', 'faces', 'tete', _rose),
      t('energy', 'Énergie', 'scale', 'corps', _gold),
      t('sleep', 'Sommeil', 'duration', 'corps', _mauve, max: 30),
      t('anxiety', 'Anxiété', 'scale', 'tete', _mauve)..low = true,
      t('period', 'Règles', 'period', 'corps', _deep),
      t('water', 'Eau', 'number', 'corps', _sky, unit: 'verres', max: 8, flower: true),
      t('move', 'Mouvement', 'yesno', 'corps', _sage, flower: true),
      t('outside', 'Dehors', 'duration', 'corps', _sage, max: 15, flower: true),
      t('work', 'Temps de travail', 'duration', 'travail', _deep, max: 15),
      t('start10', 'Commencé avant 10 h', 'yesno', 'travail', _deep, flower: true),
      t('screens', 'Pas d’écran après 22 h', 'yesno', 'moi', _sky, flower: true, on: false),
      t('gratitude', 'Gratitude', 'text', 'moi', _gold, flower: true),
      t('meditation', 'Méditation', 'yesno', 'tete', _mauve, flower: true, on: false),
      t('reading', 'Lecture', 'number', 'moi', _rose, unit: 'pages', max: 50, flower: true, on: false),
      t('drawing', 'Dessin', 'yesno', 'moi', _rose, flower: true, on: false),
    ]) {
      trackers[x.id] = x;
    }
  }

  /// L'onglet Suivi commence avec quelques questions ; les autres suivis et leurs réponses restent dans la liste.
  /// Une seule fois : ce qui est réglé ensuite, ici ou sur l'autre appareil, est plus récent et l'emporte.
  void _seedSuivi() {
    if (trackers.containsKey('create')) return;
    trackers['create'] = Tracker(id: 'create', name: 'J’ai créé quelque chose', type: 'yesno', group: 'moi', color: _sky, order: 5, mod: 1);
    const start = ['mood', 'energy', 'sleep', 'work', 'move'];
    for (final t in trackers.values.where((t) => t.id != 'create')) {
      final i = start.indexOf(t.id);
      t.active = i >= 0;
      t.order = i >= 0 ? i.toDouble() : t.order + 100;
      if (t.id == 'move' && t.name == 'Mouvement') t.name = 'J’ai bougé';
      if (t.id == 'work' && t.name == 'Temps de travail') t.name = 'Temps pro';
      t.mod++;
    }
    // les anciennes habitudes, avec ce qui avait été coché
    for (final (i, h) in habits.values.where((h) => !h.del).toList().indexed) {
      trackers['h:${h.id}'] = Tracker(id: 'h:${h.id}', name: '${h.emoji} ${h.name}'.trim(), type: 'yesno', group: 'moi', color: _sage, active: false, order: 200.0 + i, mod: 1);
    }
  }

  /// La réponse d'un jour, en chiffre (oui = 1, non = 0). Null : pas répondu.
  num? answer(String day, Tracker t) {
    final l = logs[day];
    if (l == null) return null;
    final v = tval(day, t.id);
    switch (t.type) {
      case 'yesno':
        return v == true ? 1 : (v == false ? 0 : null);
      case 'text':
        return v is String && v.trim().isNotEmpty ? 1 : null;
      case 'faces':
      case 'scale':
        return v is num && v > 0 ? v : null;
    }
    if (v is! num) return null;
    // zéro peut vouloir dire « rien » ou « pas répondu »
    if (v == 0 && (t.id == 'period' || t.id == 'work') && l.vals['ans:${t.id}'] != true) return null;
    return v;
  }

  /// Retire la réponse d'un jour.
  Future<void> clearTval(String day, String id) async {
    final l = log(day);
    switch (id) {
      case 'mood':
        l.mood = 0;
      case 'energy':
        l.energy = 0;
      case 'period':
        l.period = 0;
      case 'work':
        l.proMin = 0;
    }
    l.vals.remove('ans:$id');
    if (id.startsWith('h:')) l.habits.remove(id.substring(2));
    l.vals.remove(id);
    await touchLog(l);
  }

  List<Tracker> get activeTrackers => trackers.values.where((t) => !t.del && t.active).toList()..sort((a, b) => a.order.compareTo(b.order));
  List<Tracker> get allTrackers => trackers.values.where((t) => !t.del).toList()..sort((a, b) => a.order.compareTo(b.order));

  /// Valeur d'un suivi pour un jour (les suivis historiques gardent leur place dans DayLog).
  dynamic tval(String day, String id) {
    final l = logs[day];
    if (l == null) return null;
    switch (id) {
      case 'mood':
        return l.mood;
      case 'energy':
        return l.energy;
      case 'period':
        return l.period;
      case 'work':
        return l.proMin;
    }
    if (id.startsWith('h:') && l.habits.contains(id.substring(2))) return true;
    return l.vals[id];
  }

  Future<void> setTval(String day, String id, dynamic v) async {
    if (id.startsWith('h:') && v is bool) return setHabitAnswer(day, id.substring(2), v);
    final l = log(day);
    int n(dynamic x) => x is num ? x.toInt() : int.tryParse('$x') ?? 0;
    switch (id) {
      case 'mood':
        l.mood = n(v).clamp(0, 5);
      case 'energy':
        l.energy = n(v).clamp(0, 5);
      case 'period':
        l.period = n(v).clamp(0, 3);
        l.vals['ans:period'] = true;
      case 'work':
        l.proMin = n(v).clamp(0, 1440);
        l.vals['ans:work'] = true;
      default:
        if (v == null || v == '') {
          l.vals.remove(id);
          if (id == 'work') l.vals.remove('ans:work');
        } else {
          l.vals[id] = v;
        }
    }
    await touchLog(l);
  }

  /// Objectif « parfait » d'un suivi chiffré (nombre ou minutes).
  int goalOf(Tracker t) {
    if (t.goal > 0) return t.goal;
    switch (t.id) {
      case 'water':
        return 8;
      case 'sleep':
        return 420;
      case 'outside':
        return 30;
      case 'work':
        return 180;
      case 'reading':
        return 20;
    }
    return t.type == 'duration' ? 30 : (t.max > 0 ? t.max : 1);
  }

  /// Niveau du code couleur : 3 parfait/atteint (vert), 2 bien/avancé (jaune), 1 un peu (orange), 0 pas fait (gris), null = pas répondu.
  int? level(String day, String key) {
    final l = logs[day];
    if (key == 'journal') {
      final ink = (inks['jrn:$day:L']?.strokes.isNotEmpty ?? false) || (inks['jrn:$day:R']?.strokes.isNotEmpty ?? false);
      return ink || journals.values.any((j) => !j.del && j.day == day && j.text.trim().isNotEmpty) ? 3 : null;
    }
    if (key == 'wgoal') {
      final w = logs['w:${dayKey(mondayOf(parseDay(day)))}'];
      final v = w?.vals[day];
      return v is num ? v.toInt() : null;
    }
    if (l == null) return null;
    if (key.startsWith('h:')) {
      final id = key.substring(2);
      if (l.habits.contains(id)) return 3;
      return l.vals['h:$id'] == false ? 0 : null;
    }
    final t = trackers[key];
    if (t == null) return null;
    final v = tval(day, key);
    switch (t.type) {
      case 'yesno':
        return v == true ? 3 : (v == false ? 0 : null);
      case 'text':
        return v is String && v.trim().isNotEmpty ? 3 : null;
      case 'faces':
      case 'scale':
        if (v is! num || v <= 0) return null;
        final n = t.low ? 6 - v.toInt() : v.toInt();
        return n >= 4 ? 3 : (n == 3 ? 2 : (n == 2 ? 1 : 0));
      case 'period':
        return null;
      default:
        if (v is! num) return null;
        if (key == 'work' && v == 0 && l.vals['ans:work'] != true) return null;
        final r = v / goalOf(t);
        return r >= 1 ? 3 : (r >= .6 ? 2 : (r > 0 ? 1 : 0));
    }
  }

  Future<void> setHabitAnswer(String day, String id, bool done) async {
    final l = log(day);
    if (done) {
      if (!l.habits.contains(id)) l.habits.add(id);
      l.vals.remove('h:$id');
    } else {
      l.habits.remove(id);
      l.vals['h:$id'] = false;
    }
    await touchLog(l);
  }

  // ---------- objectif de la semaine ----------
  DayLog weekLog(DateTime anyDay) => log('w:${dayKey(mondayOf(anyDay))}');
  String weekGoal(DateTime anyDay) => logs['w:${dayKey(mondayOf(anyDay))}']?.win ?? '';
  Future<void> setWeekGoalDay(String day, int? lvl) async {
    final w = weekLog(parseDay(day));
    if (lvl == null) {
      w.vals.remove(day);
    } else {
      w.vals[day] = lvl;
    }
    await touchLog(w);
  }

  Future<void> touchTracker(Tracker t) async {
    t.mod = nowMs();
    trackers[t.id] = t;
    await commit();
  }

  /// Les collections deviennent des pages de « Mes pages » (une fois) : leurs lignes sont posées en texte.
  void _migrateColls() {
    if (seeded.contains('mig:colls')) return;
    seeded.add('mig:colls');
    for (final c in colls.values.where((c) => !c.del)) {
      if (freePages.containsKey('mig-${c.id}')) continue;
      final p = FreePage(id: 'mig-${c.id}', title: '${c.emoji} ${c.title}'.trim(), paper: 'dots');
      final items = collEntries(c.id).where((e) => !e.dropped).toList();
      p.sheets = max(1, (items.length / 18).ceil());
      freePages[p.id] = p;
      for (var i = 0; i < items.length; i++) {
        final e = items[i];
        final sheet = i ~/ 18;
        final page = sheet == 0 ? 'free:${p.id}' : 'free:${p.id}:${sheet + 1}';
        final t = '${e.done ? '×' : '•'} ${e.text}';
        final w = min(500.0, 20.0 + t.length * 11.0);
        final dd = Deco(id: 'mig-${e.id}', page: page, type: 'text', x: 40 + w / 2, y: (sheet == 0 ? 130 : 70) + (i % 18) * 38, w: w, h: 30, style: {'text': t, 'font': 'hand', 'color': 0xFF4B4260});
        decos[dd.id] = dd;
      }
    }
  }

  // ---------- carnets ----------
  void _seedNotebooks() {
    for (final n in [
      Notebook(id: 'agenda', title: 'Agenda', sub: '${DateTime.now().year}', kind: 'agenda', color: 0xFFC07A55, order: 1, mod: 1),
      Notebook(id: 'journal', title: 'Journal', sub: 'privé', kind: 'journal', color: 0xFF9CA88A, order: 2, mod: 1),
      Notebook(id: 'suivi', title: 'Suivi', sub: 'mes jours en graphiques', kind: 'suivi', color: 0xFFB9A3B0, order: 2.5, mod: 1),
      Notebook(id: 'pages', title: 'Mes pages', sub: 'idées & listes', kind: 'pages', color: 0xFFB79E86, order: 3, mod: 1),
    ]) {
      notebooks.putIfAbsent(n.id, () => n);
    }
    // le carnet de couture : celui qui existe déjà le devient, sinon on en ajoute un (une seule fois)
    if (seeded.add('nb:couture')) {
      final mine = notebooks.values.where((n) => !n.del && n.kind == 'pages' && n.id != 'pages' && n.title.toLowerCase().contains('coutur')).toList();
      if (mine.isNotEmpty) {
        mine.first
          ..kind = 'atelier'
          ..mod = nowMs();
      } else {
        notebooks.putIfAbsent('couture', () => Notebook(id: 'couture', title: 'Couture', sub: 'idées & patrons', kind: 'atelier', color: 0xFF8FA3B8, order: 4, mod: 1));
      }
    }
  }

  // ---------- tissus ----------
  List<Fabric> get activeFabrics => fabrics.values.where((f) => !f.del).toList()..sort((a, b) => b.order.compareTo(a.order));
  Future<void> touchFabric(Fabric f) async {
    f.mod = nowMs();
    fabrics[f.id] = f;
    await commit();
  }

  List<Notebook> get activeNotebooks => notebooks.values.where((n) => !n.del).toList()..sort((a, b) => a.order.compareTo(b.order));
  List<FreePage> nbPages(String nb) => activeFree.where((p) => p.nb == nb).toList();

  Future<void> touchNotebook(Notebook n) async {
    n.mod = nowMs();
    notebooks[n.id] = n;
    await commit();
  }

  // ---------- marque-pages ----------
  List<Bookmark> pageBookmarks(String page) => bookmarks.values.where((b) => !b.del && b.page == page).toList()..sort((a, b) => a.id.compareTo(b.id));
  List<Bookmark> get activeBookmarks => bookmarks.values.where((b) => !b.del).toList()..sort((a, b) => b.page.compareTo(a.page));
  Map<String, dynamic>? bmCat(String id) => settings.bmCats.cast<Map<String, dynamic>?>().firstWhere((c) => c?['id'] == id, orElse: () => settings.bmCats.isEmpty ? null : settings.bmCats.first);

  Future<void> touchBookmark(Bookmark b) async {
    b.mod = nowMs();
    bookmarks[b.id] = b;
    await commit();
  }

  // ---------- journal ----------
  List<JEntry> dayJournal(String day) => journals.values.where((j) => !j.del && j.day == day).toList()..sort((a, b) => a.created.compareTo(b.created));

  Future<JEntry> addJournal(String day, {String kind = 'libre', String moment = 'matin', String text = ''}) async {
    final j = JEntry(day: day, kind: kind, moment: moment, text: text);
    journals[j.id] = j;
    await commit();
    return j;
  }

  Future<void> touchJournal(JEntry j) async {
    j.mod = nowMs();
    await commit();
  }

  // ---------- objectifs, habitudes, collections ----------
  List<Goal> get activeGoals => goals.values.where((g) => !g.del && !g.archived).toList()..sort((a, b) => a.order.compareTo(b.order));
  List<Habit> get activeHabits => habits.values.where((h) => !h.del && !h.archived).toList()..sort((a, b) => a.order.compareTo(b.order));
  List<Collection> get activeColls => colls.values.where((c) => !c.del).toList()..sort((a, b) => a.order.compareTo(b.order));

  int goalStepsBetween(String goalId, DateTime from, int days) {
    var n = 0;
    for (var i = 0; i < days; i++) {
      if (logs[dayKey(from.add(Duration(days: i)))]?.goals.contains(goalId) ?? false) n++;
    }
    return n;
  }

  int habitDaysBetween(String hid, DateTime from, int days) {
    var n = 0;
    for (var i = 0; i < days; i++) {
      if (logs[dayKey(from.add(Duration(days: i)))]?.habits.contains(hid) ?? false) n++;
    }
    return n;
  }

  int proBetween(DateTime from, int days) {
    var n = 0;
    for (var i = 0; i < days; i++) {
      n += logs[dayKey(from.add(Duration(days: i)))]?.proMin ?? 0;
    }
    return n;
  }

  // ---------- minuteur ----------
  int get timerMinutes => timerStart == 0 ? 0 : ((nowMs() - timerStart) / 60000).floor();

  Future<void> startTimer() async {
    timerStart = nowMs();
    await commit();
  }

  Future<int> stopTimer() async {
    final m = timerMinutes;
    final start = DateTime.fromMillisecondsSinceEpoch(timerStart);
    timerStart = 0;
    if (m > 0) {
      final l = log(dayKey(start));
      l.proMin += m;
      l.mod = nowMs();
    }
    await commit();
    return m;
  }

  // ---------- décoration ----------
  List<Deco> pageDecos(String page) => decos.values.where((d) => !d.del && d.page == page).toList()..sort((a, b) => a.z.compareTo(b.z));
  int topZ(String page) => pageDecos(page).fold(0, (a, d) => max(a, d.z)) + 1;

  final List<(String, String, String, List<Stroke>?, int)> _undo = []; // (page, decos json, encre json) ou (page, traits ajoutés, leur place)

  void snapshot(String page) {
    _undo.add((page, jsonEncode(pageDecos(page).map((d) => d.toJson()).toList()), jsonEncode(inks[page]?.toJson()), null, 0));
    if (_undo.length > 60) _undo.removeAt(0);
  }

  /// Avant d'ajouter un trait : on retient juste le trait, sans recopier toute la page.
  /// [twin] : son reflet, si le miroir est allumé.
  void snapshotStroke(String page, Stroke s, [Stroke? twin]) {
    _undo.add((page, '', '', [s, if (twin != null) twin], ink(page).strokes.length));
    if (_undo.length > 60) _undo.removeAt(0);
  }

  /// Oublie la dernière étape retenue (elle n'a rien changé).
  void forget() {
    if (_undo.isNotEmpty) _undo.removeLast();
  }

  bool get canUndo => _undo.isNotEmpty;

  Future<void> undo() async {
    if (_undo.isEmpty) return;
    final (page, dj, ij, added, at) = _undo.removeLast();
    if (added != null) {
      final l = this.ink(page).strokes;
      for (final s in added) {
        if (!l.remove(s) && at < l.length) l.removeAt(at);
      }
      await touchInk(page);
      return;
    }
    final keep = (jsonDecode(dj) as List).map((e) => Deco.fromJson(Map<String, dynamic>.from(e as Map))).toList();
    final ids = keep.map((d) => d.id).toSet();
    for (final d in pageDecos(page)) {
      if (!ids.contains(d.id)) {
        d.del = true;
        d.mod = nowMs();
      }
    }
    for (final d in keep) {
      d.mod = nowMs();
      decos[d.id] = d;
    }
    final ink = jsonDecode(ij);
    if (ink is Map) {
      final p = InkPage.fromJson(Map<String, dynamic>.from(ink));
      p.mod = nowMs();
      inks[page] = p;
    } else if (inks[page] != null) {
      inks[page]!.strokes = [];
      inks[page]!.mod = nowMs();
    }
    await commit();
  }

  Future<Deco> addDeco(Deco d) async {
    snapshot(d.page);
    d.z = topZ(d.page);
    d.mod = nowMs();
    decos[d.id] = d;
    await commit();
    return d;
  }

  Future<void> touchDeco(Deco d, {bool save = true}) async {
    d.mod = nowMs();
    if (save) {
      await commit();
    } else {
      notifyListeners();
    }
  }

  Future<void> removeDeco(Deco d) async {
    snapshot(d.page);
    d.del = true;
    await touchDeco(d);
  }

  Future<void> toFront(Deco d, bool front) async {
    snapshot(d.page);
    final l = pageDecos(d.page);
    d.z = front ? l.fold(0, (a, x) => max(a, x.z)) + 1 : l.fold(0, (a, x) => min(a, x.z)) - 1;
    await touchDeco(d);
  }

  final Map<String, (String, Uint8List)> _bytes = {};

  /// Les octets d'une image, décodés une seule fois (sinon l'image est relue à chaque rafraîchissement).
  Uint8List? imageBytes(String? id) {
    final raw = images[id];
    if (raw == null) return null;
    final hit = _bytes[id!];
    if (hit != null && identical(hit.$1, raw)) return hit.$2;
    final b = base64Decode(raw);
    _bytes[id] = (raw, b);
    return b;
  }

  Future<String> addImage(String b64, {String? as}) async {
    final id = as ?? newId();
    if (as != null && images[id] == b64) return id; // sticker déjà dans le carnet
    images[id] = b64;
    imageMod[id] = nowMs();
    await saveImages();
    notifyListeners();
    return id;
  }

  /// Un paquet réimporté en plus net : les stickers déjà collés prennent la nouvelle image, sans bouger.
  Future<int> refreshStickers(Map<String, Map<String, Uint8List>> packs) async {
    var n = 0;
    for (final p in packs.entries) {
      for (final s in p.value.entries) {
        for (final id in images.keys.where((k) => k.startsWith('stk-${p.key}-${s.key}-')).toList()) {
          final b64 = base64Encode(s.value);
          if (images[id] == b64) continue;
          images[id] = b64;
          imageMod[id] = nowMs();
          n++;
        }
      }
    }
    if (n > 0) {
      await saveImages();
      notifyListeners();
    }
    return n;
  }

  // ---------- petits dessins d'office ----------
  // ---------- calques ----------
  Guide? guide(String page) {
    final g = guides[page];
    return g == null || g.del ? null : g;
  }

  /// L'axe du miroir : le milieu de l'image ou de la silhouette posée, sinon le milieu de la page.
  double mirrorAxis(String page) {
    for (final k in [page, '$page#sil']) {
      final g = guide(k);
      if (g != null && g.visible && (g.type == 'image' || g.type == 'silhouette')) return g.x * pageW;
    }
    return pageW / 2;
  }

  Future<void> touchGuide(Guide g) async {
    g.mod = nowMs();
    guides[g.page] = g;
    await commit();
  }

  // ---------- textes personnalisés ----------
  String text(String id, String def) => settings.labels[id] ?? def;
  bool isHidden(String id) => settings.hidden.contains(id);

  // ---------- pages libres ----------
  List<FreePage> get activeFree => freePages.values.where((p) => !p.del).toList()..sort((a, b) => a.order.compareTo(b.order));

  Future<FreePage> addFreePage({String title = '', String paper = 'dots', String nb = 'pages'}) async {
    final p = FreePage(title: title, paper: paper, nb: nb);
    freePages[p.id] = p;
    await setPaper('free:${p.id}', pattern: paper);
    return p;
  }

  Future<void> touchFree(FreePage p) async {
    freePages[p.id] = p;
    p.mod = nowMs();
    await commit();
  }

  Future<void> moveFree(FreePage p, int dir) async {
    final l = nbPages(p.nb);
    final i = l.indexOf(p);
    final j = i + dir;
    if (i < 0 || j < 0 || j >= l.length) return;
    final o = l[j].order;
    l[j].order = p.order;
    p.order = o;
    l[j].mod = nowMs();
    await touchFree(p);
  }

  // ---------- encre ----------
  InkPage ink(String page) => inks.putIfAbsent(page, () => InkPage(id: page));

  /// [quiet] : après un trait, la page l'affiche déjà ; le reste de l'écran se met à jour à la première pause.
  Future<void> touchInk(String page, {bool quiet = false}) async {
    ink(page).mod = nowMs();
    _bell?.cancel();
    if (quiet) {
      _bell = Timer(const Duration(milliseconds: 700), notifyListeners);
    } else {
      notifyListeners();
    }
    _saveSoon(page);
    onInk?.call(this, page);
  }

  // ---------- papier ----------
  PaperStyle paper(String page) {
    final p = papers[page];
    if (p != null) return p;
    final base = page.split(':').first;
    return papers['kind:$base'] ?? papers['default'] ?? PaperStyle(id: 'default');
  }

  Future<void> setPaper(String id, {int? color, String? pattern}) async {
    final cur = paper(id);
    final p = papers.putIfAbsent(id, () => PaperStyle(id: id, color: cur.color, pattern: cur.pattern));
    if (color != null) p.color = color;
    if (pattern != null) p.pattern = pattern;
    p.mod = nowMs();
    await commit();
  }

  // ---------- modèles et favoris ----------
  List<DecoTemplate> get favorites => templates.values.where((t) => !t.del && t.favorite).toList()..sort((a, b) => b.mod.compareTo(a.mod));
  List<DecoTemplate> get pageTemplates => templates.values.where((t) => !t.del && !t.favorite).toList()..sort((a, b) => a.name.compareTo(b.name));

  Future<void> saveFavorite(Deco d) async {
    final t = DecoTemplate(name: d.type, favorite: true, items: [d.toJson()]);
    templates[t.id] = t;
    await commit();
  }

  Future<void> saveTemplate(String name, String page) async {
    final t = DecoTemplate(name: name, items: pageDecos(page).map((d) => d.toJson()).toList());
    templates[t.id] = t;
    await commit();
  }

  Future<void> applyTemplate(DecoTemplate t, String page) async {
    snapshot(page);
    var z = topZ(page);
    for (final m in t.items) {
      final d = Deco.fromJson(m).copyTo(page, dx: t.favorite ? 20 : 0, dy: t.favorite ? 20 : 0);
      d.z = z++;
      decos[d.id] = d;
    }
    await commit();
  }

  Future<void> deleteTemplate(DecoTemplate t) async {
    t.del = true;
    t.mod = nowMs();
    await commit();
  }

  Future<void> touchSettings() async {
    settings.mod = nowMs();
    await commit();
  }
}

class StoreScope extends InheritedNotifier<Store> {
  const StoreScope({super.key, required Store store, required super.child}) : super(notifier: store);
  static Store of(BuildContext c) => c.dependOnInheritedWidgetOfExactType<StoreScope>()!.notifier!;
  static Store read(BuildContext c) => c.getInheritedWidgetOfExactType<StoreScope>()!.notifier!;
}
