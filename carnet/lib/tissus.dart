import 'model.dart' show Fabric;

/// Un tissu composé : une matière (ou une photo à moi), une couleur, un motif par-dessus, un degré de transparence.
/// Il s'écrit en une ligne, gardée telle quelle dans chaque zone remplie : tx|matière|couleur|motif|couleur du motif|taille du motif|opacité|feuillage|cœurs
class Cloth {
  String base; // une matière de [textures], ou une photo (« fab-… »)
  int color; // 0 : la couleur d'origine de la photo
  String pat; // un motif de [patterns] ('' = uni)
  int patColor, leaf, heart; // les encres du motif : principale, feuillage, cœurs et détails
  double patScale;
  double opacity;
  Cloth({this.base = 'coton', this.color = 0xFFF1E9DB, this.pat = '', this.patColor = 0xFF8FA3B8, this.leaf = 0xFF7F8E6C, this.heart = 0xFFD9A441, this.patScale = 1, this.opacity = 1});

  bool get photo => base.startsWith('fab-');
  bool get plainPhoto => photo && color == 0 && pat.isEmpty && opacity >= 1;

  /// On voit à travers : tulle, voile, dentelle, ou transparence réglée.
  bool get sheer => opacity < .97 || holed;
  bool get holed => const {'tulle', 'tullebrode', 'mousseline', 'organza', 'dentelle', 'guipure', 'broderie', 'resille'}.contains(base);

  /// Sur un voile ou un tulle, le motif est brodé : il reste bien visible.
  bool get stitched => const {'tulle', 'tullebrode', 'mousseline', 'organza'}.contains(base);

  static final Map<String, Cloth> _seen = {};
  static String _hex(int c) => c == 0 ? '0' : (c & 0xFFFFFF).toRadixString(16).padLeft(6, '0');
  static int _int(String s) => s == '0' ? 0 : 0xFF000000 | (int.tryParse(s, radix: 16) ?? 0xDCCBB1);

  String get id => plainPhoto ? base : 'tx|$base|${_hex(color)}|$pat|${_hex(patColor)}|${patScale.toStringAsFixed(2)}|${opacity.toStringAsFixed(2)}${pat.isEmpty ? '' : '|${_hex(leaf)}|${_hex(heart)}'}';
  Cloth copy() => Cloth(base: base, color: color, pat: pat, patColor: patColor, leaf: leaf, heart: heart, patScale: patScale, opacity: opacity);

  /// À lire seulement : la même recette rend le même objet. Pour la modifier, passer par [copy].
  static Cloth of(String tex) => _seen[tex] ??= _parse(tex);
  static Cloth _parse(String tex) {
    final p = tex.split('|');
    if (p.length < 7 || p[0] != 'tx') return Cloth(base: tex, color: 0);
    return Cloth(
        base: p[1],
        color: _int(p[2]),
        pat: p[3],
        patColor: _int(p[4]),
        leaf: p.length > 7 ? _int(p[7]) : 0xFF7F8E6C,
        heart: p.length > 8 ? _int(p[8]) : 0xFFD9A441,
        patScale: (double.tryParse(p[5]) ?? 1).clamp(.2, 4),
        opacity: (double.tryParse(p[6]) ?? 1).clamp(.05, 1));
  }
}

/// « uni » : la couleur seule, sans matière.
const textures = [
  ('uni', 'Uni'), ('coton', 'Coton'), ('lin', 'Lin'), ('denim', 'Denim'), ('tulle', 'Tulle'), ('tullebrode', 'Tulle brodé'), ('dentelle', 'Dentelle'), ('guipure', 'Guipure'),
  ('broderie', 'Broderie anglaise'), ('mousseline', 'Voile'), ('organza', 'Organza'), ('resille', 'Résille'), ('satin', 'Satin'), ('soie', 'Soie'), ('velours', 'Velours'), ('cotele', 'Côtelé'),
  ('maille', 'Maille'), ('bouclette', 'Bouclette'), ('matelasse', 'Matelassé'), ('feutrine', 'Feutrine'), ('fourrure', 'Fourrure'), ('cuir', 'Cuir'), ('paillettes', 'Paillettes'), //
];

/// (clé, nom, encres) : un motif a jusqu'à trois couleurs, chacune réglable.
const _flower = ['Fleurs', 'Feuilles', 'Cœurs'];
const patterns = [
  ('roses', 'Roses', ['Fleurs', 'Feuilles']), ('liberty', 'Petites fleurs', _flower), ('pivoines', 'Pivoines', _flower), ('fleurs', 'Fleurettes', _flower), //
  ('marguerites', 'Marguerites', _flower), ('coquelicots', 'Coquelicots', _flower), ('champetre', 'Champêtre', _flower), ('cerisier', 'Cerisier', ['Fleurs', 'Branches', 'Cœurs']),
  ('indienne', 'Indienne', _flower), ('bouquets', 'Bouquets', ['Fleurs', 'Feuilles', 'Rubans']), ('tulipes', 'Tulipes', ['Fleurs', 'Feuilles']), ('lavande', 'Lavande', ['Fleurs', 'Feuilles']),
  ('tropical', 'Tropical', _flower), ('feuilles', 'Feuillage', ['Motif']), ('cerises', 'Cerises', ['Fruits', 'Feuilles']), ('citrons', 'Citrons', ['Fruits', 'Feuilles']),
  ('papillons', 'Papillons', ['Ailes', 'Corps', 'Points']), ('vichy', 'Vichy', ['Motif']), ('pois', 'Pois', ['Motif']), ('plumetis', 'Plumetis', ['Motif']),
  ('rayures', 'Rayures', ['Motif']), ('fines', 'Fines rayures', ['Motif']), ('mariniere', 'Marinière', ['Motif']), ('tartan', 'Écossais', ['Motif']),
  ('losanges', 'Losanges', ['Losanges', 'Losanges 2', 'Lignes']), ('damier', 'Damier', ['Motif']), ('carreaux', 'Carreaux', ['Motif']), ('pdp', 'Pied-de-poule', ['Motif']),
  ('chevrons', 'Chevrons', ['Motif']), ('eventails', 'Éventails', ['Lignes', 'Cœurs']), ('ecailles', 'Écailles', ['Motif']), ('vagues', 'Vagues', ['Motif']),
  ('coeurs', 'Cœurs', ['Motif']), ('etoiles', 'Étoiles', ['Motif']), ('terrazzo', 'Terrazzo', ['Couleur 1', 'Couleur 2', 'Couleur 3']), ('leopard', 'Léopard', ['Motif']), ('zebre', 'Zèbre', ['Motif']), //
];
final Map<String, List<String>> patternInks = {for (final p in patterns) p.$1: p.$3};
String textureName(String k) => textures.where((t) => t.$1 == k).firstOrNull?.$2 ?? 'Ma photo';
String patternName(String k) => patterns.where((t) => t.$1 == k).firstOrNull?.$2 ?? '';

/// Des couleurs de tissu, du blanc au noir.
const dyes = [
  0xFFFFFFFF, 0xFFF1E9DB, 0xFFDCC8A8, 0xFFC9A06A, 0xFFD9A441, 0xFFE07A4B, 0xFFB4584A, 0xFF8E3B46, 0xFFD98FA0, 0xFFEBC4C4, //
  0xFFB9A3C9, 0xFF6E5A8A, 0xFFA9BCC9, 0xFF5E86A8, 0xFF3F5C7F, 0xFF26344D, 0xFFA8B79A, 0xFF7F8E6C, 0xFF4F6F62, 0xFF8A6A50, 0xFF5B4638, 0xFF9A9A9A, 0xFF4A4A4E, 0xFF1F1D20,
];

Fabric _f(String id, String name, String base, int color, [String pat = '', int patColor = 0xFF8FA3B8, double patScale = 1, int leaf = 0xFF7F8E6C, int heart = 0xFFD9A441]) =>
    Fabric(id: 'std-$id', name: name, color: color, tex: Cloth(base: base, color: color, pat: pat, patColor: patColor, patScale: patScale, leaf: leaf, heart: heart).id, order: 0, mod: 1);

/// Des tissus prêts à l'emploi, rangés par famille.
final readyGroups = [
  ('Fleuris', [
    _f('roses', 'Roses', 'coton', 0xFFFBF3E9, 'roses', 0xFFC25B6A, 1, 0xFF7C9270),
    _f('liberty', 'Petites fleurs', 'coton', 0xFFF6EDE2, 'liberty', 0xFFB4584A, 1, 0xFF7F8E6C),
    _f('nuit', 'Fleurs de nuit', 'satin', 0xFF26344D, 'pivoines', 0xFFE7A9B0, 1, 0xFF7FA08F, 0xFFF3D98C),
    _f('pivoines', 'Pivoines', 'coton', 0xFFFDF8F4, 'pivoines', 0xFFE28C9B, 1, 0xFF8FA585),
    _f('marguerites', 'Marguerites', 'lin', 0xFFA9BCC9, 'marguerites', 0xFFFFFFFF, .9, 0xFF6E8B74, 0xFFE0A93B),
    _f('champetre', 'Champêtre', 'coton', 0xFFF4ECDD, 'champetre', 0xFF8C6AA0, 1, 0xFF7F8E6C, 0xFFD9A441),
    _f('coquelicots', 'Coquelicots', 'coton', 0xFFF8F1E6, 'coquelicots', 0xFFD0503C, 1, 0xFF6F8562, 0xFF2F2A2C),
    _f('cerisier', 'Cerisier', 'soie', 0xFFBFD0D2, 'cerisier', 0xFFFBE3E6, 1, 0xFF6B5146, 0xFFD98FA0),
    _f('indienne', 'Indienne', 'coton', 0xFFF1E3C8, 'indienne', 0xFFB4584A, 1, 0xFF4F6F62, 0xFFD9A441),
    _f('bouquets', 'Bouquets', 'coton', 0xFFEBC4C4, 'bouquets', 0xFFFFFFFF, .9, 0xFF7F8E6C, 0xFFB4584A),
    _f('tulipes', 'Tulipes', 'coton', 0xFFFBF6EC, 'tulipes', 0xFFD9A441, .9, 0xFF7F9A84),
    _f('lavande', 'Lavande', 'coton', 0xFFF1E9DB, 'lavande', 0xFF8878B0, 1, 0xFF8C9A78),
    _f('tropical', 'Tropical', 'coton', 0xFFF4EFE4, 'tropical', 0xFFE07A6B, 1, 0xFF3F6B57, 0xFFF1C65B),
    _f('fleurettes', 'Fleurettes', 'velours', 0xFF4F6F62, 'fleurs', 0xFFF1E9DB, .8, 0xFF9BB39B, 0xFFD9A441),
  ]),
  ('Dentelles', [ // et tulles, voiles, organza
    _f('tulle', 'Tulle', 'tulle', 0xFFE7A3B2),
    _f('tullebrode', 'Tulle brodé', 'tullebrode', 0xFFFFFFFF),
    _f('tullefleuri', 'Tulle fleuri', 'tulle', 0xFFF6DDE0, 'fleurs', 0xFFD9788A, .9, 0xFF8FA585, 0xFFF1D27A),
    _f('tullepois', 'Tulle à pois', 'tulle', 0xFF1F1D20, 'plumetis', 0xFF1F1D20, .8),
    _f('dentelle', 'Dentelle', 'dentelle', 0xFFFFFFFF),
    _f('dentellenoire', 'Dentelle noire', 'dentelle', 0xFF1F1D20),
    _f('guipure', 'Guipure', 'guipure', 0xFFF6EDDD),
    _f('broderie', 'Broderie anglaise', 'broderie', 0xFFFFFFFF),
    _f('voile', 'Voile', 'mousseline', 0xFFA9BCC9),
    _f('plumetis', 'Plumetis', 'mousseline', 0xFFFFFFFF, 'plumetis', 0xFFFFFFFF, .8),
    _f('voilefleuri', 'Voile fleuri', 'mousseline', 0xFFFBEFE6, 'liberty', 0xFFC9798A, 1, 0xFF93A588, 0xFFE3B65A),
    _f('organza', 'Organza', 'organza', 0xFFD9C2E2),
    _f('resille', 'Résille', 'resille', 0xFF2A282B),
  ]),
  ('Matières', [
    _f('coton', 'Coton écru', 'coton', 0xFFF1E9DB),
    _f('lin', 'Lin naturel', 'lin', 0xFFDCC8A8),
    _f('jean', 'Jean', 'denim', 0xFF4F6B8C),
    _f('velours', 'Velours', 'velours', 0xFF8E3B46),
    _f('cotele', 'Velours côtelé', 'cotele', 0xFF7F8E6C),
    _f('satin', 'Satin', 'satin', 0xFFE3C6B4),
    _f('soie', 'Soie lavée', 'soie', 0xFFB9A3C9),
    _f('maille', 'Maille', 'maille', 0xFFEADCC8),
    _f('bouclette', 'Bouclette', 'bouclette', 0xFFF1E8DA),
    _f('matelasse', 'Matelassé', 'matelasse', 0xFFD9A441),
    _f('cuir', 'Cuir', 'cuir', 0xFFA56A43),
    _f('paillettes', 'Paillettes', 'paillettes', 0xFFD9A85A),
  ]),
  ('Motifs', [
    _f('vichy', 'Vichy', 'coton', 0xFFFBF7F0, 'vichy', 0xFFB4584A, .7),
    _f('mariniere', 'Marinière', 'maille', 0xFFFAF6EE, 'mariniere', 0xFF26344D, .6),
    _f('pois', 'Pois', 'satin', 0xFF26344D, 'pois', 0xFFF1E9DB, .6),
    _f('tartan', 'Écossais', 'feutrine', 0xFFC9A06A, 'tartan', 0xFF5B2F2B),
    _f('losanges', 'Losanges', 'maille', 0xFFF1E9DB, 'losanges', 0xFF7F8E6C, .7, 0xFF8E3B46, 0xFFF1E9DB),
    _f('pdp', 'Pied-de-poule', 'feutrine', 0xFFF1E9DB, 'pdp', 0xFF2A282B, .6),
    _f('cerises', 'Cerises', 'coton', 0xFFFDF6EE, 'cerises', 0xFFC63B45, .8, 0xFF6F8562),
    _f('citrons', 'Citrons', 'lin', 0xFFF6F1E4, 'citrons', 0xFFE8B93C, .9, 0xFF6F8F6A),
    _f('papillons', 'Papillons', 'soie', 0xFFE9DFEE, 'papillons', 0xFF8C6AA0, .9, 0xFF4A4A4E, 0xFFF1C65B),
    _f('eventails', 'Éventails', 'satin', 0xFF4F6F62, 'eventails', 0xFFE3C98C, .7, 0xFFE3C98C),
    _f('feuilles', 'Feuillage', 'lin', 0xFFF1E9DB, 'feuilles', 0xFF4F6F62),
    _f('terrazzo', 'Terrazzo', 'coton', 0xFFF6F1EA, 'terrazzo', 0xFFD98F7A, .8, 0xFF7F9A94, 0xFFD9A441),
    _f('leopard', 'Léopard', 'fourrure', 0xFFD2A878, 'leopard', 0xFF3B2A22, .8),
    _f('zebre', 'Zèbre', 'velours', 0xFFF6F0E6, 'zebre', 0xFF2A282B, .9),
  ]),
];
final readyFabrics = [for (final g in readyGroups) ...g.$2];
