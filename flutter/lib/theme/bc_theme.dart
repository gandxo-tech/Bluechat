import 'package:flutter/material.dart';

/// Palette de la maison : noir, grille fine, blanc, rouge, bleu.
class Bc {
  static const Color bg = Color(0xFF05070C);
  static const Color surface = Color(0xFF0B1018);
  static const Color surfaceSoft = Color(0xFF101722);
  static const Color line = Color(0xFF1C2432);
  static const Color white = Color(0xFFF4F7FB);
  static const Color muted = Color(0xFF8B94A6);
  static const Color red = Color(0xFFDE3324);
  static const Color blue = Color(0xFF1F55F2);
  static const Color blueSoft = Color(0xFF7CA3FF);

  static const double radius = 14;

  static const TextStyle base = TextStyle(
    color: white,
    height: 1.35,
    letterSpacing: 0.1,
  );

  static ThemeData theme() {
    final ThemeData baseTheme = ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      scaffoldBackgroundColor: bg,
      canvasColor: bg,
      colorScheme: const ColorScheme.dark(
        surface: bg,
        primary: white,
        onPrimary: bg,
        secondary: blue,
        onSecondary: white,
        error: red,
        onSurface: white,
      ),
    );

    return baseTheme.copyWith(
      textTheme: baseTheme.textTheme.apply(
        bodyColor: white,
        displayColor: white,
        fontFamilyFallback: const <String>['Roboto', 'sans-serif'],
      ),
      splashFactory: InkSparkle.splashFactory,
      inputDecorationTheme: const InputDecorationTheme(
        filled: true,
        fillColor: surfaceSoft,
        hintStyle: TextStyle(color: muted, fontSize: 14),
        labelStyle: TextStyle(color: muted, fontSize: 13),
        contentPadding: EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.all(Radius.circular(12)),
          borderSide: BorderSide(color: line),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.all(Radius.circular(12)),
          borderSide: BorderSide(color: line),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.all(Radius.circular(12)),
          borderSide: BorderSide(color: blueSoft),
        ),
      ),
      snackBarTheme: const SnackBarThemeData(
        backgroundColor: surfaceSoft,
        contentTextStyle: TextStyle(color: white, fontSize: 13),
        behavior: SnackBarBehavior.floating,
      ),
      dividerTheme: const DividerThemeData(color: line, thickness: 1),
    );
  }
}

/// Fond noir + grille fine.
class GridPainter extends CustomPainter {
  const GridPainter({this.step = 28, this.opacity = 0.05});

  final double step;
  final double opacity;

  @override
  void paint(Canvas canvas, Size size) {
    final Paint paint = Paint()
      ..color = Bc.white.withValues(alpha: opacity)
      ..strokeWidth = 0.7;

    for (double x = 0; x <= size.width; x += step) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), paint);
    }
    for (double y = 0; y <= size.height; y += step) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
    }
    // Deux repères discrets pour signer le fond.
    final Paint accent = Paint()
      ..color = Bc.blue.withValues(alpha: opacity * 1.8)
      ..strokeWidth = 0.9;
    canvas.drawLine(Offset(0, step * 2), Offset(size.width, step * 2), accent);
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
        const Positioned.fill(child: ColoredBox(color: Bc.bg)),
        Positioned.fill(
          child: CustomPaint(painter: GridPainter(opacity: opacity)),
        ),
        Positioned.fill(child: child),
      ],
    );
  }
}
