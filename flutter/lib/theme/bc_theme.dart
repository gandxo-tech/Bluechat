import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/models.dart';

/// Palette « Freebuff Design » validée par le propriétaire.
///
/// Les couleurs sont des champs statiques : [apply] est appelé au démarrage et
/// à chaque changement d'apparence. L'arbre est reconstruit avec une clé de
/// mode, donc tous les widgets relisent la palette.
class Bc {
  /// Coins de la maison.
  static const double radiusCard = 12;
  static const double radiusField = 10;
  static const double radiusBubble = 18;
  static const double radiusTail = 4;
  static const double radiusPill = 999;

  /// Gardé pour les anciens appels : rayon des champs et des boutons.
  static const double radius = radiusField;

  /// Bleu d'action, unique dans toute l'app.
  static const Color accent = Color(0xFF1B4DE4);
  static const Color accentDark = Color(0xFF3B6BFF);

  /// Vert « à portée ».
  static Color green = const Color(0xFF35C37A);

  static bool isDark = false;

  /// Fond des écrans.
  static Color bg = const Color(0xFFF5F8FF);

  /// Fond de page derrière les écrans.
  static Color page = const Color(0xFFF5F8FF);

  static Color surface = const Color(0xFFFFFFFF);
  static Color surfaceSoft = const Color(0xFFFFFFFF);
  static Color field = const Color(0xFFFFFFFF);
  static Color line = const Color(0xFFE2E8F3);
  static Color white = const Color(0xFF0F1B33);
  static Color muted = const Color(0xFF64748B);
  static Color red = const Color(0xFFE5484D);
  static Color blue = accent;
  static Color blueSoft = const Color(0xFF1B4DE4);
  static Color blueTint = const Color(0xFFDDE1FF);
  static Color blueWash = const Color(0xFFEEF2FF);
  static Color avatarBg = const Color(0xFFDDE1FF);
  static Color avatarInk = const Color(0xFF55627A);

  /// Texte gris sur le fond bleu clair des avatars (#DDE1FF) : contraste 4,9.
  static Color inkOnWash = const Color(0xFF55627A);

  /// Bordure des champs : contraste 3,5 sur blanc.
  static Color fieldBorder = const Color(0xFF7C899C);

  /// Ancienne grille : désactivée, gardée pour compatibilité.
  static Color grid = const Color(0x00000000);
  static double gridOpacity = 0;

  static Color outgoing = accent;
  static Color outgoingText = const Color(0xFFFFFFFF);
  static Color incoming = const Color(0xFFFFFFFF);
  static Color incomingText = const Color(0xFF0F1B33);

  static TextStyle get base => TextStyle(
        color: white,
        fontFamily: 'Inter',
        height: 1.35,
        letterSpacing: 0,
      );

  static void apply(Brightness brightness) {
    isDark = brightness == Brightness.dark;
    red = isDark ? const Color(0xFFFF6B70) : const Color(0xFFE5484D);
    if (isDark) {
      bg = const Color(0xFF0B1020);
      page = const Color(0xFF080C18);
      surface = const Color(0xFF121829);
      surfaceSoft = const Color(0xFF121829);
      field = const Color(0xFF1A2338);
      line = const Color(0xFF1E293B);
      white = const Color(0xFFFFFFFF);
      muted = const Color(0xFF94A3B8);
      inkOnWash = const Color(0xFF94A3B8);
      fieldBorder = const Color(0xFF94A3B8);
      blue = accentDark;
      blueSoft = const Color(0xFF93B0FF);
      blueTint = const Color(0xFF1B2A4A);
      blueWash = const Color(0xFF16203A);
      avatarBg = const Color(0xFF16213C);
      avatarInk = const Color(0xFF94A3B8);
      outgoing = accent;
      outgoingText = const Color(0xFFFFFFFF);
      incoming = const Color(0xFF121829);
      incomingText = const Color(0xFFFFFFFF);
      // Bleu et blanc uniquement : « à portée » prend le bleu de la maison.
      green = accentDark;
    } else {
      bg = const Color(0xFFF5F8FF);
      page = const Color(0xFFF5F8FF);
      surface = const Color(0xFFFFFFFF);
      surfaceSoft = const Color(0xFFFFFFFF);
      field = const Color(0xFFFFFFFF);
      line = const Color(0xFFE2E8F3);
      white = const Color(0xFF0F1B33);
      muted = const Color(0xFF64748B);
      inkOnWash = const Color(0xFF55627A);
      fieldBorder = const Color(0xFF7C899C);
      blue = accent;
      blueSoft = const Color(0xFF1B4DE4);
      blueTint = const Color(0xFFDDE1FF);
      blueWash = const Color(0xFFEEF2FF);
      avatarBg = const Color(0xFFDDE1FF);
      avatarInk = const Color(0xFF55627A);
      red = const Color(0xFFE5484D);
      // Bleu et blanc uniquement : « à portée » prend le bleu de la maison.
      green = accent;
      outgoing = accent;
      outgoingText = const Color(0xFFFFFFFF);
      incoming = const Color(0xFFFFFFFF);
      incomingText = const Color(0xFF0F1B33);
    }
  }

  static ThemeData theme(Brightness brightness) {
    final bool dark = brightness == Brightness.dark;
    final Color background = dark
        ? const Color(0xFF0B1020)
        : const Color(0xFFF5F8FF);
    final Color card = dark ? const Color(0xFF121829) : const Color(0xFFFFFFFF);
    final Color input = dark ? const Color(0xFF1A2338) : const Color(0xFFFFFFFF);
    final Color border = dark
        ? const Color(0xFF1E293B)
        : const Color(0xFFE2E8F3);
    final Color fieldLine = dark
        ? const Color(0xFF94A3B8)
        : const Color(0xFF7C899C);
    final Color ink = dark ? const Color(0xFFFFFFFF) : const Color(0xFF0F1B33);
    final Color quiet = dark
        ? const Color(0xFF94A3B8)
        : const Color(0xFF64748B);
    final Color accentColor = dark ? accentDark : accent;

    final ColorScheme scheme = ColorScheme(
      brightness: brightness,
      primary: accentColor,
      onPrimary: Colors.white,
      secondary: accentColor,
      onSecondary: Colors.white,
      error: dark ? const Color(0xFFFF8F80) : const Color(0xFFB42318),
      onError: Colors.white,
      surface: card,
      onSurface: ink,
      surfaceContainerHighest: input,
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
      fontFamily: 'Inter',
      fontFamilyFallback: const <String>['sans-serif'],
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: <TargetPlatform, PageTransitionsBuilder>{
          TargetPlatform.android: BcPageTransitions(),
          TargetPlatform.iOS: BcPageTransitions(),
        },
      ),
    );

    return base.copyWith(
      textTheme: base.textTheme
          .apply(bodyColor: ink, displayColor: ink)
          .apply(fontFamily: 'Inter'),
      appBarTheme: AppBarTheme(
        backgroundColor: background,
        surfaceTintColor: Colors.transparent,
        foregroundColor: ink,
        elevation: 0,
        scrolledUnderElevation: 0,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: card,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radiusCard),
          side: BorderSide(color: border),
        ),
        titleTextStyle: TextStyle(
          fontFamily: 'Inter',
          fontSize: 17,
          fontWeight: FontWeight.w600,
          color: ink,
        ),
        contentTextStyle: TextStyle(
          fontFamily: 'Inter',
          fontSize: 13.5,
          height: 1.5,
          color: quiet,
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: card,
        surfaceTintColor: Colors.transparent,
        modalBarrierColor: const Color(0x660B1020),
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(radiusCard)),
        ),
        elevation: 0,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: input,
        hintStyle: TextStyle(color: quiet, fontSize: 13),
        labelStyle: TextStyle(color: quiet, fontSize: 13),
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        border: OutlineInputBorder(
          borderRadius: const BorderRadius.all(Radius.circular(radiusField)),
          borderSide: BorderSide(color: fieldLine),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: const BorderRadius.all(Radius.circular(radiusField)),
          borderSide: BorderSide(color: fieldLine),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: const BorderRadius.all(Radius.circular(radiusField)),
          borderSide: BorderSide(color: accentColor, width: 1.4),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: dark ? const Color(0xFF1A2338) : const Color(0xFF0F1B33),
        contentTextStyle: const TextStyle(
          fontFamily: 'Inter',
          color: Colors.white,
          fontSize: 13,
        ),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radiusField),
        ),
      ),
      dividerTheme: DividerThemeData(color: border, thickness: 1, space: 1),
      sliderTheme: base.sliderTheme.copyWith(
        activeTrackColor: accentColor,
        thumbColor: accentColor,
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith(
          (Set<WidgetState> states) =>
              states.contains(WidgetState.selected) ? Colors.white : quiet,
        ),
        trackColor: WidgetStateProperty.resolveWith(
          (Set<WidgetState> states) =>
              states.contains(WidgetState.selected) ? accentColor : border,
        ),
      ),
      iconTheme: IconThemeData(color: ink),
      textSelectionTheme: TextSelectionThemeData(
        cursorColor: accentColor,
        selectionColor: accentColor.withValues(alpha: 0.24),
      ),
    );
  }

  /// Barre système assortie au thème.
  static SystemUiOverlayStyle overlay(Brightness brightness) {
    final bool dark = brightness == Brightness.dark;
    final Color bar = dark ? const Color(0xFF0B1020) : const Color(0xFFF5F8FF);
    return SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: dark ? Brightness.light : Brightness.dark,
      systemNavigationBarColor: bar,
      systemNavigationBarIconBrightness: dark
          ? Brightness.light
          : Brightness.dark,
    );
  }
}

/// Fond uni des écrans.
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


/// Transition de page : fondu de 160 ms. Rien si le téléphone demande
/// moins d'animations.
class BcPageTransitions extends PageTransitionsBuilder {
  const BcPageTransitions();

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    final bool reduce = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (reduce) return child;
    return FadeTransition(
      opacity: CurvedAnimation(parent: animation, curve: Curves.easeOut),
      child: child,
    );
  }
}
