import 'package:material_ui/material_ui.dart';

/// An icon of Phosphor's duotone set, by the code points of its two glyphs in the font: its line
/// and, under it, the shape its wash fills.
class DuoIconData {
  const DuoIconData(this.line, this.wash);

  final IconData line;
  final IconData wash;
}

const _font = 'PhosphorDuotone';

/// The icons the application draws. The code points are those of phosphor_flutter 2.1.0's
/// PhosphorIconsDuotone, whose own classes no longer compile: they extend IconData, final since
/// Flutter 3.44.
abstract final class DuoIcons {
  static const arrowLeft = DuoIconData(
    IconData(0xe059, fontFamily: _font),
    IconData(0xe058, fontFamily: _font),
  );
  static const arrowsLeftRight = DuoIconData(
    IconData(0xe0a1, fontFamily: _font),
    IconData(0xe0a0, fontFamily: _font),
  );
  static const axe = DuoIconData(
    IconData(0xe9fd, fontFamily: _font),
    IconData(0xe9fc, fontFamily: _font),
  );
  static const bank = DuoIconData(
    IconData(0xe0b5, fontFamily: _font),
    IconData(0xe0b4, fontFamily: _font),
  );
  static const beerBottle = DuoIconData(
    IconData(0xe7b1, fontFamily: _font),
    IconData(0xe7b0, fontFamily: _font),
  );
  static const bell = DuoIconData(
    IconData(0xe0cf, fontFamily: _font),
    IconData(0xe0ce, fontFamily: _font),
  );
  static const broom = DuoIconData(
    IconData(0xec55, fontFamily: _font),
    IconData(0xec54, fontFamily: _font),
  );
  static const cake = DuoIconData(
    IconData(0xe781, fontFamily: _font),
    IconData(0xe780, fontFamily: _font),
  );
  static const calendarBlank = DuoIconData(
    IconData(0xe10b, fontFamily: _font),
    IconData(0xe10a, fontFamily: _font),
  );
  static const calendarCheck = DuoIconData(
    IconData(0xe713, fontFamily: _font),
    IconData(0xe712, fontFamily: _font),
  );
  static const calendarDots = DuoIconData(
    IconData(0xe7b5, fontFamily: _font),
    IconData(0xe7b4, fontFamily: _font),
  );
  static const camera = DuoIconData(
    IconData(0xe10f, fontFamily: _font),
    IconData(0xe10e, fontFamily: _font),
  );
  static const campfire = DuoIconData(
    IconData(0xe9d9, fontFamily: _font),
    IconData(0xe9d8, fontFamily: _font),
  );
  static const certificate = DuoIconData(
    IconData(0xe767, fontFamily: _font),
    IconData(0xe766, fontFamily: _font),
  );
  static const circlesThree = DuoIconData(
    IconData(0xe193, fontFamily: _font),
    IconData(0xe192, fontFamily: _font),
  );
  static const clockClockwise = DuoIconData(
    IconData(0xe19f, fontFamily: _font),
    IconData(0xe19e, fontFamily: _font),
  );
  static const cookingPot = DuoIconData(
    IconData(0xe765, fontFamily: _font),
    IconData(0xe764, fontFamily: _font),
  );
  static const copy = DuoIconData(
    IconData(0xe1cb, fontFamily: _font),
    IconData(0xe1ca, fontFamily: _font),
  );
  static const deviceMobile = DuoIconData(
    IconData(0xe1e1, fontFamily: _font),
    IconData(0xe1e0, fontFamily: _font),
  );
  static const door = DuoIconData(
    IconData(0xe61d, fontFamily: _font),
    IconData(0xe61c, fontFamily: _font),
  );
  static const drop = DuoIconData(
    IconData(0xe211, fontFamily: _font),
    IconData(0xe210, fontFamily: _font),
  );
  static const envelopeSimple = DuoIconData(
    IconData(0xe219, fontFamily: _font),
    IconData(0xe218, fontFamily: _font),
  );
  static const fileArrowUp = DuoIconData(
    IconData(0xe61f, fontFamily: _font),
    IconData(0xe61e, fontFamily: _font),
  );
  static const filePdf = DuoIconData(
    IconData(0xe703, fontFamily: _font),
    IconData(0xe702, fontFamily: _font),
  );
  static const folderOpen = DuoIconData(
    IconData(0xe257, fontFamily: _font),
    IconData(0xe256, fontFamily: _font),
  );
  static const forkKnife = DuoIconData(
    IconData(0xe263, fontFamily: _font),
    IconData(0xe262, fontFamily: _font),
  );
  static const googleDriveLogo = DuoIconData(
    IconData(0xe8f7, fontFamily: _font),
    IconData(0xe8f6, fontFamily: _font),
  );
  static const hammer = DuoIconData(
    IconData(0xe80f, fontFamily: _font),
    IconData(0xe80e, fontFamily: _font),
  );
  static const handCoins = DuoIconData(
    IconData(0xea8d, fontFamily: _font),
    IconData(0xea8c, fontFamily: _font),
  );
  static const house = DuoIconData(
    IconData(0xe2c3, fontFamily: _font),
    IconData(0xe2c2, fontFamily: _font),
  );
  static const key = DuoIconData(
    IconData(0xe2d7, fontFamily: _font),
    IconData(0xe2d6, fontFamily: _font),
  );
  static const lightbulb = DuoIconData(
    IconData(0xe2dd, fontFamily: _font),
    IconData(0xe2dc, fontFamily: _font),
  );
  static const link = DuoIconData(
    IconData(0xe2e3, fontFamily: _font),
    IconData(0xe2e2, fontFamily: _font),
  );
  static const linkBreak = DuoIconData(
    IconData(0xe2e5, fontFamily: _font),
    IconData(0xe2e4, fontFamily: _font),
  );
  static const listBullets = DuoIconData(
    IconData(0xe2f3, fontFamily: _font),
    IconData(0xe2f2, fontFamily: _font),
  );
  static const lock = DuoIconData(
    IconData(0xe2fb, fontFamily: _font),
    IconData(0xe2fa, fontFamily: _font),
  );
  static const magnifyingGlass = DuoIconData(
    IconData(0xe30d, fontFamily: _font),
    IconData(0xe30c, fontFamily: _font),
  );
  static const mapPin = DuoIconData(
    IconData(0xe317, fontFamily: _font),
    IconData(0xe316, fontFamily: _font),
  );
  static const minusCircle = DuoIconData(
    IconData(0xe32d, fontFamily: _font),
    IconData(0xe32c, fontFamily: _font),
  );
  static const money = DuoIconData(
    IconData(0xe589, fontFamily: _font),
    IconData(0xe588, fontFamily: _font),
  );
  static const package = DuoIconData(
    IconData(0xe391, fontFamily: _font),
    IconData(0xe390, fontFamily: _font),
  );
  static const paintBrush = DuoIconData(
    IconData(0xe6f1, fontFamily: _font),
    IconData(0xe6f0, fontFamily: _font),
  );
  static const paperclip = DuoIconData(
    IconData(0xe39b, fontFamily: _font),
    IconData(0xe39a, fontFamily: _font),
  );
  static const paperPlaneTilt = DuoIconData(
    IconData(0xe399, fontFamily: _font),
    IconData(0xe398, fontFamily: _font),
  );
  static const pawPrint = DuoIconData(
    IconData(0xe649, fontFamily: _font),
    IconData(0xe648, fontFamily: _font),
  );
  static const pencilSimple = DuoIconData(
    IconData(0xe3b5, fontFamily: _font),
    IconData(0xe3b4, fontFamily: _font),
  );
  static const phone = DuoIconData(
    IconData(0xe3b9, fontFamily: _font),
    IconData(0xe3b8, fontFamily: _font),
  );
  static const plant = DuoIconData(
    IconData(0xebaf, fontFamily: _font),
    IconData(0xebae, fontFamily: _font),
  );
  static const plusCircle = DuoIconData(
    IconData(0xe3d7, fontFamily: _font),
    IconData(0xe3d6, fontFamily: _font),
  );
  static const qrCode = DuoIconData(
    IconData(0xe3e7, fontFamily: _font),
    IconData(0xe3e6, fontFamily: _font),
  );
  static const receipt = DuoIconData(
    IconData(0xe3f1, fontFamily: _font),
    IconData(0xe3ec, fontFamily: _font),
  );
  static const recycle = DuoIconData(
    IconData(0xe75b, fontFamily: _font),
    IconData(0xe75a, fontFamily: _font),
  );
  static const shieldCheck = DuoIconData(
    IconData(0xe40f, fontFamily: _font),
    IconData(0xe40c, fontFamily: _font),
  );
  static const shoppingCart = DuoIconData(
    IconData(0xe41f, fontFamily: _font),
    IconData(0xe41e, fontFamily: _font),
  );
  static const shovel = DuoIconData(
    IconData(0xe9e7, fontFamily: _font),
    IconData(0xe9e6, fontFamily: _font),
  );
  static const shower = DuoIconData(
    IconData(0xe777, fontFamily: _font),
    IconData(0xe776, fontFamily: _font),
  );
  static const signOut = DuoIconData(
    IconData(0xe42b, fontFamily: _font),
    IconData(0xe42a, fontFamily: _font),
  );
  static const sprayBottle = DuoIconData(
    IconData(0xe7e8, fontFamily: _font),
    IconData(0xe7e4, fontFamily: _font),
  );
  static const squaresFour = DuoIconData(
    IconData(0xe465, fontFamily: _font),
    IconData(0xe464, fontFamily: _font),
  );
  static const star = DuoIconData(
    IconData(0xe46b, fontFamily: _font),
    IconData(0xe46a, fontFamily: _font),
  );
  static const storefront = DuoIconData(
    IconData(0xe471, fontFamily: _font),
    IconData(0xe470, fontFamily: _font),
  );
  static const tag = DuoIconData(
    IconData(0xe479, fontFamily: _font),
    IconData(0xe478, fontFamily: _font),
  );
  static const tent = DuoIconData(
    IconData(0xe8bb, fontFamily: _font),
    IconData(0xe8ba, fontFamily: _font),
  );
  static const thermometer = DuoIconData(
    IconData(0xe5c7, fontFamily: _font),
    IconData(0xe5c6, fontFamily: _font),
  );
  static const toilet = DuoIconData(
    IconData(0xe79b, fontFamily: _font),
    IconData(0xe79a, fontFamily: _font),
  );
  static const toiletPaper = DuoIconData(
    IconData(0xe79d, fontFamily: _font),
    IconData(0xe79c, fontFamily: _font),
  );
  static const trash = DuoIconData(
    IconData(0xe4a7, fontFamily: _font),
    IconData(0xe4a6, fontFamily: _font),
  );
  static const tree = DuoIconData(
    IconData(0xe6db, fontFamily: _font),
    IconData(0xe6da, fontFamily: _font),
  );
  static const user = DuoIconData(
    IconData(0xe4c3, fontFamily: _font),
    IconData(0xe4c2, fontFamily: _font),
  );
  static const userCircle = DuoIconData(
    IconData(0xe4c5, fontFamily: _font),
    IconData(0xe4c4, fontFamily: _font),
  );
  static const userList = DuoIconData(
    IconData(0xe73d, fontFamily: _font),
    IconData(0xe73c, fontFamily: _font),
  );
  static const userPlus = DuoIconData(
    IconData(0xe4d1, fontFamily: _font),
    IconData(0xe4d0, fontFamily: _font),
  );
  static const users = DuoIconData(
    IconData(0xe4d7, fontFamily: _font),
    IconData(0xe4d6, fontFamily: _font),
  );
  static const usersFour = DuoIconData(
    IconData(0xe68d, fontFamily: _font),
    IconData(0xe68c, fontFamily: _font),
  );
  static const usersThree = DuoIconData(
    IconData(0xe68f, fontFamily: _font),
    IconData(0xe68e, fontFamily: _font),
  );
  static const wallet = DuoIconData(
    IconData(0xe68b, fontFamily: _font),
    IconData(0xe68a, fontFamily: _font),
  );
  static const washingMachine = DuoIconData(
    IconData(0xede9, fontFamily: _font),
    IconData(0xede8, fontFamily: _font),
  );
  static const wrench = DuoIconData(
    IconData(0xe5d5, fontFamily: _font),
    IconData(0xe5d4, fontFamily: _font),
  );
}

/// Phosphor's regular icons, for the signs a wash would blur: an [Icon] draws them.
abstract final class LineIcons {
  static const arrowsClockwise = IconData(0xe094, fontFamily: 'Phosphor');
  static const calendarBlank = IconData(0xe10a, fontFamily: 'Phosphor');
  static const caretDown = IconData(0xe136, fontFamily: 'Phosphor');
  static const caretLeft = IconData(0xe138, fontFamily: 'Phosphor');
  static const caretRight = IconData(0xe13a, fontFamily: 'Phosphor');
  static const caretUp = IconData(0xe13c, fontFamily: 'Phosphor');
  static const check = IconData(0xe182, fontFamily: 'Phosphor');
  static const dotsThreeVertical = IconData(0xe208, fontFamily: 'Phosphor');
  static const listBullets = IconData(0xe2f2, fontFamily: 'Phosphor');
  static const listNumbers = IconData(0xe2f6, fontFamily: 'Phosphor');
  static const minus = IconData(0xe32a, fontFamily: 'Phosphor');
  static const plus = IconData(0xe3d4, fontFamily: 'Phosphor');
  static const textB = IconData(0xe5be, fontFamily: 'Phosphor');
  static const textH = IconData(0xe6ba, fontFamily: 'Phosphor');
  static const textItalic = IconData(0xe5c0, fontFamily: 'Phosphor');
  static const textUnderline = IconData(0xe5c4, fontFamily: 'Phosphor');
  static const wifiSlash = IconData(0xe4f2, fontFamily: 'Phosphor');
  static const x = IconData(0xe4f6, fontFamily: 'Phosphor');
}

/// A two-tone icon: its line in the colour an icon has there, its fill in a wash of the theme's
/// royal blue, or in the line's colour when [filled], for a button that is on.
class DuoIcon extends StatelessWidget {
  const DuoIcon(
    this.icon, {
    super.key,
    this.size,
    this.color,
    this.semanticLabel,
    this.filled = false,
  });

  final DuoIconData icon;
  final double? size;
  final Color? color;
  final String? semanticLabel;
  final bool filled;

  @override
  Widget build(BuildContext context) => Stack(
    alignment: Alignment.center,
    children: [
      Icon(
        icon.wash,
        size: size,
        color: filled
            ? color
            : Theme.of(context).colorScheme.secondary.withValues(alpha: 0.25),
      ),
      Icon(icon.line, size: size, color: color, semanticLabel: semanticLabel),
    ],
  );
}
