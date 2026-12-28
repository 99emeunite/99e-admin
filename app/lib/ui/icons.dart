import 'package:material_ui/material_ui.dart';

/// An icon of Phosphor's duotone set, by the code points of its two glyphs in the font: its line
/// and, under it, the shape its wash fills.
class AppIconData {
  const AppIconData(this.line, this.wash);

  final IconData line;
  final IconData wash;
}

const _font = 'PhosphorDuotone';

/// The icons the application draws. The code points are those of phosphor_flutter 2.1.0's
/// PhosphorIconsDuotone, whose own classes no longer compile: they extend IconData, final since
/// Flutter 3.44.
abstract final class AppIcons {
  static const arrowLeft = AppIconData(
    IconData(0xe059, fontFamily: _font),
    IconData(0xe058, fontFamily: _font),
  );
  static const arrowsLeftRight = AppIconData(
    IconData(0xe0a1, fontFamily: _font),
    IconData(0xe0a0, fontFamily: _font),
  );
  static const axe = AppIconData(
    IconData(0xe9fd, fontFamily: _font),
    IconData(0xe9fc, fontFamily: _font),
  );
  static const bank = AppIconData(
    IconData(0xe0b5, fontFamily: _font),
    IconData(0xe0b4, fontFamily: _font),
  );
  static const beerBottle = AppIconData(
    IconData(0xe7b1, fontFamily: _font),
    IconData(0xe7b0, fontFamily: _font),
  );
  static const bell = AppIconData(
    IconData(0xe0cf, fontFamily: _font),
    IconData(0xe0ce, fontFamily: _font),
  );
  static const broom = AppIconData(
    IconData(0xec55, fontFamily: _font),
    IconData(0xec54, fontFamily: _font),
  );
  static const cake = AppIconData(
    IconData(0xe781, fontFamily: _font),
    IconData(0xe780, fontFamily: _font),
  );
  static const calendarBlank = AppIconData(
    IconData(0xe10b, fontFamily: _font),
    IconData(0xe10a, fontFamily: _font),
  );
  static const calendarCheck = AppIconData(
    IconData(0xe713, fontFamily: _font),
    IconData(0xe712, fontFamily: _font),
  );
  static const calendarDots = AppIconData(
    IconData(0xe7b5, fontFamily: _font),
    IconData(0xe7b4, fontFamily: _font),
  );
  static const camera = AppIconData(
    IconData(0xe10f, fontFamily: _font),
    IconData(0xe10e, fontFamily: _font),
  );
  static const campfire = AppIconData(
    IconData(0xe9d9, fontFamily: _font),
    IconData(0xe9d8, fontFamily: _font),
  );
  static const certificate = AppIconData(
    IconData(0xe767, fontFamily: _font),
    IconData(0xe766, fontFamily: _font),
  );
  static const circlesThree = AppIconData(
    IconData(0xe193, fontFamily: _font),
    IconData(0xe192, fontFamily: _font),
  );
  static const clockClockwise = AppIconData(
    IconData(0xe19f, fontFamily: _font),
    IconData(0xe19e, fontFamily: _font),
  );
  static const cookingPot = AppIconData(
    IconData(0xe765, fontFamily: _font),
    IconData(0xe764, fontFamily: _font),
  );
  static const copy = AppIconData(
    IconData(0xe1cb, fontFamily: _font),
    IconData(0xe1ca, fontFamily: _font),
  );
  static const deviceMobile = AppIconData(
    IconData(0xe1e1, fontFamily: _font),
    IconData(0xe1e0, fontFamily: _font),
  );
  static const door = AppIconData(
    IconData(0xe61d, fontFamily: _font),
    IconData(0xe61c, fontFamily: _font),
  );
  static const drop = AppIconData(
    IconData(0xe211, fontFamily: _font),
    IconData(0xe210, fontFamily: _font),
  );
  static const envelopeSimple = AppIconData(
    IconData(0xe219, fontFamily: _font),
    IconData(0xe218, fontFamily: _font),
  );
  static const fileArrowUp = AppIconData(
    IconData(0xe61f, fontFamily: _font),
    IconData(0xe61e, fontFamily: _font),
  );
  static const filePdf = AppIconData(
    IconData(0xe703, fontFamily: _font),
    IconData(0xe702, fontFamily: _font),
  );
  static const folderOpen = AppIconData(
    IconData(0xe257, fontFamily: _font),
    IconData(0xe256, fontFamily: _font),
  );
  static const forkKnife = AppIconData(
    IconData(0xe263, fontFamily: _font),
    IconData(0xe262, fontFamily: _font),
  );
  static const googleDriveLogo = AppIconData(
    IconData(0xe8f7, fontFamily: _font),
    IconData(0xe8f6, fontFamily: _font),
  );
  static const hammer = AppIconData(
    IconData(0xe80f, fontFamily: _font),
    IconData(0xe80e, fontFamily: _font),
  );
  static const handCoins = AppIconData(
    IconData(0xea8d, fontFamily: _font),
    IconData(0xea8c, fontFamily: _font),
  );
  static const house = AppIconData(
    IconData(0xe2c3, fontFamily: _font),
    IconData(0xe2c2, fontFamily: _font),
  );
  static const key = AppIconData(
    IconData(0xe2d7, fontFamily: _font),
    IconData(0xe2d6, fontFamily: _font),
  );
  static const lightbulb = AppIconData(
    IconData(0xe2dd, fontFamily: _font),
    IconData(0xe2dc, fontFamily: _font),
  );
  static const link = AppIconData(
    IconData(0xe2e3, fontFamily: _font),
    IconData(0xe2e2, fontFamily: _font),
  );
  static const linkBreak = AppIconData(
    IconData(0xe2e5, fontFamily: _font),
    IconData(0xe2e4, fontFamily: _font),
  );
  static const listBullets = AppIconData(
    IconData(0xe2f3, fontFamily: _font),
    IconData(0xe2f2, fontFamily: _font),
  );
  static const lock = AppIconData(
    IconData(0xe2fb, fontFamily: _font),
    IconData(0xe2fa, fontFamily: _font),
  );
  static const magnifyingGlass = AppIconData(
    IconData(0xe30d, fontFamily: _font),
    IconData(0xe30c, fontFamily: _font),
  );
  static const mapPin = AppIconData(
    IconData(0xe317, fontFamily: _font),
    IconData(0xe316, fontFamily: _font),
  );
  static const minusCircle = AppIconData(
    IconData(0xe32d, fontFamily: _font),
    IconData(0xe32c, fontFamily: _font),
  );
  static const money = AppIconData(
    IconData(0xe589, fontFamily: _font),
    IconData(0xe588, fontFamily: _font),
  );
  static const package = AppIconData(
    IconData(0xe391, fontFamily: _font),
    IconData(0xe390, fontFamily: _font),
  );
  static const paintBrush = AppIconData(
    IconData(0xe6f1, fontFamily: _font),
    IconData(0xe6f0, fontFamily: _font),
  );
  static const paperclip = AppIconData(
    IconData(0xe39b, fontFamily: _font),
    IconData(0xe39a, fontFamily: _font),
  );
  static const paperPlaneTilt = AppIconData(
    IconData(0xe399, fontFamily: _font),
    IconData(0xe398, fontFamily: _font),
  );
  static const pawPrint = AppIconData(
    IconData(0xe649, fontFamily: _font),
    IconData(0xe648, fontFamily: _font),
  );
  static const pencilSimple = AppIconData(
    IconData(0xe3b5, fontFamily: _font),
    IconData(0xe3b4, fontFamily: _font),
  );
  static const phone = AppIconData(
    IconData(0xe3b9, fontFamily: _font),
    IconData(0xe3b8, fontFamily: _font),
  );
  static const plant = AppIconData(
    IconData(0xebaf, fontFamily: _font),
    IconData(0xebae, fontFamily: _font),
  );
  static const plusCircle = AppIconData(
    IconData(0xe3d7, fontFamily: _font),
    IconData(0xe3d6, fontFamily: _font),
  );
  static const qrCode = AppIconData(
    IconData(0xe3e7, fontFamily: _font),
    IconData(0xe3e6, fontFamily: _font),
  );
  static const receipt = AppIconData(
    IconData(0xe3f1, fontFamily: _font),
    IconData(0xe3ec, fontFamily: _font),
  );
  static const recycle = AppIconData(
    IconData(0xe75b, fontFamily: _font),
    IconData(0xe75a, fontFamily: _font),
  );
  static const shieldCheck = AppIconData(
    IconData(0xe40f, fontFamily: _font),
    IconData(0xe40c, fontFamily: _font),
  );
  static const shoppingCart = AppIconData(
    IconData(0xe41f, fontFamily: _font),
    IconData(0xe41e, fontFamily: _font),
  );
  static const shovel = AppIconData(
    IconData(0xe9e7, fontFamily: _font),
    IconData(0xe9e6, fontFamily: _font),
  );
  static const shower = AppIconData(
    IconData(0xe777, fontFamily: _font),
    IconData(0xe776, fontFamily: _font),
  );
  static const signOut = AppIconData(
    IconData(0xe42b, fontFamily: _font),
    IconData(0xe42a, fontFamily: _font),
  );
  static const sprayBottle = AppIconData(
    IconData(0xe7e8, fontFamily: _font),
    IconData(0xe7e4, fontFamily: _font),
  );
  static const star = AppIconData(
    IconData(0xe46b, fontFamily: _font),
    IconData(0xe46a, fontFamily: _font),
  );
  static const tag = AppIconData(
    IconData(0xe479, fontFamily: _font),
    IconData(0xe478, fontFamily: _font),
  );
  static const tent = AppIconData(
    IconData(0xe8bb, fontFamily: _font),
    IconData(0xe8ba, fontFamily: _font),
  );
  static const thermometer = AppIconData(
    IconData(0xe5c7, fontFamily: _font),
    IconData(0xe5c6, fontFamily: _font),
  );
  static const toilet = AppIconData(
    IconData(0xe79b, fontFamily: _font),
    IconData(0xe79a, fontFamily: _font),
  );
  static const toiletPaper = AppIconData(
    IconData(0xe79d, fontFamily: _font),
    IconData(0xe79c, fontFamily: _font),
  );
  static const trash = AppIconData(
    IconData(0xe4a7, fontFamily: _font),
    IconData(0xe4a6, fontFamily: _font),
  );
  static const tree = AppIconData(
    IconData(0xe6db, fontFamily: _font),
    IconData(0xe6da, fontFamily: _font),
  );
  static const user = AppIconData(
    IconData(0xe4c3, fontFamily: _font),
    IconData(0xe4c2, fontFamily: _font),
  );
  static const userCircle = AppIconData(
    IconData(0xe4c5, fontFamily: _font),
    IconData(0xe4c4, fontFamily: _font),
  );
  static const userList = AppIconData(
    IconData(0xe73d, fontFamily: _font),
    IconData(0xe73c, fontFamily: _font),
  );
  static const userPlus = AppIconData(
    IconData(0xe4d1, fontFamily: _font),
    IconData(0xe4d0, fontFamily: _font),
  );
  static const users = AppIconData(
    IconData(0xe4d7, fontFamily: _font),
    IconData(0xe4d6, fontFamily: _font),
  );
  static const usersFour = AppIconData(
    IconData(0xe68d, fontFamily: _font),
    IconData(0xe68c, fontFamily: _font),
  );
  static const usersThree = AppIconData(
    IconData(0xe68f, fontFamily: _font),
    IconData(0xe68e, fontFamily: _font),
  );
  static const wallet = AppIconData(
    IconData(0xe68b, fontFamily: _font),
    IconData(0xe68a, fontFamily: _font),
  );
  static const washingMachine = AppIconData(
    IconData(0xede9, fontFamily: _font),
    IconData(0xede8, fontFamily: _font),
  );
  static const wrench = AppIconData(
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
/// royal blue.
class AppIcon extends StatelessWidget {
  const AppIcon(
    this.icon, {
    super.key,
    this.size,
    this.color,
    this.semanticLabel,
  });

  final AppIconData icon;
  final double? size;
  final Color? color;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) => Stack(
    alignment: Alignment.center,
    children: [
      Icon(
        icon.wash,
        size: size,
        color: Theme.of(context).colorScheme.secondary.withValues(alpha: 0.25),
      ),
      Icon(icon.line, size: size, color: color, semanticLabel: semanticLabel),
    ],
  );
}
