import 'dart:math';

import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../core/feasts.dart';
import '../data/app_state.dart';
import 'theme.dart';

/// What runs along the rows of crests, drawn to their number and to the page's width.
enum RowDecor {
  none,
  trail,
  garland,
  tracks,
  strings,
  bowTies,
  crowns,
  crepes,
  digits,
  planets,
  hearts,
  sprouts,
  meteors,
  stems,
  stitches,
  rails,
  footprints,
  poppies,
}

/// Where the small things of a dress are scattered: between the crests of a row, at its sides.
enum Scatter { between, sides, both }

/// A hill of the scene at the foot of the page: its [color], and how far under the scene's top it
/// meets both sides, where it goes on level to the edges of a wider page.
typedef Hill = ({Color color, double top});

/// How the home page dresses for a [Feast]: the same on a light and on a dark device.
class HomeDress {
  const HomeDress._(
    this.feast, {
    required this.ground,
    this.dark = false,
    this.ink,
    this.soft,
    this.line,
    required this.hello,
    required this.wish,
    this.header,
    this.strip,
    required this.scattered,
    this.scatter = Scatter.both,
    this.scatterSize = const Size.square(32),
    this.rows = RowDecor.none,
    this.upsideDown = false,
    required this.sceneHeight,
    required this.hills,
  });

  final Feast feast;
  final Color ground;
  final bool dark;
  final Color? ink;
  final Color? soft;
  final Color? line;

  /// Before the member's name.
  final String hello;

  /// Under the greeting, « {year} » standing for the year and « {animal} » for whose year the
  /// Chinese one that starts in it is.
  final String wish;

  /// The size of the ornament beside the greeting, of a dress that has one.
  final Size? header;

  /// The size of what repeats under the bar, of a dress that has it.
  final Size? strip;

  /// How many small things the dress has to scatter.
  final int scattered;
  final Scatter scatter;
  final Size scatterSize;
  final RowDecor rows;

  /// The crests stand on their heads.
  final bool upsideDown;

  /// Of the scene as drawn, [sceneWidth] wide.
  final double sceneHeight;
  final List<Hill> hills;

  static const sceneWidth = 390.0;

  /// How high the scene stands on a page [width] wide that has the room: as drawn, no larger than
  /// half as big again.
  double sceneHeightOn(double width) =>
      sceneHeight * min(width / sceneWidth, 1.5);

  String asset(String part) => 'assets/home/${feast.name}_$part.svg';

  ThemeData get theme {
    final scheme = schemeOf(dark ? Brightness.dark : Brightness.light);
    return themeOf(
      scheme.copyWith(
        surface: ground,
        onSurface: ink,
        onSurfaceVariant: soft,
        outline: line,
      ),
    );
  }

  /// How the home page dresses today, on a day that has a feast.
  static HomeDress? today(AppState app) => switch (app.feast) {
    null => null,
    final feast => of(feast),
  };

  static HomeDress of(Feast feast) => switch (feast) {
    Feast.paques => const HomeDress._(
      Feast.paques,
      ground: Color(0xFFDCEFF8),
      hello: 'Joyeuses Pâques',
      wish: 'Bonne chasse aux œufs !',
      header: Size(72, 44),
      scattered: 6,
      scatter: Scatter.between,
      rows: RowDecor.trail,
      sceneHeight: 116,
      hills: [
        (color: Color(0xFF8FCF7A), top: 38),
        (color: Color(0xFF46A356), top: 60),
        (color: Color(0xFF2C7A3A), top: 102),
      ],
    ),
    Feast.noel => const HomeDress._(
      Feast.noel,
      ground: Color(0xFF0C1F45),
      dark: true,
      ink: Color(0xFFE8EEF7),
      soft: Color(0xFFB4C6DE),
      line: Color(0xFFCFE0FA),
      hello: 'Joyeux Noël',
      wish: 'Paix et joie à toi et aux tiens.',
      header: Size(48, 48),
      scattered: 3,
      rows: RowDecor.garland,
      sceneHeight: 132,
      hills: [
        (color: Color(0xFFB9CFE8), top: 54),
        (color: Color(0xFFEEF5FB), top: 82),
        (color: Color(0xFFCFDFF0), top: 118),
      ],
    ),
    Feast.nicolas => const HomeDress._(
      Feast.nicolas,
      ground: Color(0xFF2B1D52),
      dark: true,
      ink: Color(0xFFEDE8F7),
      soft: Color(0xFFC6BCE0),
      line: Color(0xFFD9D0F0),
      hello: 'Bonne Saint-Nicolas',
      wish: 'As-tu été sage cette année ?',
      header: Size(44, 44),
      scattered: 6,
      sceneHeight: 118,
      hills: [(color: Color(0xFF160D2E), top: 72)],
    ),
    Feast.scoutisme => const HomeDress._(
      Feast.scoutisme,
      ground: Color(0xFFE8F4E4),
      hello: 'Bonne fête du scoutisme',
      wish: 'Aujourd’hui, on porte son foulard !',
      scattered: 6,
      sceneHeight: 140,
      hills: [
        (color: Color(0xFF8FCF7A), top: 60),
        (color: Color(0xFF46A356), top: 88),
        (color: Color(0xFF2C7A3A), top: 126),
      ],
    ),
    Feast.printemps => const HomeDress._(
      Feast.printemps,
      ground: Color(0xFFEEF7E2),
      hello: 'Bon printemps',
      wish: 'Les hirondelles sont de retour… et les shorts aussi 😉',
      strip: Size(390, 44),
      scattered: 6,
      sceneHeight: 116,
      hills: [
        (color: Color(0xFFB5E0A0), top: 46),
        (color: Color(0xFF8FCF7A), top: 72),
        (color: Color(0xFF46A356), top: 100),
      ],
    ),
    Feast.ete => const HomeDress._(
      Feast.ete,
      ground: Color(0xFFDFF1FA),
      hello: 'Bon été',
      wish: 'Sors la crème solaire et le chapeau.',
      header: Size(56, 56),
      scattered: 4,
      sceneHeight: 136,
      hills: [
        (color: Color(0xFF8FCF7A), top: 54),
        (color: Color(0xFF6BB7DD), top: 80),
        (color: Color(0xFF4A9FCA), top: 96),
      ],
    ),
    Feast.automne => const HomeDress._(
      Feast.automne,
      ground: Color(0xFFF4EFE4),
      hello: 'Bon automne',
      wish: 'Les feuilles tombent, les réunions reprennent.',
      scattered: 5,
      sceneHeight: 134,
      hills: [(color: Color(0xFFC98F3C), top: 112)],
    ),
    Feast.hiver => const HomeDress._(
      Feast.hiver,
      ground: Color(0xFFECE8F6),
      hello: 'Bon hiver',
      wish: 'Qui est passé par ici cette nuit ?',
      strip: Size(264, 46),
      scattered: 2,
      scatter: Scatter.between,
      rows: RowDecor.tracks,
      sceneHeight: 142,
      hills: [
        (color: Color(0xFFD9D2EE), top: 64),
        (color: Color(0xFFF7F5FC), top: 92),
        (color: Color(0xFFD9D2EE), top: 130),
      ],
    ),
    Feast.anniversaire => const HomeDress._(
      Feast.anniversaire,
      ground: Color(0xFFE6F3FB),
      hello: 'Bon anniversaire',
      wish: 'Toute la 99e te souhaite une belle journée.',
      header: Size(30, 56),
      scattered: 4,
      scatter: Scatter.sides,
      scatterSize: Size(28, 60),
      rows: RowDecor.strings,
      sceneHeight: 84,
      hills: [(color: Color(0xFF8FCF7A), top: 62)],
    ),
    Feast.sylvestre => const HomeDress._(
      Feast.sylvestre,
      ground: Color(0xFF101A3A),
      dark: true,
      ink: Color(0xFFE8EEF7),
      soft: Color(0xFFB9C4E0),
      line: Color(0xFFFFC94F),
      hello: 'Bon réveillon',
      wish: 'Merci pour tout ce que tu as donné cette année.',
      scattered: 4,
      rows: RowDecor.bowTies,
      sceneHeight: 140,
      hills: [(color: Color(0xFF070C20), top: 124)],
    ),
    Feast.nouvelAn => const HomeDress._(
      Feast.nouvelAn,
      ground: Color(0xFFFFEEE0),
      hello: 'Bonne année',
      wish: 'Cap sur {year} !',
      scattered: 3,
      sceneHeight: 124,
      hills: [
        (color: Color(0xFFDFEAF5), top: 78),
        (color: Color(0xFFFFFFFF), top: 104),
        (color: Color(0xFFDFEAF5), top: 118),
      ],
    ),
    Feast.epiphanie => const HomeDress._(
      Feast.epiphanie,
      ground: Color(0xFFFFF1DC),
      hello: 'Bonne fête des Rois',
      wish: 'Qui aura la fève cette année ?',
      scattered: 6,
      rows: RowDecor.crowns,
      sceneHeight: 144,
      hills: [
        (color: Color(0xFFFFFFFF), top: 84),
        (color: Color(0xFFC8413A), top: 88),
      ],
    ),
    Feast.carnaval => const HomeDress._(
      Feast.carnaval,
      ground: Color(0xFF2A1245),
      dark: true,
      ink: Color(0xFFF1E8F7),
      soft: Color(0xFFCDB9E0),
      line: Color(0xFFFFD257),
      hello: 'Joyeux Carnaval',
      wish: 'Et toi, en quoi te déguises-tu ?',
      scattered: 6,
      sceneHeight: 130,
      hills: [(color: Color(0xFF190A30), top: 108)],
    ),
    Feast.pi => const HomeDress._(
      Feast.pi,
      ground: Color(0xFF1F4A3A),
      dark: true,
      ink: Color(0xFFF4F1E8),
      soft: Color(0xFFC3D6CB),
      line: Color(0xFFF4F1E8),
      hello: 'Bon jour de π',
      wish: '3,14159 26535… tu connais la suite ?',
      scattered: 6,
      scatter: Scatter.between,
      rows: RowDecor.digits,
      sceneHeight: 130,
      hills: [
        (color: Color(0xFFDCA55C), top: 112),
        (color: Color(0xFFB9773A), top: 116),
      ],
    ),
    Feast.poissonAvril => const HomeDress._(
      Feast.poissonAvril,
      ground: Color(0xFF2F8FC4),
      dark: true,
      ink: Color(0xFFFFFFFF),
      soft: Color(0xFFDDF1FA),
      line: Color(0xFFBFE6F5),
      hello: 'Poisson d’avril',
      wish: 'Aujourd’hui, on nage en plein n’importe quoi.',
      strip: Size(120, 26),
      scattered: 6,
      upsideDown: true,
      sceneHeight: 150,
      hills: [(color: Color(0xFFE9D29A), top: 124)],
    ),
    Feast.quatreMai => const HomeDress._(
      Feast.quatreMai,
      ground: Color(0xFF0B1026),
      dark: true,
      ink: Color(0xFFFFD84D),
      soft: Color(0xFFC9D2EA),
      line: Color(0xFFFFD84D),
      hello: 'Que la Force soit avec toi',
      wish: 'May the 4th be with you.',
      scattered: 6,
      rows: RowDecor.planets,
      sceneHeight: 172,
      hills: [
        (color: Color(0xFFB9773A), top: 124),
        (color: Color(0xFF8A4F33), top: 142),
        (color: Color(0xFF5C3320), top: 160),
      ],
    ),
    Feast.valentin => const HomeDress._(
      Feast.valentin,
      ground: Color(0xFFFDEEF2),
      hello: 'Bonne Saint-Valentin',
      wish: 'La 99e t’aime… et c’est réciproque, on espère.',
      scattered: 6,
      rows: RowDecor.hearts,
      sceneHeight: 140,
      hills: [
        (color: Color(0xFFF9CBD6), top: 70),
        (color: Color(0xFFF4A9BC), top: 100),
        (color: Color(0xFFE98AA4), top: 128),
      ],
    ),
    Feast.vendredi13 => const HomeDress._(
      Feast.vendredi13,
      ground: Color(0xFF1F1B33),
      dark: true,
      ink: Color(0xFFEDE8F7),
      soft: Color(0xFFC6BCE0),
      line: Color(0xFFFFD84D),
      hello: 'Bon vendredi 13',
      wish: 'Un scout n’est pas superstitieux… ça porte malheur.',
      scattered: 6,
      sceneHeight: 146,
      hills: [
        (color: Color(0xFF4B4370), top: 94),
        (color: Color(0xFF3A3358), top: 98),
      ],
    ),
    Feast.terre => const HomeDress._(
      Feast.terre,
      ground: Color(0xFFF3F9E6),
      hello: 'Bon Jour de la Terre',
      wish: 'On n’en a qu’une : prends-en soin.',
      scattered: 6,
      rows: RowDecor.sprouts,
      sceneHeight: 140,
      hills: [
        (color: Color(0xFFCFEAB8), top: 66),
        (color: Color(0xFFA9D98F), top: 98),
        (color: Color(0xFF6BBF62), top: 128),
      ],
    ),
    Feast.camp => const HomeDress._(
      Feast.camp,
      ground: Color(0xFFFFF3E0),
      hello: 'C’est le grand départ',
      wish: 'Bon camp à toute la section !',
      scattered: 6,
      scatter: Scatter.between,
      rows: RowDecor.trail,
      sceneHeight: 140,
      hills: [
        (color: Color(0xFFB5E0A0), top: 62),
        (color: Color(0xFF8FCF7A), top: 94),
        (color: Color(0xFF46A356), top: 128),
      ],
    ),
    Feast.feteNationale => const HomeDress._(
      Feast.feteNationale,
      ground: Color(0xFFFFF7E0),
      hello: 'Bonne fête nationale',
      wish: 'Une frite, une gaufre, et vive la Belgique !',
      strip: Size(450, 38),
      scattered: 6,
      sceneHeight: 144,
      hills: [
        (color: Color(0xFFE3DCD2), top: 118),
        (color: Color(0xFFCFC7BD), top: 121),
      ],
    ),
    Feast.perseides => const HomeDress._(
      Feast.perseides,
      ground: Color(0xFF0B1530),
      dark: true,
      ink: Color(0xFFE8EEF7),
      soft: Color(0xFFB9C4E0),
      line: Color(0xFFFFE9A8),
      hello: 'Belle nuit des Perséides',
      wish: 'Lève les yeux : une étoile filante, un vœu.',
      scattered: 6,
      rows: RowDecor.meteors,
      sceneHeight: 146,
      hills: [
        (color: Color(0xFF123A44), top: 96),
        (color: Color(0xFF0B2A33), top: 122),
      ],
    ),
    Feast.passages => const HomeDress._(
      Feast.passages,
      ground: Color(0xFFFFF3E0),
      hello: 'Bons Passages',
      wish: 'Ce n’est qu’un au revoir…',
      scattered: 6,
      sceneHeight: 146,
      hills: [
        (color: Color(0xFFCFE6A8), top: 64),
        (color: Color(0xFFA9D484), top: 98),
        (color: Color(0xFF7DBF5E), top: 134),
      ],
    ),
    Feast.halloween => const HomeDress._(
      Feast.halloween,
      ground: Color(0xFF1E1233),
      dark: true,
      ink: Color(0xFFF7E8D8),
      soft: Color(0xFFD9BFA6),
      line: Color(0xFFF08A2B),
      hello: 'Joyeux Halloween',
      wish: 'Des bonbons ou un sort ?',
      scattered: 6,
      rows: RowDecor.stems,
      sceneHeight: 150,
      hills: [
        (color: Color(0xFF2A1A47), top: 98),
        (color: Color(0xFF160C28), top: 126),
      ],
    ),
    Feast.pullNoel => const HomeDress._(
      Feast.pullNoel,
      ground: Color(0xFFB3262B),
      dark: true,
      ink: Color(0xFFFFFFFF),
      soft: Color(0xFFF7D9D6),
      line: Color(0xFFFFFFFF),
      hello: 'Sors ton pull de Noël',
      wish: 'Plus il est moche, mieux c’est.',
      strip: Size(60, 22),
      scattered: 6,
      rows: RowDecor.stitches,
      sceneHeight: 120,
      hills: [(color: Color(0xFF9E2620), top: 104)],
    ),
    Feast.premierMai => const HomeDress._(
      Feast.premierMai,
      ground: Color(0xFFE4F1FB),
      hello: 'Bon 1er mai',
      wish: 'Aujourd’hui, même la compta fait relâche.',
      scattered: 6,
      sceneHeight: 144,
      hills: [
        (color: Color(0xFFCFEAB8), top: 70),
        (color: Color(0xFFA9D98F), top: 104),
        (color: Color(0xFF6BBF62), top: 134),
      ],
    ),
    Feast.rail => const HomeDress._(
      Feast.rail,
      ground: Color(0xFFF6EEDD),
      hello: 'En voiture',
      wish: '5 mai 1835 : le premier train du continent quitte Bruxelles.',
      scattered: 6,
      scatter: Scatter.between,
      rows: RowDecor.rails,
      sceneHeight: 140,
      hills: [
        (color: Color(0xFFDFE8B8), top: 66),
        (color: Color(0xFFC2D98F), top: 98),
        (color: Color(0xFFC9B48A), top: 122),
      ],
    ),
    Feast.georges => const HomeDress._(
      Feast.georges,
      ground: Color(0xFFEAF4FB),
      hello: 'Bonne Saint-Georges',
      wish: 'Bonne fête au patron des scouts… et à son dragon.',
      scattered: 6,
      sceneHeight: 146,
      hills: [
        (color: Color(0xFFCFE6A8), top: 66),
        (color: Color(0xFFA9D484), top: 100),
        (color: Color(0xFF7DBF5E), top: 134),
      ],
    ),
    Feast.dinosaures => const HomeDress._(
      Feast.dinosaures,
      ground: Color(0xFFEEF6DF),
      hello: 'Rrrooaar',
      wish: 'Bonne journée mondiale des dinosaures !',
      scattered: 6,
      scatter: Scatter.between,
      rows: RowDecor.footprints,
      sceneHeight: 150,
      hills: [
        (color: Color(0xFFCFE6A8), top: 66),
        (color: Color(0xFFA9D484), top: 100),
        (color: Color(0xFF7DBF5E), top: 138),
      ],
    ),
    Feast.armistice => const HomeDress._(
      Feast.armistice,
      ground: Color(0xFFF5F1E8),
      hello: 'N’oublions pas',
      wish: '11 novembre 1918, 11 heures : les armes se taisent.',
      scattered: 6,
      rows: RowDecor.poppies,
      sceneHeight: 140,
      hills: [
        (color: Color(0xFFD5DFB8), top: 66),
        (color: Color(0xFFB9CC96), top: 96),
        (color: Color(0xFF9DBA7C), top: 122),
      ],
    ),
    Feast.paix => const HomeDress._(
      Feast.paix,
      ground: Color(0xFFFCEFE6),
      hello: 'Bonne journée de la Paix',
      wish: 'Sème la paix autour de toi.',
      strip: Size(150, 40),
      scattered: 6,
      sceneHeight: 146,
      hills: [
        (color: Color(0xFFD9E6B0), top: 72),
        (color: Color(0xFFB9D48A), top: 106),
        (color: Color(0xFF96BB6A), top: 134),
      ],
    ),
    Feast.waterloo => const HomeDress._(
      Feast.waterloo,
      ground: Color(0xFFEAF4FB),
      hello: 'Waterloo, morne plaine',
      wish: '18 juin 1815, à deux pas d’ici.',
      scattered: 6,
      sceneHeight: 146,
      hills: [
        (color: Color(0xFFE6D98A), top: 72),
        (color: Color(0xFFC2D98F), top: 104),
        (color: Color(0xFF96BB6A), top: 134),
      ],
    ),
    Feast.muertos => const HomeDress._(
      Feast.muertos,
      ground: Color(0xFF0F2A3A),
      dark: true,
      ink: Color(0xFFFFF1DC),
      soft: Color(0xFFC9DDE3),
      line: Color(0xFFEF4F8F),
      hello: 'Feliz Día de Muertos',
      wish: 'Aujourd’hui, on fête ceux qu’on n’oublie pas.',
      strip: Size(150, 36),
      scattered: 6,
      sceneHeight: 150,
      hills: [
        (color: Color(0xFF16384A), top: 100),
        (color: Color(0xFF0A1F2C), top: 128),
      ],
    ),
    Feast.patrick => const HomeDress._(
      Feast.patrick,
      ground: Color(0xFF123524),
      dark: true,
      ink: Color(0xFFF1F7E8),
      soft: Color(0xFFBFD9C6),
      line: Color(0xFFFFD23A),
      hello: 'Bonne Saint-Patrick',
      wish: 'Aujourd’hui, tout le monde est un peu irlandais.',
      scattered: 6,
      sceneHeight: 146,
      hills: [
        (color: Color(0xFF1A4A33), top: 98),
        (color: Color(0xFF0F2F20), top: 124),
      ],
    ),
    Feast.nouvelAnChinois => const HomeDress._(
      Feast.nouvelAnChinois,
      ground: Color(0xFFB3202A),
      dark: true,
      ink: Color(0xFFFFF1DC),
      soft: Color(0xFFF7D9C6),
      line: Color(0xFFFFD23A),
      hello: 'Xin nian kuai le',
      wish: 'Voici l’année {animal} !',
      strip: Size(120, 42),
      scattered: 6,
      sceneHeight: 150,
      hills: [
        (color: Color(0xFFFFD23A), top: 126),
        (color: Color(0xFF8F161C), top: 129),
      ],
    ),
    Feast.feteMeres => const HomeDress._(
      Feast.feteMeres,
      ground: Color(0xFFFFF3D6),
      hello: 'C’est la fête des mères',
      wish: 'Un petit-déjeuner au lit, ça compte comme B.A.',
      scattered: 6,
      sceneHeight: 146,
      hills: [
        (color: Color(0xFFFFFFFF), top: 120),
        (color: Color(0xFFF4A9BC), top: 124),
      ],
    ),
    Feast.fetePeres => const HomeDress._(
      Feast.fetePeres,
      ground: Color(0xFFFFEFD9),
      hello: 'C’est la fête des pères',
      wish: 'Une pause dans le blocus pour appeler ton papa ?',
      scattered: 6,
      sceneHeight: 146,
      hills: [
        (color: Color(0xFFE9B77A), top: 76),
        (color: Color(0xFFC9965A), top: 104),
        (color: Color(0xFFA8743C), top: 134),
      ],
    ),
    Feast.chandeleur => const HomeDress._(
      Feast.chandeleur,
      ground: Color(0xFFFFF6D6),
      hello: 'Bonne Chandeleur',
      wish: 'À la Chandeleur, l’hiver se meurt ou prend vigueur.',
      scattered: 6,
      rows: RowDecor.crepes,
      sceneHeight: 150,
      hills: [
        (color: Color(0xFFDCA55C), top: 118),
        (color: Color(0xFFB9773A), top: 123),
      ],
    ),
  };
}

/// What a dress repeats under the bar, from one side of the page to the other: as large as the
/// height it is given.
class HomeStrip extends StatelessWidget {
  const HomeStrip({super.key, required this.dress});

  final HomeDress dress;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (_, box) {
      final height = box.maxHeight;
      final width = dress.strip!.width * height / dress.strip!.height;
      return ClipRect(
        child: OverflowBox(
          maxWidth: double.infinity,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (var i = 0; i < box.maxWidth / width + 1; i++)
                SvgPicture.asset(
                  dress.asset('top'),
                  width: width,
                  height: height,
                  excludeFromSemantics: true,
                ),
            ],
          ),
        ),
      );
    },
  );
}

/// The scene at the foot of the page: in the middle, as large as the height it is given, its hills
/// level from there to the page's edges. [year], for the dress that writes it.
class HomeScene extends StatelessWidget {
  const HomeScene({super.key, required this.dress, required this.year});

  final HomeDress dress;
  final int year;

  @override
  Widget build(BuildContext context) =>
      LayoutBuilder(builder: (_, box) => _sized(box.biggest));

  Widget _sized(Size given) {
    const drawn = HomeDress.sceneWidth;
    final Size(:width, :height) = given;
    final scale = height / dress.sceneHeight;
    // On a board of the signpost, by its middle in the scene as drawn.
    Widget written(String word, Offset middle, double size) => Positioned(
      left: width / 2 + (middle.dx - drawn / 2 - 40) * scale,
      width: 80 * scale,
      top: (middle.dy - size / 2) * scale,
      child: Text(
        word,
        textAlign: TextAlign.center,
        textScaler: TextScaler.noScaling,
        style: TextStyle(
          fontFamily: 'BarlowSemiCondensed',
          fontWeight: FontWeight.w600,
          fontSize: size * scale,
          height: 1,
          color: Colors.white,
        ),
      ),
    );
    return ExcludeSemantics(
      child: SizedBox(
        width: width,
        height: height,
        child: Stack(
          children: [
            Positioned.fill(
              child: CustomPaint(
                painter: _HillsPainter(
                  dress.hills,
                  scale: scale,
                  drawn: drawn * scale,
                ),
              ),
            ),
            Center(
              child: SvgPicture.asset(
                dress.asset('scene'),
                width: drawn * scale,
                height: height,
              ),
            ),
            if (dress.feast == Feast.nouvelAn) ...[
              written('$year', const Offset(309, 68.5), 15),
              written('CAMPS', const Offset(270, 94), 9.6),
            ],
          ],
        ),
      ),
    );
  }
}

class _HillsPainter extends CustomPainter {
  const _HillsPainter(this.hills, {required this.scale, required this.drawn});

  final List<Hill> hills;
  final double scale;

  /// The width of the scene itself, in the middle.
  final double drawn;

  @override
  void paint(Canvas canvas, Size size) {
    final side = (size.width - drawn) / 2;
    if (side <= 0) return;
    for (final hill in hills) {
      final paint = Paint()..color = hill.color;
      final top = hill.top * scale;
      // A hair under the scene, for no seam to show between them.
      canvas.drawRect(Rect.fromLTRB(0, top, side + 1, size.height), paint);
      canvas.drawRect(
        Rect.fromLTRB(size.width - side - 1, top, size.width, size.height),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_HillsPainter old) =>
      old.hills != hills || old.scale != scale || old.drawn != drawn;
}
