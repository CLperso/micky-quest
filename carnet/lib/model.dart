import 'dart:ui' show Offset, Rect;
import 'dart:math';

String newId() => DateTime.now().microsecondsSinceEpoch.toRadixString(36) + Random().nextInt(1 << 30).toRadixString(36);
int nowMs() => DateTime.now().millisecondsSinceEpoch;

String two(int n) => n.toString().padLeft(2, '0');
String dayKey(DateTime d) => '${d.year}-${two(d.month)}-${two(d.day)}';
String monthKey(DateTime d) => '${d.year}-${two(d.month)}';
DateTime parseDay(String k) => DateTime.parse(k);
DateTime parseMonth(String k) => DateTime.parse('$k-01');
DateTime dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);
DateTime mondayOf(DateTime d) => dateOnly(d).subtract(Duration(days: d.weekday - 1));

const monthNames = ['janvier', 'février', 'mars', 'avril', 'mai', 'juin', 'juillet', 'août', 'septembre', 'octobre', 'novembre', 'décembre'];
const dayNames = ['lundi', 'mardi', 'mercredi', 'jeudi', 'vendredi', 'samedi', 'dimanche'];
const dayShort = ['L', 'M', 'M', 'J', 'V', 'S', 'D'];

String cap(String s) => s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);
String niceDay(DateTime d) => '${dayNames[d.weekday - 1]} ${d.day} ${monthNames[d.month - 1]}';
String niceMonth(String k) {
  final d = parseMonth(k);
  return '${cap(monthNames[d.month - 1])}${d.year != DateTime.now().year ? ' ${d.year}' : ''}';
}

String fmtMin(int m) => m >= 60 ? '${m ~/ 60} h${m % 60 == 0 ? '' : ' ${two(m % 60)}'}' : '$m min';

String _s(dynamic v, [String d = '']) => v is String ? v : d;
int _i(dynamic v, [int d = 0]) => v is num ? v.toInt() : d;
double _d(dynamic v, [double d = 0]) => v is num ? v.toDouble() : d;
bool _b(dynamic v) => v == true;
List<String> _ls(dynamic v) => v is List ? v.map((e) => e.toString()).toList() : <String>[];

/// Une ligne du carnet : tâche (•), événement (○) ou note (–).
/// when : 'AAAA-MM-JJ' (un jour), 'AAAA-MM' (un mois), 'someday' (un jour / bientôt) ou '' (seulement dans une collection).
class Entry {
  String id;
  String text;
  String kind; // task, event, note
  bool done;
  bool dropped;
  String when;
  String coll;
  String goal;
  double order;
  int created;
  int mod;
  bool del;

  Entry({
    String? id,
    required this.text,
    this.kind = 'task',
    this.done = false,
    this.dropped = false,
    this.when = '',
    this.coll = '',
    this.goal = '',
    double? order,
    int? created,
    int? mod,
    this.del = false,
  })  : id = id ?? newId(),
        order = order ?? nowMs().toDouble(),
        created = created ?? nowMs(),
        mod = mod ?? nowMs();

  bool get isDay => when.length == 10;
  bool get isMonth => when.length == 7;
  bool get isSomeday => when == 'someday';
  String get symbol => kind == 'event' ? '○' : (kind == 'note' ? '–' : (done ? '✕' : '•'));

  factory Entry.fromJson(Map<String, dynamic> j) => Entry(
        id: _s(j['id']),
        text: _s(j['text']),
        kind: _s(j['kind'], 'task'),
        done: _b(j['done']),
        dropped: _b(j['drop']),
        when: _s(j['when']),
        coll: _s(j['coll']),
        goal: _s(j['goal']),
        order: _d(j['order']),
        created: _i(j['created']),
        mod: _i(j['mod']),
        del: _b(j['del']),
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'text': text,
        'kind': kind,
        'done': done,
        'drop': dropped,
        'when': when,
        'coll': coll,
        'goal': goal,
        'order': order,
        'created': created,
        'mod': mod,
        'del': del,
      };
}

/// Une journée : le matin, le soir, les trackers.
class DayLog {
  String id; // AAAA-MM-JJ, ou « w:AAAA-MM-JJ » pour le mot de la semaine (lundi)
  String intention;
  String win;
  String journal;
  int mood; // 0 = non dit, 1..5
  int energy; // 0..5
  int period; // 0 rien, 1 léger, 2 moyen, 3 abondant
  int proMin;
  List<String> habits; // habitudes faites
  List<String> goals; // objectifs avancés (un pas)
  Map<String, dynamic> vals; // valeurs des autres suivis (id du suivi → valeur)
  int mod;
  bool del;

  DayLog({
    required this.id,
    this.intention = '',
    this.win = '',
    this.journal = '',
    this.mood = 0,
    this.energy = 0,
    this.period = 0,
    this.proMin = 0,
    List<String>? habits,
    List<String>? goals,
    Map<String, dynamic>? vals,
    int? mod,
    this.del = false,
  })  : habits = habits ?? [],
        goals = goals ?? [],
        vals = vals ?? {},
        mod = mod ?? 0;

  bool get empty => intention.isEmpty && win.isEmpty && journal.isEmpty && mood == 0 && energy == 0 && period == 0 && proMin == 0 && habits.isEmpty && goals.isEmpty && vals.isEmpty;

  factory DayLog.fromJson(Map<String, dynamic> j) => DayLog(
        id: _s(j['id']),
        intention: _s(j['int']),
        win: _s(j['win']),
        journal: _s(j['jour']),
        mood: _i(j['mood']),
        energy: _i(j['en']),
        period: _i(j['per']),
        proMin: _i(j['pro']),
        habits: _ls(j['hab']),
        goals: _ls(j['goals']),
        vals: j['v'] is Map ? Map<String, dynamic>.from(j['v'] as Map) : null,
        mod: _i(j['mod']),
        del: _b(j['del']),
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'int': intention,
        'win': win,
        'jour': journal,
        'mood': mood,
        'en': energy,
        'per': period,
        'pro': proMin,
        'hab': habits,
        'goals': goals,
        'v': vals,
        'mod': mod,
        'del': del,
      };
}

/// Un suivi quotidien (bibliothèque) : humeur, sommeil, eau, gratitude…
/// type : faces, scale (1-5), period (0-3), yesno, number, duration (minutes), text.
class Tracker {
  String id;
  String name;
  String type;
  String group; // corps, tete, travail, moi
  int color;
  String unit;
  int max; // nombre : maximum affiché ; durée : pas en minutes
  int goal; // ce qui est « parfait » (nombre ou minutes) ; 0 = défaut
  bool low; // plus bas = mieux (anxiété)
  bool active;
  bool flower; // apparaît dans les fleurs de la semaine
  double order;
  int mod;
  bool del;
  Tracker(
      {String? id,
      required this.name,
      this.type = 'yesno',
      this.group = 'moi',
      this.color = 0xFFD7A6A8,
      this.unit = '',
      this.max = 8,
      this.goal = 0,
      this.low = false,
      this.active = true,
      this.flower = true,
      double? order,
      int? mod,
      this.del = false})
      : id = id ?? newId(),
        order = order ?? nowMs().toDouble(),
        mod = mod ?? nowMs();

  factory Tracker.fromJson(Map<String, dynamic> j) => Tracker(
        id: _s(j['id']),
        name: _s(j['name']),
        type: _s(j['type'], 'yesno'),
        group: _s(j['group'], 'moi'),
        color: _i(j['color'], 0xFFD7A6A8),
        unit: _s(j['unit']),
        max: _i(j['max'], 8),
        goal: _i(j['goal']),
        low: j['low'] == true,
        active: _b(j['on']),
        flower: _b(j['fl']),
        order: _d(j['order']),
        mod: _i(j['mod']),
        del: _b(j['del']),
      );
  Map<String, dynamic> toJson() =>
      {'id': id, 'name': name, 'type': type, 'group': group, 'color': color, 'unit': unit, 'max': max, 'goal': goal, 'low': low, 'on': active, 'fl': flower, 'order': order, 'mod': mod, 'del': del};
}

/// Une page de journal : expression libre ou un format (gratitude, lettre à moi…).
class JEntry {
  String id;
  String day;
  String kind; // libre, gratitude, pages, pese, fierte, lettre, appris
  String moment; // matin, soir, libre
  String text;
  bool share; // Micky peut la lire
  int created;
  int mod;
  bool del;
  JEntry({String? id, required this.day, this.kind = 'libre', this.moment = 'matin', this.text = '', this.share = false, int? created, int? mod, this.del = false})
      : id = id ?? newId(),
        created = created ?? nowMs(),
        mod = mod ?? nowMs();
  factory JEntry.fromJson(Map<String, dynamic> j) => JEntry(
        id: _s(j['id']),
        day: _s(j['day']),
        kind: _s(j['kind'], 'libre'),
        moment: _s(j['mo'], 'matin'),
        text: _s(j['text']),
        share: _b(j['sh']),
        created: _i(j['cr']),
        mod: _i(j['mod']),
        del: _b(j['del']),
      );
  Map<String, dynamic> toJson() => {'id': id, 'day': day, 'kind': kind, 'mo': moment, 'text': text, 'sh': share, 'cr': created, 'mod': mod, 'del': del};
}

/// Un marque-page posé sur une page, rangé dans une catégorie de mon code couleur.
class Bookmark {
  String id;
  String page;
  String cat;
  String note;
  int mod;
  bool del;
  Bookmark({String? id, required this.page, required this.cat, this.note = '', int? mod, this.del = false})
      : id = id ?? newId(),
        mod = mod ?? nowMs();
  factory Bookmark.fromJson(Map<String, dynamic> j) =>
      Bookmark(id: _s(j['id']), page: _s(j['page']), cat: _s(j['cat']), note: _s(j['note']), mod: _i(j['mod']), del: _b(j['del']));
  Map<String, dynamic> toJson() => {'id': id, 'page': page, 'cat': cat, 'note': note, 'mod': mod, 'del': del};
}

/// Un carnet : l'agenda, un journal, un carnet de pages (voyage, thèse…) ou un carnet de création (couture…).
class Notebook {
  String id;
  String title, sub;
  String kind; // agenda, journal, pages, atelier (inspirations et tissus à côté des pages)
  String board; // tableau Pinterest relié : « pseudo/tableau »
  int color; // couverture
  String theme; // palette du carnet ('' = celle de « Mon style »)
  double order;
  int mod;
  bool del;
  Notebook({String? id, required this.title, this.sub = '', this.kind = 'pages', this.board = '', this.color = 0xFFB79E86, this.theme = '', double? order, int? mod, this.del = false})
      : id = id ?? newId(),
        order = order ?? nowMs().toDouble(),
        mod = mod ?? nowMs();
  factory Notebook.fromJson(Map<String, dynamic> j) => Notebook(
      id: _s(j['id']),
      title: _s(j['title']),
      sub: _s(j['sub']),
      kind: _s(j['kind'], 'pages'),
      board: _s(j['board']),
      color: _i(j['color'], 0xFFB79E86),
      theme: _s(j['theme']),
      order: _d(j['order']),
      mod: _i(j['mod']),
      del: _b(j['del']));
  Map<String, dynamic> toJson() => {'id': id, 'title': title, 'sub': sub, 'kind': kind, if (board.isNotEmpty) 'board': board, 'color': color, 'theme': theme, 'order': order, 'mod': mod, 'del': del};
}

class Goal {
  String id;
  String title;
  String why;
  String emoji;
  int color;
  String kind; // pro, perso
  int perWeek;
  double order;
  bool archived;
  int mod;
  bool del;

  Goal({String? id, required this.title, this.why = '', this.emoji = '🎯', this.color = 0xFF7FA99B, this.kind = 'perso', this.perWeek = 3, double? order, this.archived = false, int? mod, this.del = false})
      : id = id ?? newId(),
        order = order ?? nowMs().toDouble(),
        mod = mod ?? nowMs();

  factory Goal.fromJson(Map<String, dynamic> j) => Goal(
        id: _s(j['id']),
        title: _s(j['title']),
        why: _s(j['why']),
        emoji: _s(j['emoji'], '🎯'),
        color: _i(j['color'], 0xFF7FA99B),
        kind: _s(j['kind'], 'perso'),
        perWeek: _i(j['pw'], 3),
        order: _d(j['order']),
        archived: _b(j['arch']),
        mod: _i(j['mod']),
        del: _b(j['del']),
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'why': why,
        'emoji': emoji,
        'color': color,
        'kind': kind,
        'pw': perWeek,
        'order': order,
        'arch': archived,
        'mod': mod,
        'del': del,
      };
}

class Habit {
  String id;
  String name;
  String emoji;
  int perWeek;
  double order;
  bool archived;
  int mod;
  bool del;

  Habit({String? id, required this.name, this.emoji = '🌱', this.perWeek = 7, double? order, this.archived = false, int? mod, this.del = false})
      : id = id ?? newId(),
        order = order ?? nowMs().toDouble(),
        mod = mod ?? nowMs();

  factory Habit.fromJson(Map<String, dynamic> j) => Habit(
        id: _s(j['id']),
        name: _s(j['name']),
        emoji: _s(j['emoji'], '🌱'),
        perWeek: _i(j['pw'], 7),
        order: _d(j['order']),
        archived: _b(j['arch']),
        mod: _i(j['mod']),
        del: _b(j['del']),
      );

  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'emoji': emoji, 'pw': perWeek, 'order': order, 'arch': archived, 'mod': mod, 'del': del};
}

class Collection {
  String id;
  String title;
  String emoji;
  int color;
  String note;
  double order;
  int mod;
  bool del;

  Collection({String? id, required this.title, this.emoji = '📒', this.color = 0xFFE8896B, this.note = '', double? order, int? mod, this.del = false})
      : id = id ?? newId(),
        order = order ?? nowMs().toDouble(),
        mod = mod ?? nowMs();

  factory Collection.fromJson(Map<String, dynamic> j) => Collection(
        id: _s(j['id']),
        title: _s(j['title']),
        emoji: _s(j['emoji'], '📒'),
        color: _i(j['color'], 0xFFE8896B),
        note: _s(j['note']),
        order: _d(j['order']),
        mod: _i(j['mod']),
        del: _b(j['del']),
      );

  Map<String, dynamic> toJson() => {'id': id, 'title': title, 'emoji': emoji, 'color': color, 'note': note, 'order': order, 'mod': mod, 'del': del};
}

/// Un élément de décoration posé librement sur une page (coordonnées de page : 600 × 860).
class Deco {
  String id;
  String page;
  String type; // washi, sticker, image, emoji, frame, text
  double x, y, w, h, rot;
  int z;
  Map<String, dynamic> style;
  int mod;
  bool del;

  Deco({String? id, required this.page, required this.type, this.x = 300, this.y = 300, this.w = 120, this.h = 120, this.rot = 0, this.z = 0, Map<String, dynamic>? style, int? mod, this.del = false})
      : id = id ?? newId(),
        style = style ?? {},
        mod = mod ?? nowMs();

  Deco copyTo(String page, {double dx = 0, double dy = 0}) =>
      Deco(page: page, type: type, x: x + dx, y: y + dy, w: w, h: h, rot: rot, z: z, style: Map<String, dynamic>.from(style));

  factory Deco.fromJson(Map<String, dynamic> j) => Deco(
        id: _s(j['id']),
        page: _s(j['page']),
        type: _s(j['type'], 'emoji'),
        x: _d(j['x'], 300),
        y: _d(j['y'], 300),
        w: _d(j['w'], 120),
        h: _d(j['h'], 120),
        rot: _d(j['rot']),
        z: _i(j['z']),
        style: j['style'] is Map ? Map<String, dynamic>.from(j['style'] as Map) : {},
        mod: _i(j['mod']),
        del: _b(j['del']),
      );

  Map<String, dynamic> toJson() => {'id': id, 'page': page, 'type': type, 'x': x, 'y': y, 'w': w, 'h': h, 'rot': rot, 'z': z, 'style': style, 'mod': mod, 'del': del};
}

/// Un trait d'encre : points x, y, pression à la suite (coordonnées de page).
/// La mine du crayon retient deux choses à la place de la pression : la pression, et l'inclinaison du stylet.
/// Un seul nombre entier les contient (à partir de 2) ; une valeur jusqu'à 1 est une pression seule.
double packLead(double pressure, double degrees) => 2.0 + (pressure.clamp(0, 1) * 100).round() + 101 * (degrees.clamp(0, 90) / 3).round();
(double, double) leadOf(double v) {
  if (v <= 1) return (v.clamp(0, 1), 0);
  final n = (v - 2).round();
  return ((n % 101) / 100, (n ~/ 101) * 3.0);
}

class Stroke {
  int color;
  double width;
  String tool; // stylo, plume, feutre, pinceau, crayon, surligneur
  double angle; // angle du bec (plumes), en degrés ; pour le flou et l'estompe : leur force, de 5 à 100
  List<double> pts; // x, y, pression (triplets) ; pour le crayon, voir packLead
  Fill? clip; // la forme dont ce trait ne sort pas (partagée entre les traits, jamais modifiée)
  List<double> ct; // où est cette forme maintenant : x × ct0 + ct1, y × ct2 + ct3
  static const still = [1.0, 0.0, 1.0, 0.0];
  double drop; // dentelle, volant, franges : leur hauteur, à droite du trait (à gauche si négative ; 0 : [width])
  double flare; // de combien le bas s'évase de chaque côté
  Stroke({required this.color, required this.width, this.angle = 45, String? tool, bool hl = false, List<double>? pts, this.clip, this.ct = still, this.drop = 0, this.flare = 0})
      : tool = tool ?? (hl ? 'surligneur' : 'stylo'),
        pts = pts ?? [];

  bool get hl => tool == 'surligneur';

  /// Ce trait ne pose pas d'encre : il adoucit ce qui est dessous.
  bool get soft => tool == 'flou' || tool == 'estompe';

  /// Une finition de couture : piqûre, dentelle, volant, boutons…
  bool get seam => const {'piqure', 'surpiqure', 'zigzag', 'croix', 'zip', 'dentelle', 'volant', 'frange', 'croquet', 'perles', 'boutons'}.contains(tool);

  /// Une finition qui pend sous son trait.
  bool get hangs => tool == 'dentelle' || tool == 'volant' || tool == 'frange';

  /// Un vrai trait de dessin : il ferme une forme, et peut être de l'écriture.
  bool get wall => !hl && !soft && !seam && !shading;

  /// Le même trait avec d'autres points.
  Stroke like(List<double> pts, {double? width}) => Stroke(color: color, width: width ?? this.width, tool: tool, angle: angle, pts: pts, clip: clip, ct: ct, drop: drop, flare: flare);

  /// La forme qui le retient suit le trait quand on l'agrandit ([kx], [ky]) puis le déplace.
  void moveClip(double kx, double dx, double ky, double dy) {
    if (clip != null) ct = [ct[0] * kx, ct[1] * kx + dx, ct[2] * ky, ct[3] * ky + dy];
  }

  /// Un ombrage au crayon couché : ni un contour, ni de l'écriture.
  bool get shading {
    if (tool != 'crayon' || pts.length < 3) return false;
    var t = 0.0;
    for (var i = 2; i < pts.length; i += 3) {
      t += leadOf(pts[i]).$2;
    }
    return t / (pts.length ~/ 3) > 48;
  }

  factory Stroke.fromJson(Map<String, dynamic> j) => Stroke(
        color: _i(j['c'], 0xFF3B3346),
        width: _d(j['w'], 2.4),
        angle: _d(j['a'], 45),
        tool: j['t'] is String ? j['t'] as String : (_b(j['h']) ? 'surligneur' : 'stylo'),
        pts: j['p'] is List ? (j['p'] as List).map((e) => (e as num).toDouble()).toList() : [],
        drop: _d(j['d'], 0),
        flare: _d(j['e'], 0),
      );

  Map<String, dynamic> toJson() => {'c': color, 'w': width, 't': tool, 'h': hl, if (angle != 45) 'a': angle, if (drop != 0) 'd': drop, if (flare != 0) 'e': flare, 'p': pts.map((e) => (e * 10).roundToDouble() / 10).toList()};

  Stroke copy() => like([...pts]);
}

/// Un calque d'aide posé sur une page (calligraphie, lettrage, grille, image…), qu'on peut cacher ou retirer.
class Guide {
  String page;
  String type; // calligraphie, lettrage, grille, iso, points, mandala, image
  double opacity;
  bool visible;
  String text, font; // lettrage
  double size, y, angle, spacing; // taille du lettrage / position / pente / interligne
  String img;
  String motif; // dessin : marguerite, tulipe, rose, branche, couronne, feuilles, construction, chat, coeur ; ou silhouette
  double x;
  double rot; // rotation d'une image, en degrés
  bool flip; // image retournée, comme dans un miroir
  int mod;
  bool del;
  Guide(
      {required this.page,
      this.type = 'calligraphie',
      this.opacity = 0.35,
      this.visible = true,
      this.text = 'Bonjour',
      this.font = 'script',
      this.size = 110,
      this.y = 0.3,
      this.angle = 55,
      this.spacing = 1,
      this.img = '',
      this.motif = 'marguerite',
      this.x = 0.5,
      this.rot = 0,
      this.flip = false,
      int? mod,
      this.del = false})
      : mod = mod ?? nowMs();

  factory Guide.fromJson(Map<String, dynamic> j) => Guide(
        page: _s(j['page']),
        type: _s(j['type'], 'calligraphie'),
        opacity: _d(j['op'], 0.35),
        visible: j['vis'] == null ? true : _b(j['vis']),
        text: _s(j['text'], 'Bonjour'),
        font: _s(j['font'], 'script'),
        size: _d(j['size'], 110),
        y: _d(j['y'], 0.3),
        angle: _d(j['angle'], 55),
        spacing: _d(j['sp'], 1),
        img: _s(j['img']),
        motif: _s(j['motif'], 'marguerite'),
        x: _d(j['x'], 0.5),
        rot: _d(j['rt']),
        flip: _b(j['fl']),
        mod: _i(j['mod']),
        del: _b(j['del']),
      );
  Map<String, dynamic> toJson() =>
      {'page': page, 'type': type, if (rot != 0) 'rt': rot, if (flip) 'fl': true, 'op': opacity, 'vis': visible, 'text': text, 'font': font, 'size': size, 'y': y, 'angle': angle, 'sp': spacing, 'img': img, 'motif': motif, 'x': x, 'mod': mod, 'del': del};
}

/// Une page libre du carnet (journal, dessin, mind map…).
class FreePage {
  String id;
  String title;
  String paper; // dots, grid, lines, plain
  int sheets; // la page continue vers le bas : nombre de feuilles
  String nb; // carnet
  double order;
  int mod;
  bool del;
  FreePage({String? id, this.title = '', this.paper = 'dots', this.sheets = 1, this.nb = 'pages', double? order, int? mod, this.del = false})
      : id = id ?? newId(),
        order = order ?? nowMs().toDouble(),
        mod = mod ?? nowMs();

  factory FreePage.fromJson(Map<String, dynamic> j) =>
      FreePage(id: _s(j['id']), title: _s(j['title']), paper: _s(j['paper'], 'dots'), sheets: _i(j['sh'], 1), nb: _s(j['nb'], 'pages'), order: _d(j['order']), mod: _i(j['mod']), del: _b(j['del']));
  Map<String, dynamic> toJson() => {'id': id, 'title': title, 'paper': paper, 'sh': sheets, 'nb': nb, 'order': order, 'mod': mod, 'del': del};
}

/// L'encre d'une page.
class InkPage {
  String id; // la clé de page
  List<Stroke> strokes;
  List<Fill> fills;
  int mod;
  InkPage({required this.id, List<Stroke>? strokes, List<Fill>? fills, int? mod})
      : strokes = strokes ?? [],
        fills = fills ?? [],
        mod = mod ?? nowMs();

  factory InkPage.fromJson(Map<String, dynamic> j) => InkPage(
        id: _s(j['id']),
        strokes: _strokes(j),
        fills: j['f'] is List ? (j['f'] as List).map((e) => Fill.fromJson(Map<String, dynamic>.from(e as Map))).toList() : [],
        mod: _i(j['mod']),
      );

  static List<Stroke> _strokes(Map<String, dynamic> j) {
    final clips = [if (j['k'] is List) for (final r in j['k'] as List) Fill(color: 0, runs: [for (final v in r as List) (v as num).toInt()])];
    return [
      if (j['s'] is List)
        for (final e in j['s'] as List)
          () {
            final m = Map<String, dynamic>.from(e as Map);
            final s = Stroke.fromJson(m);
            final k = m['m'];
            if (k is int && k >= 0 && k < clips.length) {
              s.clip = clips[k];
              if (m['mt'] is List && (m['mt'] as List).length == 4) s.ct = [for (final v in m['mt'] as List) (v as num).toDouble()];
            }
            return s;
          }(),
    ];
  }

  /// Les formes qui retiennent des traits sont écrites une seule fois, à part (« k »).
  Map<String, dynamic> toJson() {
    final clips = <Fill>[];
    int at(Fill f) {
      final i = clips.indexWhere((x) => identical(x, f));
      if (i >= 0) return i;
      clips.add(f);
      return clips.length - 1;
    }

    final s = [
      for (final e in strokes) {...e.toJson(), if (e.clip != null) 'm': at(e.clip!), if (e.clip != null && e.ct != Stroke.still) 'mt': e.ct},
    ];
    return {'id': id, 's': s, if (clips.isNotEmpty) 'k': [for (final c in clips) c.runs], 'f': fills.map((e) => e.toJson()).toList(), 'mod': mod};
  }
}

/// Une zone remplie au pot de peinture : des segments horizontaux (y, x0, x1).
class Fill {
  int color;
  List<int> runs;
  String tex; // image d'un tissu ('' = couleur unie ; la couleur sert alors en attendant l'image)
  double scale; // taille du motif
  Fill({required this.color, required this.runs, this.tex = '', this.scale = 1});
  factory Fill.fromJson(Map<String, dynamic> j) =>
      Fill(color: _i(j['c'], 0xFFD7A6A8), runs: j['r'] is List ? (j['r'] as List).map((e) => (e as num).toInt()).toList() : [], tex: _s(j['x']), scale: _d(j['k'], 1));
  Map<String, dynamic> toJson() => {'c': color, 'r': runs, if (tex.isNotEmpty) 'x': tex, if (scale != 1) 'k': scale};
  Fill copy() => Fill(color: color, runs: [...runs], tex: tex, scale: scale);

  Rect get box {
    var l = double.infinity, t = double.infinity, r = -double.infinity, b = -double.infinity;
    for (var i = 0; i + 2 < runs.length; i += 3) {
      t = min(t, runs[i].toDouble());
      b = max(b, runs[i] + 1.0);
      l = min(l, runs[i + 1].toDouble());
      r = max(r, runs[i + 2] + 1.0);
    }
    return l > r ? Rect.zero : Rect.fromLTRB(l, t, r, b);
  }

  /// La même couleur versée, agrandie puis déplacée : x × [kx] + [dx], y × [ky] + [dy].
  Fill moved(double kx, double dx, double ky, double dy) {
    final rows = <int, List<int>>{};
    for (var i = 0; i + 2 < runs.length; i += 3) {
      (rows[runs[i]] ??= []).add(i);
    }
    final b = box, out = <int>[];
    for (var y = (b.top * ky + dy).floor(); y < (b.bottom * ky + dy).ceil(); y++) {
      for (final i in rows[((y + .5 - dy) / ky).floor()] ?? const <int>[]) {
        final x0 = (runs[i + 1] * kx + dx).round(), x1 = ((runs[i + 2] + 1) * kx + dx).round() - 1;
        if (x1 >= x0) out.addAll([y, x0, x1]);
      }
    }
    return Fill(color: color, runs: out, tex: tex, scale: scale);
  }

  bool contains(Offset o) {
    final y = o.dy.floor(), x = o.dx;
    for (var i = 0; i + 2 < runs.length; i += 3) {
      if (runs[i] == y && x >= runs[i + 1] && x <= runs[i + 2]) return true;
    }
    return false;
  }
}

/// Un tissu de la tissuthèque. Sa photo est rangée avec les images du carnet (« fab-<id> »).
class Fabric {
  String id;
  String name;
  String size; // « 60 × 40 », « chute », « 1 m »…
  double scale; // taille du tissu
  int color; // couleur moyenne
  String tex; // tissu composé (voir Cloth) ; vide : la photo seule
  double order;
  int mod;
  bool del;
  Fabric({String? id, this.name = '', this.size = '', this.scale = 1, this.color = 0xFFDCCBB1, this.tex = '', double? order, int? mod, this.del = false})
      : id = id ?? newId(),
        order = order ?? nowMs().toDouble(),
        mod = mod ?? nowMs();
  String get img => 'fab-$id';
  String get look => tex.isEmpty ? img : tex;
  Fabric copy() => Fabric(id: id, name: name, size: size, scale: scale, color: color, tex: look, order: order, mod: mod);
  factory Fabric.fromJson(Map<String, dynamic> j) => Fabric(
      id: _s(j['id']), name: _s(j['name']), size: _s(j['size']), scale: _d(j['k'], 1), color: _i(j['c'], 0xFFDCCBB1), tex: _s(j['x']), order: _d(j['order']), mod: _i(j['mod']), del: _b(j['del']));
  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'size': size, 'k': scale, 'c': color, if (tex.isNotEmpty) 'x': tex, 'order': order, 'mod': mod, 'del': del};
}

/// Le papier d'une page (couleur et motif), ou « default ».
class PaperStyle {
  String id;
  int color;
  String pattern; // dots, lines, grid, plain
  int mod;
  PaperStyle({required this.id, this.color = 0, this.pattern = 'dots', int? mod}) : mod = mod ?? nowMs();

  factory PaperStyle.fromJson(Map<String, dynamic> j) => PaperStyle(id: _s(j['id']), color: _i(j['color'], 0), pattern: _s(j['pat'], 'dots'), mod: _i(j['mod']));
  Map<String, dynamic> toJson() => {'id': id, 'color': color, 'pat': pattern, 'mod': mod};
}

/// Modèle de décoration enregistré (favori : un seul élément ; modèle : une page entière).
class DecoTemplate {
  String id;
  String name;
  bool favorite;
  List<Map<String, dynamic>> items;
  int mod;
  bool del;
  DecoTemplate({String? id, required this.name, this.favorite = false, List<Map<String, dynamic>>? items, int? mod, this.del = false})
      : id = id ?? newId(),
        items = items ?? [],
        mod = mod ?? nowMs();

  factory DecoTemplate.fromJson(Map<String, dynamic> j) => DecoTemplate(
        id: _s(j['id']),
        name: _s(j['name']),
        favorite: _b(j['fav']),
        items: j['items'] is List ? (j['items'] as List).map((e) => Map<String, dynamic>.from(e as Map)).toList() : [],
        mod: _i(j['mod']),
        del: _b(j['del']),
      );
  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'fav': favorite, 'items': items, 'mod': mod, 'del': del};
}

class Settings {
  String theme; // rose, sauge, lavande, nuit
  List<int> palette;
  String syncRepo;
  String syncToken;
  int lastSync;
  bool stylusOnly;
  String titleStyle; // elegant, lettering, manuscrit
  double decoLevel; // 0 épuré · 1 doux · 2 kawaii
  String coverTitle, coverSub, coverStyle;
  String mickyTone; // discrete, douce, taquine, coach
  String labelStyle; // étiquettes des jours : tag, washi, souligne, cadre
  Map<String, String> labels; // textes personnalisés (titres, sous-titres…)
  List<String> hidden; // parties masquées
  String groqKey, groqModel; // Micky (local, jamais synchronisé)
  String aiProvider, claudeKey, claudeModel; // groq ou claude
  double mickyCoach; // 0 = amie, 1 = coach
  List<String> mickySees; // ce que Micky voit : tasks, trackers, cycle, journal
  bool signsPostit; // post-it des signes sur les pages du jour
  List<int> customPal; // ma palette : papier, encre, accent, accent 2, couverture
  List<Map<String, dynamic>> bmCats; // mon code couleur des marque-pages : id, name, color
  String jrnPin; // code du journal (empreinte du code, jamais le code lui-même)
  int mod;

  static const defaultPalette = [0xFF4A3F3C, 0xFFB0707A, 0xFFD7A6A8, 0xFF7E9471, 0xFFA9B8A0, 0xFF8E7BA0, 0xFFC6A26A, 0xFF7C93AE, 0xFFE3B7A0, 0xFFFFFFFF];

  Settings(
      {this.theme = 'rose',
      List<int>? palette,
      this.syncRepo = '',
      this.syncToken = '',
      this.lastSync = 0,
      this.stylusOnly = true,
      this.titleStyle = 'elegant',
      this.decoLevel = 1,
      this.coverTitle = '2026 — 2027',
      this.coverSub = 'thèse, kannada & le reste',
      this.coverStyle = 'rose',
      this.mickyTone = 'taquine',
      this.labelStyle = 'tag',
      Map<String, String>? labels,
      List<String>? hidden,
      this.groqKey = '',
      this.groqModel = 'openai/gpt-oss-120b',
      this.aiProvider = 'groq',
      this.claudeKey = '',
      this.claudeModel = 'claude-haiku-5-5',
      this.mickyCoach = 0.45,
      List<String>? mickySees,
      bool? signsPostit,
      List<int>? customPal,
      List<Map<String, dynamic>>? bmCats,
      String? jrnPin,
      int? mod})
      : labels = labels ?? {},
        mickySees = mickySees ?? ['tasks', 'trackers', 'cycle'],
        signsPostit = signsPostit ?? true,
        customPal = customPal ?? [0xFFFBF7F0, 0xFF4A3F38, 0xFFC07A55, 0xFF9CA88A, 0xFFB79E86],
        bmCats = bmCats ??
            [
              {'id': 'imp', 'name': 'Important', 'color': 0xFFC07A55},
              {'id': 'idee', 'name': 'Idée', 'color': 0xFF9CA88A},
              {'id': 'relire', 'name': 'À relire', 'color': 0xFFC6A26A},
              {'id': 'souv', 'name': 'Souvenir', 'color': 0xFFD9A9A0},
            ],
        jrnPin = jrnPin ?? '',
        hidden = hidden ?? [],
        palette = palette ?? [...defaultPalette],
        mod = mod ?? 0;

  factory Settings.fromJson(Map<String, dynamic> j) => Settings(
        theme: const ['rose', 'sauge', 'lavande', 'nuit', 'automne', 'encre', 'perso'].contains(j['theme']) ? j['theme'] as String : 'rose',
        palette: j['pal'] is List && (j['pal'] as List).length >= 10 ? (j['pal'] as List).map((e) => (e as num).toInt()).toList() : null,
        syncRepo: _s(j['repo']),
        syncToken: _s(j['tok']),
        lastSync: _i(j['last']),
        stylusOnly: j['stylus'] == null ? true : _b(j['stylus']),
        titleStyle: _s(j['ts'], 'elegant'),
        decoLevel: _d(j['deco'], 1),
        coverTitle: _s(j['ct'], '2026 — 2027'),
        coverSub: _s(j['cs'], 'thèse, kannada & le reste'),
        coverStyle: _s(j['cv'], 'rose'),
        mickyTone: _s(j['mt'], 'taquine'),
        labelStyle: _s(j['ls'], 'tag'),
        labels: j['lb'] is Map ? (j['lb'] as Map).map((k, v) => MapEntry('$k', '$v')) : null,
        hidden: j['hd'] is List ? (j['hd'] as List).map((e) => '$e').toList() : null,
        groqKey: _s(j['gk']),
        groqModel: _s(j['gm'], 'openai/gpt-oss-120b'),
        aiProvider: _s(j['ap'], 'groq'),
        claudeKey: _s(j['ck']),
        claudeModel: _s(j['cm'], 'claude-haiku-5-5'),
        mickyCoach: _d(j['mc'], 0.45),
        mickySees: j['ms'] is List ? (j['ms'] as List).map((e) => '$e').toList() : null,
        signsPostit: j['sp'] is bool ? j['sp'] as bool : null,
        customPal: j['cp'] is List ? (j['cp'] as List).map((e) => (e as num).toInt()).toList() : null,
        bmCats: j['bc'] is List ? (j['bc'] as List).whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList() : null,
        jrnPin: j['jp'] is String ? j['jp'] as String : null,
        mod: _i(j['mod']),
      );

  Map<String, dynamic> toJson() => {...syncJson(), 'repo': syncRepo, 'tok': syncToken, 'last': lastSync, 'stylus': stylusOnly, 'gk': groqKey, 'gm': groqModel, 'ap': aiProvider, 'ck': claudeKey, 'cm': claudeModel};

  /// Ce qui se synchronise (pas le jeton ni l'état local).
  Map<String, dynamic> syncJson() => {
        'theme': theme,
        'pal': palette,
        'ts': titleStyle,
        'deco': decoLevel,
        'ct': coverTitle,
        'cs': coverSub,
        'cv': coverStyle,
        'mt': mickyTone,
        'ls': labelStyle,
        'lb': labels,
        'hd': hidden,
        'mc': mickyCoach,
        'ms': mickySees,
        'sp': signsPostit,
        'cp': customPal,
        'bc': bmCats,
        'jp': jrnPin,
        'mod': mod,
      };

  void applySync(Map<String, dynamic> j) {
    final s = Settings.fromJson({...toJson(), ...j});
    theme = s.theme;
    palette = s.palette;
    titleStyle = s.titleStyle;
    decoLevel = s.decoLevel;
    coverTitle = s.coverTitle;
    coverSub = s.coverSub;
    coverStyle = s.coverStyle;
    mickyTone = s.mickyTone;
    labelStyle = s.labelStyle;
    labels = s.labels;
    hidden = s.hidden;
    mickyCoach = s.mickyCoach;
    mickySees = s.mickySees;
    signsPostit = s.signsPostit;
    customPal = s.customPal;
    bmCats = s.bmCats;
    jrnPin = s.jrnPin;
    mod = s.mod;
  }
}
