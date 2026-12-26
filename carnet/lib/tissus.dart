import 'model.dart' show Fabric;

/// Un tissu composé : une matière (ou une photo à moi), une couleur, un motif par-dessus, un degré de transparence.
/// Il s'écrit en une ligne, gardée telle quelle dans chaque zone remplie : tx|matière|couleur|motif|couleur du motif|taille du motif|opacité
class Cloth {
  String base; // une matière de [textures], ou une photo (« fab-… »)
  int color; // 0 : la couleur d'origine de la photo
  String pat; // un motif de [patterns] ('' = uni)
  int patColor;
  double patScale;
  double opacity;
  Cloth({this.base = 'coton', this.color = 0xFFF1E9DB, this.pat = '', this.patColor = 0xFF8FA3B8, this.patScale = 1, this.opacity = 1});

  bool get photo => base.startsWith('fab-');
  bool get plainPhoto => photo && color == 0 && pat.isEmpty && opacity >= 1;

  /// On voit à travers : tulle, voile, dentelle, ou transparence réglée.
  bool get sheer => opacity < .97 || holed;
  bool get holed => const {'tulle', 'mousseline', 'dentelle'}.contains(base);

  static final Map<String, Cloth> _seen = {};
  static String _hex(int c) => c == 0 ? '0' : (c & 0xFFFFFF).toRadixString(16).padLeft(6, '0');
  static int _int(String s) => s == '0' ? 0 : 0xFF000000 | (int.tryParse(s, radix: 16) ?? 0xDCCBB1);

  String get id => plainPhoto ? base : 'tx|$base|${_hex(color)}|$pat|${_hex(patColor)}|${patScale.toStringAsFixed(2)}|${opacity.toStringAsFixed(2)}';
  Cloth copy() => Cloth(base: base, color: color, pat: pat, patColor: patColor, patScale: patScale, opacity: opacity);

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
        patScale: (double.tryParse(p[5]) ?? 1).clamp(.2, 4),
        opacity: (double.tryParse(p[6]) ?? 1).clamp(.05, 1));
  }
}

const textures = [
  ('coton', 'Coton'), ('lin', 'Lin'), ('denim', 'Denim'), ('velours', 'Velours'), ('cotele', 'Côtelé'), ('satin', 'Satin'), ('soie', 'Soie'), ('cuir', 'Cuir'),
  ('maille', 'Maille'), ('bouclette', 'Bouclette'), ('matelasse', 'Matelassé'), ('feutrine', 'Feutrine'), ('fourrure', 'Fourrure'), ('tulle', 'Tulle'), ('mousseline', 'Voile'), ('dentelle', 'Dentelle'), //
];

const patterns = [
  ('vichy', 'Vichy'), ('pois', 'Pois'), ('rayures', 'Rayures'), ('fleurs', 'Fleurs'), ('liberty', 'Petites fleurs'), ('tartan', 'Écossais'), ('feuilles', 'Feuillage'), ('coeurs', 'Cœurs'),
  ('mariniere', 'Marinière'), ('fines', 'Fines rayures'), ('plumetis', 'Plumetis'), ('damier', 'Damier'), ('carreaux', 'Carreaux'), ('chevrons', 'Chevrons'), ('etoiles', 'Étoiles'),
  ('ecailles', 'Écailles'), ('vagues', 'Vagues'), ('leopard', 'Léopard'), ('pdp', 'Pied-de-poule'), //
];

/// Des couleurs de tissu, du blanc au noir.
const dyes = [
  0xFFFFFFFF, 0xFFF1E9DB, 0xFFDCC8A8, 0xFFC9A06A, 0xFFD9A441, 0xFFE07A4B, 0xFFB4584A, 0xFF8E3B46, 0xFFD98FA0, 0xFFEBC4C4, //
  0xFFB9A3C9, 0xFF6E5A8A, 0xFFA9BCC9, 0xFF5E86A8, 0xFF3F5C7F, 0xFF26344D, 0xFFA8B79A, 0xFF7F8E6C, 0xFF4F6F62, 0xFF8A6A50, 0xFF5B4638, 0xFF9A9A9A, 0xFF4A4A4E, 0xFF1F1D20,
];

Fabric _f(String id, String name, String base, int color, [String pat = '', int patColor = 0xFF8FA3B8, double patScale = 1, double opacity = 1]) =>
    Fabric(id: 'std-$id', name: name, color: color, tex: Cloth(base: base, color: color, pat: pat, patColor: patColor, patScale: patScale, opacity: opacity).id, order: 0, mod: 1);

/// Des tissus prêts à l'emploi, toujours là.
final readyFabrics = [
  _f('coton', 'Coton écru', 'coton', 0xFFF1E9DB),
  _f('lin', 'Lin naturel', 'lin', 0xFFDCC8A8),
  _f('jean', 'Jean', 'denim', 0xFF4F6B8C),
  _f('vichy', 'Vichy', 'coton', 0xFFFBF7F0, 'vichy', 0xFFB4584A, .7),
  _f('liberty', 'Petites fleurs', 'coton', 0xFFF6EDE2, 'liberty', 0xFF8E5A74),
  _f('mariniere', 'Marinière', 'maille', 0xFFFAF6EE, 'mariniere', 0xFF26344D, .6),
  _f('velours', 'Velours', 'velours', 0xFF8E3B46),
  _f('cotele', 'Velours côtelé', 'cotele', 0xFF7F8E6C),
  _f('satin', 'Satin', 'satin', 0xFFE3C6B4),
  _f('soie', 'Soie lavée', 'soie', 0xFFB9A3C9),
  _f('tulle', 'Tulle', 'tulle', 0xFFD98FA0),
  _f('voile', 'Voile', 'mousseline', 0xFFA9BCC9),
  _f('dentelle', 'Dentelle', 'dentelle', 0xFFFFFFFF),
  _f('plumetis', 'Plumetis', 'mousseline', 0xFFFFFFFF, 'plumetis', 0xFF26344D, .8),
  _f('maille', 'Maille', 'maille', 0xFFEADCC8),
  _f('bouclette', 'Bouclette', 'bouclette', 0xFFF1E8DA),
  _f('tartan', 'Écossais', 'feutrine', 0xFFC9A06A, 'tartan', 0xFF5B2F2B),
  _f('pdp', 'Pied-de-poule', 'feutrine', 0xFFF1E9DB, 'pdp', 0xFF2A282B, .6),
  _f('cuir', 'Cuir', 'cuir', 0xFFA56A43),
  _f('matelasse', 'Matelassé', 'matelasse', 0xFFD9A441),
  _f('leopard', 'Léopard', 'fourrure', 0xFFD2A878, 'leopard', 0xFF3B2A22, .8),
  _f('feuilles', 'Feuillage', 'lin', 0xFFF1E9DB, 'feuilles', 0xFF4F6F62),
  _f('pois', 'Pois', 'satin', 0xFF26344D, 'pois', 0xFFF1E9DB, .6),
  _f('ecailles', 'Écailles', 'soie', 0xFF4F6F62, 'ecailles', 0xFFDCC8A8, .7),
];
