import 'package:flutter/material.dart';

/// Une ambiance de carnet.
class Pal {
  final String id, name;
  final Color desk, paper, ink, soft, line, dot, acc, acc2, acc3, card, cover, tint;
  final bool dark;
  const Pal(this.id, this.name,
      {required this.desk,
      required this.paper,
      required this.ink,
      required this.soft,
      required this.line,
      required this.dot,
      required this.acc,
      required this.acc2,
      required this.acc3,
      required this.card,
      required this.cover,
      required this.tint,
      this.dark = false});

  static const rose = Pal('rose', 'Rose poudré',
      desk: Color(0xFFEDE4DD),
      paper: Color(0xFFFCF8F3),
      ink: Color(0xFF4A3F3C),
      soft: Color(0xFF8F817C),
      line: Color(0xFFEADFD6),
      dot: Color(0xFFDDD0C6),
      acc: Color(0xFFB0707A),
      acc2: Color(0xFF8FA383),
      acc3: Color(0xFFC6A26A),
      card: Colors.white,
      cover: Color(0xFFD9B8B4),
      tint: Color(0xFFF1DEDD));
  static const sauge = Pal('sauge', 'Sauge & lin',
      desk: Color(0xFFE6E8DF),
      paper: Color(0xFFFAFAF5),
      ink: Color(0xFF3E4639),
      soft: Color(0xFF7F877A),
      line: Color(0xFFDDE2D5),
      dot: Color(0xFFCCD3C4),
      acc: Color(0xFF5E7254),
      acc2: Color(0xFFC08A72),
      acc3: Color(0xFFC6A26A),
      card: Colors.white,
      cover: Color(0xFFC7CFBC),
      tint: Color(0xFFE6ECDF));
  static const lavande = Pal('lavande', 'Lavande brume',
      desk: Color(0xFFE9E5EE),
      paper: Color(0xFFFBF9FC),
      ink: Color(0xFF443C4E),
      soft: Color(0xFF8A8296),
      line: Color(0xFFE4DEEA),
      dot: Color(0xFFD6CFDF),
      acc: Color(0xFF7D6A92),
      acc2: Color(0xFFC08A96),
      acc3: Color(0xFFC6A26A),
      card: Colors.white,
      cover: Color(0xFFD4CDE2),
      tint: Color(0xFFECE6F2));
  static const nuit = Pal('nuit', 'Nuit douce',
      desk: Color(0xFF1E1B26),
      paper: Color(0xFF2B2735),
      ink: Color(0xFFF1E9E4),
      soft: Color(0xFFA79DB0),
      line: Color(0xFF3E3849),
      dot: Color(0xFF443D51),
      acc: Color(0xFFE3A9AE),
      acc2: Color(0xFFA9BFA4),
      acc3: Color(0xFFE9D3A0),
      card: Color(0xFF36313F),
      cover: Color(0xFF4A4258),
      tint: Color(0xFF3B3446),
      dark: true);

  static const automne = Pal('automne', 'Automne cosy',
      desk: Color(0xFFE8DFD3),
      paper: Color(0xFFFBF7F0),
      ink: Color(0xFF4A3F38),
      soft: Color(0xFF9A8B7E),
      line: Color(0xFFE4D8C8),
      dot: Color(0xFFD9CBB8),
      acc: Color(0xFFC07A55),
      acc2: Color(0xFF9CA88A),
      acc3: Color(0xFFC6A26A),
      card: Color(0xFFFFFDF9),
      cover: Color(0xFFB79E86),
      tint: Color(0xFFF2DFD1));
  static const encre = Pal('encre', 'Encre & papier',
      desk: Color(0xFFE6E4E0),
      paper: Color(0xFFFDFCFA),
      ink: Color(0xFF26231F),
      soft: Color(0xFF85807A),
      line: Color(0xFFE2DFDA),
      dot: Color(0xFFD2CEC8),
      acc: Color(0xFF3A3632),
      acc2: Color(0xFF8C8780),
      acc3: Color(0xFFB59A62),
      card: Colors.white,
      cover: Color(0xFF3A3632),
      tint: Color(0xFFEFEDE9));

  static const all = [automne, rose, sauge, lavande, encre, nuit];
  static Pal byId(String id) => id == 'perso' ? gCustomPal : all.firstWhere((p) => p.id == id, orElse: () => rose);

  /// Ma palette : 5 couleurs choisies (papier, encre, accent, accent 2, couverture), le reste en découle.
  static Pal custom(List<int> c) {
    Color at(int i, int def) => Color(i < c.length ? c[i] : def);
    final paper = at(0, 0xFFFBF7F0), ink = at(1, 0xFF4A3F38), acc = at(2, 0xFFC07A55), acc2 = at(3, 0xFF9CA88A), cover = at(4, 0xFFB79E86);
    final dark = paper.computeLuminance() < 0.35;
    Color mix(Color a, Color b, double t) => Color.lerp(a, b, t)!;
    return Pal('perso', 'Ma palette',
        desk: mix(paper, cover, .22),
        paper: paper,
        ink: ink,
        soft: mix(ink, paper, .45),
        line: mix(paper, ink, .1),
        dot: mix(paper, ink, .18),
        acc: acc,
        acc2: acc2,
        acc3: const Color(0xFFC6A26A),
        card: dark ? mix(paper, Colors.white, .06) : mix(paper, Colors.white, .6),
        cover: cover,
        tint: mix(paper, acc, .18),
        dark: dark);
  }

  List<Color> get tabs => id == 'automne'
      ? const [Color(0xFFE7D7C1), Color(0xFFE3E6D6), Color(0xFFF2DFD1), Color(0xFFF3E1DC), Color(0xFFF1E8DB), Color(0xFFE6DDE6), Color(0xFFD9CBB8)]
      : id == 'encre'
          ? const [Color(0xFFE8E6E2), Color(0xFFDCD9D4), Color(0xFFEFEDE9), Color(0xFFD2CEC8), Color(0xFFE2DFDA), Color(0xFFF3F1EE), Color(0xFFCFCAC3)]
          : id == 'perso'
              ? [
                  for (final t in [.25, .35, .3, .4, .2, .45, .32]) Color.lerp(paper, [acc, acc2, cover, acc, acc2, cover, acc][(t * 100).round() % 7], t)!,
                ]
              : dark
      ? const [Color(0xFF6E5F6C), Color(0xFF6B6250), Color(0xFF55644F), Color(0xFF7A5A63), Color(0xFF5E557A), Color(0xFF4E6466), Color(0xFF6E5466)]
      : const [Color(0xFFE2D2C8), Color(0xFFECE0C4), Color(0xFFCFDCCB), Color(0xFFDDB3B6), Color(0xFFD4CDE2), Color(0xFFC9D9D6), Color(0xFFE5CAD3)];
}

/// Ma palette (mise à jour depuis les réglages).
Pal gCustomPal = Pal.custom(const []);

const coverStyles = {
  'rose': Color(0xFFD9B8B4),
  'sauge': Color(0xFFC7CFBC),
  'lavande': Color(0xFFD4CDE2),
  'cuir': Color(0xFF8C6F62),
  'nuit': Color(0xFF2B2735),
  'vichy': Color(0xFFF1DEDD),
};

/// Style des titres, choisi dans « Mon style ».
String gTitleStyle = 'elegant';

TextStyle hand(double size, Color c, {FontWeight w = FontWeight.w400}) => TextStyle(fontFamily: 'PatrickHand', fontSize: size * 0.86, color: c, height: 1.2);
TextStyle script(double size, Color c) => TextStyle(fontFamily: 'DancingScript', fontSize: size, color: c, fontWeight: FontWeight.w600, height: 1.05);
TextStyle titleFont(double size, Color c) {
  switch (gTitleStyle) {
    case 'lettering':
      return TextStyle(fontFamily: 'DancingScript', fontSize: size * 1.05, color: c, fontWeight: FontWeight.w700, height: 1.05);
    case 'manuscrit':
      return TextStyle(fontFamily: 'PatrickHand', fontSize: size * 0.95, color: c, height: 1.1);
    default:
      return TextStyle(fontFamily: 'Cormorant', fontSize: size * 1.12, color: c, fontWeight: FontWeight.w500, fontStyle: FontStyle.italic, height: 1.0);
  }
}

TextStyle body(double size, Color c, {FontWeight w = FontWeight.w700}) => TextStyle(fontFamily: 'Nunito', fontSize: size, color: c, fontWeight: w);

/// Petit libellé en capitales (« CE QUI COMPTE »).
class Label extends StatelessWidget {
  final String text;
  final Color color;
  const Label(this.text, this.color, {super.key});
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 14, bottom: 4),
        child: Text(text.toUpperCase(), style: body(10.5, color, w: FontWeight.w800).copyWith(letterSpacing: 2.2)),
      );
}

const stickerEmojis = {
  'Nature': ['🌿', '🍂', '🌸', '🌼', '🌻', '🍄', '🌙', '☀️', '⭐', '✨', '☁️', '🌈', '❄️', '🌊'],
  'Papeterie': ['📌', '📎', '✏️', '🖋️', '📚', '📖', '🗒️', '✂️', '🔖', '💌', '🎀', '🧷'],
  'Douceurs': ['☕', '🍵', '🍪', '🧁', '🍓', '🍋', '🥐', '🍫', '🕯️', '🧸', '🎈', '💐'],
  'Humeurs': ['💛', '🧡', '💜', '💚', '🩵', '❤️', '😊', '🥹', '😴', '🤓', '😌', '🔥'],
  'Chats': ['🐈', '🐱', '😺', '😸', '😻', '🐾', '🧶', '🐟', '🐭', '🦋', '🐞', '🐝'],
};

const washiPatterns = ['stripes', 'dots', 'fleurs', 'coeurs', 'vichy', 'feuilles', 'etoiles', 'lignes', 'kraft', 'grid', 'solid', 'zigzag', 'check'];
const washiNames = {
  'stripes': 'Rayures',
  'dots': 'Pois',
  'fleurs': 'Petites fleurs',
  'coeurs': 'Cœurs',
  'vichy': 'Vichy',
  'feuilles': 'Feuillage',
  'etoiles': 'Étoiles',
  'lignes': 'Galon',
  'kraft': 'Couture',
  'grid': 'Quadrillé',
  'solid': 'Uni',
  'zigzag': 'Zigzag',
  'check': 'Damier',
};
const framePatterns = ['solid', 'dashed', 'double', 'rounded', 'washitop', 'arch', 'tag', 'bubble', 'polaroid', 'corners'];
const frameNames = {
  'solid': 'Trait',
  'washitop': 'Washi',
  'arch': 'Arche',
  'dashed': 'Pointillés',
  'double': 'Double',
  'rounded': 'Arrondi',
  'tag': 'Étiquette',
  'bubble': 'Bulle',
  'polaroid': 'Polaroïd',
  'corners': 'Coins photo',
};

const colorChoices = [
  0xFF4A3F3C, 0xFF8F817C, 0xFFFFFFFF, 0xFF000000,
  0xFFB0707A, 0xFFD7A6A8, 0xFFF1DEDD, 0xFFE3B7A0,
  0xFFC6A26A, 0xFFE9D3A0, 0xFFF4ECE1, 0xFFC08A72,
  0xFF5E7254, 0xFF8FA383, 0xFFA9B8A0, 0xFFE3E9DD,
  0xFF7C93AE, 0xFFA9BCD3, 0xFFDDE5EF, 0xFF6E8E8E,
  0xFF7D6A92, 0xFFB9A7C2, 0xFFECE5F0, 0xFFFCF8F3,
];

const paperColors = [0xFFFCF8F3, 0xFFFFFFFF, 0xFFFAFAF5, 0xFFFBF9FC, 0xFFF4ECE1, 0xFFF1DEDD, 0xFFE6ECDF, 0xFFD8C3A5, 0xFF2B2735, 0xFF22303A];
