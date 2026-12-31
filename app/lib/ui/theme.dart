import 'package:material_ui/material_ui.dart';

import 'dashed_border.dart';
import 'icons.dart';

/// The navy of the unit's logo: the ink of the light theme, the ground of the dark one.
const _navy = Color(0xFF011831);

const _paleBlue = Color(0xFFCFE0FA);

const _light = ColorScheme(
  brightness: Brightness.light,
  primary: _navy,
  onPrimary: Colors.white,
  primaryContainer: _paleBlue,
  onPrimaryContainer: _navy,
  secondary: Color(0xFF2456C8),
  onSecondary: Colors.white,
  secondaryContainer: _paleBlue,
  onSecondaryContainer: _navy,
  error: Color(0xFFB42318),
  onError: Colors.white,
  errorContainer: Color(0xFFFBE4E1),
  onErrorContainer: Color(0xFF5C0F09),
  surface: Colors.white,
  onSurface: _navy,
  onSurfaceVariant: Color(0xFF4A5870),
  surfaceContainerLowest: Colors.white,
  surfaceContainerLow: Color(0xFFF6F8FB),
  surfaceContainer: Color(0xFFF1F4F8),
  surfaceContainerHigh: Color(0xFFEBEFF5),
  surfaceContainerHighest: Color(0xFFE3E8F0),
  outline: _navy,
  outlineVariant: Color(0xFF8A97AB),
  inverseSurface: _navy,
  onInverseSurface: Colors.white,
  inversePrimary: _paleBlue,
  surfaceTint: Colors.transparent,
);

const _moonlight = Color(0xFFE8EEF7);

const _dark = ColorScheme(
  brightness: Brightness.dark,
  primary: _paleBlue,
  onPrimary: _navy,
  primaryContainer: Color(0xFF17365E),
  onPrimaryContainer: _moonlight,
  secondary: Color(0xFF8DB8FF),
  onSecondary: _navy,
  secondaryContainer: Color(0xFF17365E),
  onSecondaryContainer: _moonlight,
  error: Color(0xFFFF9A8F),
  onError: Color(0xFF5C0F09),
  errorContainer: Color(0xFF7A1B12),
  onErrorContainer: Color(0xFFFFDAD5),
  surface: _navy,
  onSurface: _moonlight,
  onSurfaceVariant: Color(0xFF9DB2CF),
  surfaceContainerLowest: Color(0xFF011226),
  surfaceContainerLow: Color(0xFF06203D),
  surfaceContainer: Color(0xFF0A2545),
  surfaceContainerHigh: Color(0xFF0F2D52),
  surfaceContainerHighest: Color(0xFF15355F),
  outline: _paleBlue,
  outlineVariant: Color(0xFF4A6C9E),
  inverseSurface: _moonlight,
  onInverseSurface: _navy,
  inversePrimary: _navy,
  surfaceTint: Colors.transparent,
);

const _title = TextStyle(
  fontFamily: 'BarlowSemiCondensed',
  fontWeight: FontWeight.w600,
  letterSpacing: 0,
);

ColorScheme schemeOf(Brightness brightness) =>
    brightness == Brightness.light ? _light : _dark;

ThemeData buildTheme(Brightness brightness) => themeOf(schemeOf(brightness));

ThemeData themeOf(ColorScheme scheme) {
  final line = BorderSide(color: scheme.outline, width: 1.5);
  const corners = RoundedRectangleBorder(
    borderRadius: BorderRadius.all(Radius.circular(8)),
  );
  return ThemeData(
    colorScheme: scheme,
    fontFamily: 'Barlow',
    // The condensed face reads smaller than Material's at the same size.
    textTheme: TextTheme(
      headlineSmall: _title.copyWith(fontSize: 26),
      titleLarge: _title.copyWith(fontSize: 22),
      titleMedium: _title.copyWith(fontSize: 18),
      titleSmall: _title.copyWith(fontSize: 16),
      labelLarge: _title.copyWith(fontSize: 16, letterSpacing: 0.3),
    ),
    iconTheme: IconThemeData(color: scheme.onSurface),
    actionIconTheme: ActionIconThemeData(
      backButtonIconBuilder: (_) => const AppIcon(AppIcons.arrowLeft),
      closeButtonIconBuilder: (_) => const Icon(LineIcons.x),
    ),
    appBarTheme: AppBarThemeData(
      backgroundColor: scheme.surface,
      foregroundColor: scheme.onSurface,
      scrolledUnderElevation: 0,
      shape: Border(bottom: line),
    ),
    cardTheme: CardThemeData(
      color: scheme.surface,
      shape: DashedBorder(side: line, radius: 10),
    ),
    chipTheme: ChipThemeData(
      shape: DashedBorder(side: line, radius: 8),
      side: line,
      backgroundColor: scheme.surface,
      selectedColor: scheme.primary,
      checkmarkColor: scheme.onPrimary,
      labelStyle: TextStyle(
        color: WidgetStateColor.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? scheme.onPrimary
              : scheme.onSurface,
        ),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: scheme.surface,
      shape: RoundedRectangleBorder(
        borderRadius: const BorderRadius.all(Radius.circular(10)),
        side: line,
      ),
    ),
    dividerTheme: DividerThemeData(color: scheme.outlineVariant),
    inputDecorationTheme: InputDecorationThemeData(
      border: const UnderlineInputBorder(),
      activeIndicatorBorder: WidgetStateBorderSide.resolveWith(
        (states) => states.contains(WidgetState.disabled)
            ? BorderSide(color: scheme.outlineVariant)
            : states.contains(WidgetState.error)
            ? BorderSide(color: scheme.error, width: 2)
            : states.contains(WidgetState.focused)
            ? BorderSide(color: scheme.secondary, width: 2)
            : line,
      ),
    ),
    listTileTheme: ListTileThemeData(iconColor: scheme.onSurface),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: scheme.surface,
      indicatorColor: scheme.primaryContainer,
    ),
    navigationRailTheme: NavigationRailThemeData(
      backgroundColor: scheme.surface,
      indicatorColor: scheme.primaryContainer,
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: scheme.surface,
      shape: corners.copyWith(side: line),
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(color: scheme.secondary),
    tabBarTheme: TabBarThemeData(
      indicatorColor: scheme.secondary,
      labelColor: scheme.onSurface,
      unselectedLabelColor: scheme.onSurfaceVariant,
      dividerColor: scheme.outlineVariant,
    ),
    // Buttons and fields at least 48 px high: a thumb on a phone at camp.
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(64, 48),
        shape: corners,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(64, 48),
        shape: corners,
        side: line,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: scheme.secondary,
        shape: corners,
      ),
    ),
  );
}
