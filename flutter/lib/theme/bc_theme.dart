import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/models.dart';

/// Palette de la maison : bleu profond en accent, fond clair ou sombre.
///
/// Les couleurs sont des champs statiques : [apply] est appelé au démarrage et
/// à chaque changement d'apparence. L'arbre est reconstruit avec une clé de
/// mode, donc tous les widgets relisent la palette.
class Bc {
  static const double radius = 14;

  static bool isDark = true;

  static Color bg = const Color(0xFF070C16);
  static Color surface = const Color(0xFF0F1726);
  static Color surfaceSoft = const Color(0xFF16213A);
  static Color line = const Color(0xFF22304A);
  static Color white = const Color(0xFFF2F6FC);
  static Color muted = const Color(0xFF94A3BC);
  static Color red = const Color(0xFFFF5A4E);
  static Color blue = const Color(0xFF2E6BFF);
  static Color blueSoft = const Color(0xFF76A2FF);
  static Color grid = const Color(0xFF7C9CC8);
  static double gridOpacity = 0.05;

  static Color outgoing = const Color(0xFF1E4FD8);
  static Color outgoingText = const Color(0xFFFFFFFF);
  static Color incoming = const Color(0xFF141F33);
  static Color incomingText = const Color(0xFFF2F6FC);

  static TextStyle get base => TextStyle(
        color: white,
        height: 1.35,
        letterSpacing: 0.1,
      );

  static void apply(Brightness brightness) {
    isDark = brightness == Brightness.dark;
    if (isDark) {
      bg = const Color(0xFF070C16);
      surface = const Color(0xFF0F1726);
      surfaceSoft = const Color(0xFF16213A);
      line = const Color(0xFF22304A);
      white = const Color(0xFFF2F6FC);
      muted = const Color(0xFF94A3BC);
      red = const Color(0xFFFF5A4E);
      blue = const Color(0xFF2E6BFF);
      blueSoft = const Color(0xFF76A2FF);
      grid = const Color(0xFF7C9CC8);
      gridOpacity = 0.05;
      outgoing = const Color(0xFF1E4FD8);
      outgoingText = const Color(0xFFFFFFFF);
      incoming = const Color(0xFF141F33);
      incomingText = const Color(0xFFF2F6FC);
    } else {
      bg = const Color(0xFFF3F6FC);
      surface = const Color(0xFFFFFFFF);
      surfaceSoft = const Color(0xFFE7EEFA);
      line = const Color(0xFFD3DEED);
      white = const Color(0xFF0B1B33);
      muted = const Color(0xFF5B6B83);
      red = const Color(0xFFC0271D);
      blue = const Color(0xFF1D4ED8);
      blueSoft = const Color(0xFF2453C9);
      grid = const Color(0xFF1B3A66);
      gridOpacity = 0.055;
      outgoing = const Color(0xFF1D4ED8);
      outgoingText = const Color(0xFFFFFFFF);
      incoming = const Color(0xFFFFFFFF);
      incomingText = const Color(0xFF0B1B33);
    }
  }

  static ThemeData theme(Brightness brightness) {
    final bool dark = brightness == Brightness.dark;
    final Color background = dark ? const Color(0xFF070C16) : const Color(0xFFF3F6FC);
    final Color card = dark ? const Color(0xFF0F1726) : const Color(0xFFFFFFFF);
    final Color soft = dark ? const Color(0xFF16213A) : const Color(0xFFE7EEFA);
    final Color border = dark ? const Color(0xFF22304A) : const Color(0xFFD3DEED);
    final Color ink = dark ? const Color(0xFFF2F6FC) : const Color(0xFF0B1B33);
    final Color quiet = dark ? const Color(0xFF94A3BC) : const Color(0xFF5B6B83);
    final Color accent = dark ? const Color(0xFF2E6BFF) : const Color(0xFF1D4ED8);
    final Color danger = dark ? const Color(0xFFFF5A4E) : const Color(0xFFC0271D);

    final ColorScheme scheme = ColorScheme(
      brightness: brightness,
      primary: accent,
      onPrimary: Colors.white,
      secondary: accent,
      onSecondary: Colors.white,
      error: danger,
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
      fontFamilyFallback: const <String>['Roboto', 'sans-serif'],
    );

    return base.copyWith(
      textTheme: base.textTheme.apply(bodyColor: ink, displayColor: ink),
      splashFactory: InkSparkle.splashFactory,
      appBarTheme: AppBarTheme(
        backgroundColor: background,
        surfaceTintColor: Colors.transparent,
        foregroundColor: ink,
        elevation: 0,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: card,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        titleTextStyle: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: ink),
        contentTextStyle: TextStyle(fontSize: 13.5, height: 1.5, color: quiet),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: card,
        surfaceTintColor: Colors.transparent,
        modalBarrierColor: Colors.black.withValues(alpha: 0.45),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: soft,
        hintStyle: TextStyle(color: quiet, fontSize: 14),
        labelStyle: TextStyle(color: quiet, fontSize: 13),
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        border: OutlineInputBorder(
          borderRadius: const BorderRadius.all(Radius.circular(12)),
          borderSide: BorderSide(color: border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: const BorderRadius.all(Radius.circular(12)),
          borderSide: BorderSide(color: border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: const BorderRadius.all(Radius.circular(12)),
          borderSide: BorderSide(color: accent),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: dark ? soft : const Color(0xFF0B1B33),
        contentTextStyle: const TextStyle(color: Colors.white, fontSize: 13),
        behavior: SnackBarBehavior.floating,
      ),
      dividerTheme: DividerThemeData(color: border, thickness: 1),
      sliderTheme: base.sliderTheme.copyWith(activeTrackColor: accent, thumbColor: accent),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith(
          (Set<WidgetState> states) => states.contains(WidgetState.selected) ? Colors.white : quiet,
        ),
        trackColor: WidgetStateProperty.resolveWith(
          (Set<WidgetState> states) =>
              states.contains(WidgetState.selected) ? accent : border,
        ),
      ),
      iconTheme: IconThemeData(color: ink),
      textSelectionTheme: TextSelectionThemeData(cursorColor: accent, selectionColor: accent.withValues(alpha: 0.28)),
    );
  }

  /// Barre système assortie au thème.
  static SystemUiOverlayStyle overlay(Brightness brightness) {
    final bool dark = brightness == Brightness.dark;
    final Color bar = dark ? const Color(0xFF070C16) : const Color(0xFFF3F6FC);
    return SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: dark ? Brightness.light : Brightness.dark,
      systemNavigationBarColor: bar,
      systemNavigationBarIconBrightness: dark ? Brightness.light : Brightness.dark,
    );
  }
}

/// Fond + grille fine en filigrane.
class GridPainter extends CustomPainter {
  const GridPainter({this.step = 30, this.opacity = 0.05});

  final double step;
  final double opacity;

  @override
  void paint(Canvas canvas, Size size) {
    final Paint paint = Paint()
      ..color = Bc.grid.withValues(alpha: Bc.gridOpacity * 0.6)
      ..strokeWidth = 0.7;

    for (double x = 0; x <= size.width; x += step) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), paint);
    }
    for (double y = 0; y <= size.height; y += step) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
    }
  }

  @override
  bool shouldRepaint(covariant GridPainter oldDelegate) =>
      oldDelegate.step != step || oldDelegate.opacity != opacity;
}

class GridBackground extends StatelessWidget {
  const GridBackground({required this.child, super.key, this.opacity = 0.05});

  final Widget child;
  final double opacity;

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: <Widget>[
        Positioned.fill(child: ColoredBox(color: Bc.bg)),
        Positioned.fill(child: CustomPaint(painter: const GridPainter())),
        Positioned.fill(child: child),
      ],
    );
  }
}

/// Raccourcis d'apparence pour les écrans.
extension BcContext on BuildContext {
  BcThemeMode get themeMode => Theme.of(this).brightness == Brightness.dark
      ? BcThemeMode.dark
      : BcThemeMode.light;
}
