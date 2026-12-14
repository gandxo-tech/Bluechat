import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/models.dart';

/// Palette de la maison : bleu et blanc seulement.
///
/// Les couleurs sont des champs statiques : [apply] est appelé au démarrage et
/// à chaque changement d'apparence. L'arbre est reconstruit avec une clé de
/// mode, donc tous les widgets relisent la palette.
class Bc {
  /// Aucun arrondi : les blocs sont plats.
  static const double radius = 2;

  /// Bleu d'action, unique dans toute l'app.
  static const Color accent = Color(0xFF1B4DE4);

  static bool isDark = false;

  static Color bg = const Color(0xFFF7F9FC);
  static Color surface = const Color(0xFFFFFFFF);
  static Color surfaceSoft = const Color(0xFFFFFFFF);
  static Color line = const Color(0xFFE5EAF2);
  static Color white = const Color(0xFF0B1B33);
  static Color muted = const Color(0xFF7A8699);
  static Color red = accent;
  static Color blue = accent;
  static Color blueSoft = const Color(0xFF1B4DE4);

  /// Ancienne grille : désactivée, gardée pour compatibilité.
  static Color grid = const Color(0xFF7C9CC8);
  static double gridOpacity = 0;

  static Color outgoing = accent;
  static Color outgoingText = const Color(0xFFFFFFFF);
  static Color incoming = const Color(0xFFFFFFFF);
  static Color incomingText = const Color(0xFF0B1B33);

  static TextStyle get base => TextStyle(
        color: white,
        fontFamily: 'Roboto',
        height: 1.35,
        letterSpacing: 0.1,
      );

  static void apply(Brightness brightness) {
    isDark = brightness == Brightness.dark;
    if (isDark) {
      // Nuit bleue, presque noire. Même bleu d'action, texte blanc.
      bg = const Color(0xFF0A1020);
      surface = const Color(0xFF0F1728);
      surfaceSoft = const Color(0xFF0F1728);
      line = const Color(0xFF1E2940);
      white = const Color(0xFFFFFFFF);
      muted = const Color(0xFF7A8699);
      red = accent;
      blue = accent;
      blueSoft = const Color(0xFF7FA0FF);
      gridOpacity = 0;
      outgoing = accent;
      outgoingText = const Color(0xFFFFFFFF);
      incoming = const Color(0xFF141D31);
      incomingText = const Color(0xFFFFFFFF);
    } else {
      bg = const Color(0xFFF7F9FC);
      surface = const Color(0xFFFFFFFF);
      surfaceSoft = const Color(0xFFFFFFFF);
      line = const Color(0xFFE5EAF2);
      white = const Color(0xFF0B1B33);
      muted = const Color(0xFF7A8699);
      red = accent;
      blue = accent;
      blueSoft = accent;
      gridOpacity = 0;
      outgoing = accent;
      outgoingText = const Color(0xFFFFFFFF);
      incoming = const Color(0xFFFFFFFF);
      incomingText = const Color(0xFF0B1B33);
    }
  }

  static ThemeData theme(Brightness brightness) {
    final bool dark = brightness == Brightness.dark;
    final Color background = dark ? const Color(0xFF0A1020) : const Color(0xFFF7F9FC);
    final Color card = dark ? const Color(0xFF0F1728) : const Color(0xFFFFFFFF);
    final Color soft = dark ? const Color(0xFF0F1728) : const Color(0xFFFFFFFF);
    final Color border = dark ? const Color(0xFF1E2940) : const Color(0xFFE5EAF2);
    final Color ink = dark ? const Color(0xFFFFFFFF) : const Color(0xFF0B1B33);
    const Color quiet = Color(0xFF7A8699);
    const Color accentColor = accent;

    final ColorScheme scheme = ColorScheme(
      brightness: brightness,
      primary: accentColor,
      onPrimary: Colors.white,
      secondary: accentColor,
      onSecondary: Colors.white,
      error: accentColor,
      onError: Colors.white,
      surface: card,
      onSurface: ink,
      surfaceContainerHighest: soft,
      onSurfaceVariant: quiet,
      outline: border,
      outlineVariant: border,
    );

    final ThemeData base = ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme,
      scaffoldBackgroundColor: background,
      canvasColor: background,
      splashFactory: InkRipple.splashFactory,
      fontFamily: 'Roboto',
      fontFamilyFallback: const <String>['sans-serif'],
    );

    return base.copyWith(
      textTheme: base.textTheme.apply(bodyColor: ink, displayColor: ink),
      appBarTheme: AppBarTheme(
        backgroundColor: card,
        surfaceTintColor: Colors.transparent,
        foregroundColor: ink,
        elevation: 0,
        scrolledUnderElevation: 0,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: card,
        surfaceTintColor: Colors.transparent,
        shape: const RoundedRectangleBorder(),
        titleTextStyle: TextStyle(
          fontFamily: 'Roboto',
          fontSize: 17,
          fontWeight: FontWeight.w700,
          color: ink,
        ),
        contentTextStyle: TextStyle(
          fontFamily: 'Roboto',
          fontSize: 13.5,
          height: 1.5,
          color: quiet,
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: card,
        surfaceTintColor: Colors.transparent,
        modalBarrierColor: const Color(0x660B1B33),
        shape: const RoundedRectangleBorder(),
        elevation: 0,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: soft,
        hintStyle: const TextStyle(color: quiet, fontSize: 14),
        labelStyle: const TextStyle(color: quiet, fontSize: 13),
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
        border: OutlineInputBorder(
          borderRadius: const BorderRadius.all(Radius.circular(radius)),
          borderSide: BorderSide(color: border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: const BorderRadius.all(Radius.circular(radius)),
          borderSide: BorderSide(color: border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: const BorderRadius.all(Radius.circular(radius)),
          borderSide: const BorderSide(color: accentColor),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: dark ? const Color(0xFF141D31) : const Color(0xFF0B1B33),
        contentTextStyle: const TextStyle(color: Colors.white, fontSize: 13),
        behavior: SnackBarBehavior.floating,
        shape: const RoundedRectangleBorder(),
      ),
      dividerTheme: DividerThemeData(color: border, thickness: 1, space: 1),
      sliderTheme: base.sliderTheme.copyWith(activeTrackColor: accentColor, thumbColor: accentColor),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith(
          (Set<WidgetState> states) => states.contains(WidgetState.selected) ? Colors.white : quiet,
        ),
        trackColor: WidgetStateProperty.resolveWith(
          (Set<WidgetState> states) =>
              states.contains(WidgetState.selected) ? accentColor : border,
        ),
      ),
      iconTheme: IconThemeData(color: ink),
      textSelectionTheme: TextSelectionThemeData(cursorColor: accentColor, selectionColor: accentColor.withValues(alpha: 0.24)),
    );
  }

  /// Barre système assortie au thème.
  static SystemUiOverlayStyle overlay(Brightness brightness) {
    final bool dark = brightness == Brightness.dark;
    final Color bar = dark ? const Color(0xFF0A1020) : const Color(0xFFF7F9FC);
    return SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: dark ? Brightness.light : Brightness.dark,
      systemNavigationBarColor: bar,
      systemNavigationBarIconBrightness: dark ? Brightness.light : Brightness.dark,
    );
  }
}

/// Fond plat : plus de grille, plus de dégradé.
class GridBackground extends StatelessWidget {
  const GridBackground({required this.child, super.key, this.opacity = 0});

  final Widget child;
  final double opacity;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(color: Bc.bg, child: child);
  }
}

/// Raccourcis d'apparence pour les écrans.
extension BcContext on BuildContext {
  BcThemeMode get themeMode => Theme.of(this).brightness == Brightness.dark
      ? BcThemeMode.dark
      : BcThemeMode.light;
}
