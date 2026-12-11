import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'bc_theme.dart';

/// Titre de la maison : blanc, ombre rouge, extrusion bleue.
class BcTitle extends StatelessWidget {
  const BcTitle(
    this.text, {
    super.key,
    this.size = 34,
    this.depth = 1,
    this.align = TextAlign.left,
  });

  final String text;
  final double size;

  /// 1 = ombre rouge + extrusion bleue. 0 = titre simple.
  final double depth;
  final TextAlign align;

  @override
  Widget build(BuildContext context) {
    final TextStyle style = Bc.base.copyWith(
      fontSize: size,
      fontWeight: FontWeight.w800,
      letterSpacing: -0.02 * size,
      height: 1.02,
    );
    if (depth <= 0) {
      return Text(text, style: style, textAlign: align);
    }
    final double unit = math.max(1.0, size * 0.055);
    return Stack(
      clipBehavior: Clip.none,
      children: <Widget>[
        Transform.translate(
          offset: Offset(unit * 1.6, unit * 1.6),
          child: Text(
            text,
            style: style.copyWith(color: Bc.blue.withValues(alpha: 0.9)),
            textAlign: align,
          ),
        ),
        Text(text, style: style, textAlign: align),
      ],
    );
  }
}

/// Pastille rouge de la maison.
class BcPastille extends StatelessWidget {
  const BcPastille({super.key, this.size = 8, this.color});

  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: color ?? Bc.blue,
        shape: BoxShape.circle,
      ),
    );
  }
}

/// Barre blanche : le bouton principal.
class BcBar extends StatelessWidget {
  const BcBar({
    required this.label,
    super.key,
    this.onPressed,
    this.icon,
    this.busy = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final BcIconName? icon;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final bool enabled = onPressed != null && !busy;
    return SizedBox(
      width: double.infinity,
      height: 52,
      child: TextButton(
        onPressed: enabled ? onPressed : null,
        style: TextButton.styleFrom(
          backgroundColor: enabled ? Bc.blue : Bc.blue.withValues(alpha: 0.45),
          foregroundColor: Bc.outgoingText,
          disabledBackgroundColor: Bc.blue.withValues(alpha: 0.35),
          shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.all(Radius.circular(10)),
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            if (busy)
              SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Bc.outgoingText,
                ),
              )
            else if (icon != null)
              BcIcon(name: icon!, size: 20, color: Bc.outgoingText),
            if (busy || icon != null) const SizedBox(width: 10),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.2,
                  color: Bc.outgoingText,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Bouton secondaire, contour fin.
class BcGhost extends StatelessWidget {
  const BcGhost({
    required this.label,
    super.key,
    this.onPressed,
    this.icon,
    this.danger = false,
    this.expand = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final BcIconName? icon;
  final bool danger;
  final bool expand;

  @override
  Widget build(BuildContext context) {
    final Color tone = danger ? Bc.red : Bc.white;
    final Widget content = Row(
      mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
      mainAxisAlignment: expand
          ? MainAxisAlignment.center
          : MainAxisAlignment.start,
      children: <Widget>[
        if (icon != null) ...<Widget>[
          BcIcon(name: icon!, size: 18, color: tone),
          const SizedBox(width: 8),
        ],
        Flexible(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w600,
              color: tone,
            ),
          ),
        ),
      ],
    );

    return TextButton(
      onPressed: onPressed,
      style: TextButton.styleFrom(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        minimumSize: expand
            ? const Size(double.infinity, 46)
            : const Size(0, 44),
        backgroundColor: Bc.surfaceSoft,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
          side: BorderSide(
            color: danger ? Bc.red.withValues(alpha: 0.5) : Bc.line,
          ),
        ),
      ),
      child: content,
    );
  }
}

/// Étiquette discrète.
class BcPill extends StatelessWidget {
  const BcPill({
    required this.label,
    super.key,
    this.active = false,
    this.dot = false,
  });

  final String label;
  final bool active;
  final bool dot;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: active ? Bc.blue.withValues(alpha: 0.14) : Colors.transparent,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: active ? Colors.transparent : Bc.line),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          if (dot) ...<Widget>[BcPastille(size: 6), const SizedBox(width: 6)],
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                letterSpacing: 0.5,
                color: active ? Bc.blueSoft : Bc.muted,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Petit titre de section, en capitales espacées.
class BcSectionTitle extends StatelessWidget {
  const BcSectionTitle(this.label, {super.key, this.trailing});

  final String label;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: <Widget>[
        Text(
          label.toUpperCase(),
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            letterSpacing: 1.6,
            color: Bc.muted,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(child: Container(height: 1, color: Bc.line)),
        if (trailing != null) ...<Widget>[const SizedBox(width: 10), trailing!],
      ],
    );
  }
}

/// Carte sombre, bord fin.
class BcCard extends StatelessWidget {
  const BcCard({
    required this.child,
    super.key,
    this.padding = const EdgeInsets.all(14),
  });

  final Widget child;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: padding,
      decoration: BoxDecoration(
        color: Bc.surface,
        borderRadius: BorderRadius.circular(Bc.radius),
        border: Border.all(color: Bc.line),
      ),
      child: child,
    );
  }
}

enum BcIconName {
  bluetooth,
  lock,
  gear,
  camera,
  gallery,
  send,
  back,
  close,
  eye,
  eyeOff,
  mask,
  trash,
  save,
  check,
  kid,
  key,
  attach,
  mic,
  users,
  play,
  pause,
  file,
  more,
  copy,
  plus,
  search,
  pin,
  archive,
  bell,
  bellOff,
  edit,
  info,
  sun,
  moon,
  userX,
  smile,
  paw,
  cup,
  ball,
  car,
  bulb,
  hash,
  backspace,
  done,
  doneAll,
  clock,
  radioOn,
  radioOff,
  mix,
  shield,
  doc,
  refresh,
}

/// Icônes dessinées au trait fin, sans emoji.
class BcIcon extends StatelessWidget {
  const BcIcon({
    required this.name,
    super.key,
    this.size = 22,
    this.color,
    this.stroke = 1.4,
  });

  final BcIconName name;
  final double size;
  final Color? color;
  final double stroke;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _BcIconPainter(
          name: name,
          color: color ?? Bc.white,
          stroke: stroke,
        ),
      ),
    );
  }
}

class _BcIconPainter extends CustomPainter {
  _BcIconPainter({
    required this.name,
    required this.color,
    required this.stroke,
  });

  final BcIconName name;
  final Color color;
  final double stroke;

  @override
  void paint(Canvas canvas, Size size) {
    final double w = size.width;
    final double h = size.height;
    final Paint p = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final Paint fill = Paint()..color = color;
    Offset pt(double x, double y) => Offset(x * w, y * h);

    switch (name) {
      case BcIconName.bluetooth:
        canvas.drawLine(pt(0.36, 0.12), pt(0.36, 0.88), p);
        final Path path = Path()
          ..moveTo(0.36 * w, 0.12 * h)
          ..lineTo(0.72 * w, 0.36 * h)
          ..lineTo(0.28 * w, 0.64 * h)
          ..moveTo(0.36 * w, 0.88 * h)
          ..lineTo(0.72 * w, 0.64 * h)
          ..lineTo(0.28 * w, 0.36 * h);
        canvas.drawPath(path, p);
      case BcIconName.lock:
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(0.16 * w, 0.44 * h, 0.68 * w, 0.44 * h),
            Radius.circular(0.1 * w),
          ),
          p,
        );
        canvas.drawArc(
          Rect.fromLTWH(0.28 * w, 0.12 * h, 0.44 * w, 0.52 * h),
          math.pi,
          math.pi,
          false,
          p,
        );
        canvas.drawCircle(pt(0.5, 0.64), w * 0.05, fill);
      case BcIconName.gear:
        canvas.drawCircle(pt(0.5, 0.5), w * 0.22, p);
        for (int i = 0; i < 8; i++) {
          final double a = i * math.pi / 4;
          canvas.drawLine(
            Offset(
              w * 0.5 + math.cos(a) * w * 0.32,
              h * 0.5 + math.sin(a) * h * 0.32,
            ),
            Offset(
              w * 0.5 + math.cos(a) * w * 0.45,
              h * 0.5 + math.sin(a) * h * 0.45,
            ),
            p,
          );
        }
      case BcIconName.camera:
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(0.1 * w, 0.3 * h, 0.8 * w, 0.56 * h),
            Radius.circular(0.1 * w),
          ),
          p,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(0.34 * w, 0.18 * h, 0.32 * w, 0.14 * h),
            Radius.circular(0.04 * w),
          ),
          p,
        );
        canvas.drawCircle(pt(0.5, 0.58), w * 0.16, p);
      case BcIconName.gallery:
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(0.12 * w, 0.18 * h, 0.76 * w, 0.64 * h),
            Radius.circular(0.08 * w),
          ),
          p,
        );
        final Path path = Path()
          ..moveTo(0.16 * w, 0.7 * h)
          ..lineTo(0.38 * w, 0.46 * h)
          ..lineTo(0.56 * w, 0.66 * h)
          ..lineTo(0.66 * w, 0.56 * h)
          ..lineTo(0.84 * w, 0.74 * h);
        canvas.drawPath(path, p);
        canvas.drawCircle(pt(0.68, 0.34), w * 0.06, p);
      case BcIconName.send:
        final Path path = Path()
          ..moveTo(0.12 * w, 0.5 * h)
          ..lineTo(0.88 * w, 0.14 * h)
          ..lineTo(0.6 * w, 0.5 * h)
          ..lineTo(0.88 * w, 0.86 * h)
          ..close();
        canvas.drawPath(path, p);
      case BcIconName.back:
        final Path path = Path()
          ..moveTo(0.62 * w, 0.18 * h)
          ..lineTo(0.32 * w, 0.5 * h)
          ..lineTo(0.62 * w, 0.82 * h);
        canvas.drawPath(path, p);
      case BcIconName.close:
        canvas.drawLine(pt(0.22, 0.22), pt(0.78, 0.78), p);
        canvas.drawLine(pt(0.78, 0.22), pt(0.22, 0.78), p);
      case BcIconName.eye:
        final Path path = Path()
          ..moveTo(0.08 * w, 0.5 * h)
          ..quadraticBezierTo(0.5 * w, 0.1 * h, 0.92 * w, 0.5 * h)
          ..quadraticBezierTo(0.5 * w, 0.9 * h, 0.08 * w, 0.5 * h);
        canvas.drawPath(path, p);
        canvas.drawCircle(pt(0.5, 0.5), w * 0.12, p);
      case BcIconName.eyeOff:
        final Path path = Path()
          ..moveTo(0.08 * w, 0.5 * h)
          ..quadraticBezierTo(0.5 * w, 0.12 * h, 0.92 * w, 0.5 * h);
        canvas.drawPath(path, p);
        canvas.drawLine(pt(0.14, 0.82), pt(0.86, 0.18), p);
      case BcIconName.mask:
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(0.12 * w, 0.24 * h, 0.76 * w, 0.5 * h),
            Radius.circular(0.2 * w),
          ),
          p,
        );
        canvas.drawLine(pt(0.28, 0.5), pt(0.42, 0.5), p);
        canvas.drawLine(pt(0.58, 0.5), pt(0.72, 0.5), p);
        canvas.drawArc(
          Rect.fromLTWH(0.38 * w, 0.5 * h, 0.24 * w, 0.16 * h),
          0.15,
          math.pi - 0.3,
          false,
          p,
        );
      case BcIconName.trash:
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(0.24 * w, 0.3 * h, 0.52 * w, 0.56 * h),
            Radius.circular(0.06 * w),
          ),
          p,
        );
        canvas.drawLine(pt(0.14, 0.3), pt(0.86, 0.3), p);
        canvas.drawLine(pt(0.4, 0.2), pt(0.6, 0.2), p);
        canvas.drawLine(pt(0.42, 0.46), pt(0.42, 0.72), p);
        canvas.drawLine(pt(0.58, 0.46), pt(0.58, 0.72), p);
      case BcIconName.save:
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(0.16 * w, 0.16 * h, 0.68 * w, 0.68 * h),
            Radius.circular(0.06 * w),
          ),
          p,
        );
        canvas.drawLine(pt(0.4, 0.18), pt(0.4, 0.44), p);
        canvas.drawLine(pt(0.4, 0.44), pt(0.64, 0.44), p);
        canvas.drawLine(pt(0.64, 0.44), pt(0.64, 0.18), p);
        canvas.drawLine(pt(0.34, 0.72), pt(0.66, 0.72), p);
      case BcIconName.check:
        final Path path = Path()
          ..moveTo(0.18 * w, 0.54 * h)
          ..lineTo(0.42 * w, 0.76 * h)
          ..lineTo(0.84 * w, 0.26 * h);
        canvas.drawPath(path, p);
      case BcIconName.kid:
        canvas.drawCircle(pt(0.5, 0.32), w * 0.16, p);
        canvas.drawArc(
          Rect.fromLTWH(0.18 * w, 0.56 * h, 0.64 * w, 0.6 * h),
          math.pi,
          math.pi,
          false,
          p,
        );
      case BcIconName.key:
        canvas.drawCircle(pt(0.32, 0.36), w * 0.15, p);
        canvas.drawLine(pt(0.43, 0.47), pt(0.82, 0.86), p);
        canvas.drawLine(pt(0.66, 0.7), pt(0.76, 0.6), p);
      case BcIconName.attach:
        final Path path = Path()
          ..moveTo(0.68 * w, 0.44 * h)
          ..cubicTo(0.68 * w, 0.66 * h, 0.5 * w, 0.82 * h, 0.34 * w, 0.72 * h)
          ..cubicTo(0.18 * w, 0.6 * h, 0.28 * w, 0.4 * h, 0.44 * w, 0.32 * h)
          ..lineTo(0.7 * w, 0.22 * h);
        canvas.drawPath(path, p);
        canvas.drawLine(pt(0.44, 0.34), pt(0.5, 0.66), p);
      case BcIconName.mic:
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(0.38 * w, 0.14 * h, 0.24 * w, 0.42 * h),
            Radius.circular(0.12 * w),
          ),
          p,
        );
        canvas.drawArc(
          Rect.fromLTWH(0.28 * w, 0.36 * h, 0.44 * w, 0.3 * h),
          0,
          math.pi,
          false,
          p,
        );
        canvas.drawLine(pt(0.5, 0.66), pt(0.5, 0.8), p);
        canvas.drawLine(pt(0.38, 0.8), pt(0.62, 0.8), p);
      case BcIconName.users:
        canvas.drawCircle(pt(0.36, 0.34), w * 0.13, p);
        canvas.drawArc(
          Rect.fromLTWH(0.14 * w, 0.56 * h, 0.44 * w, 0.4 * h),
          math.pi,
          math.pi,
          false,
          p,
        );
        canvas.drawCircle(pt(0.72, 0.38), w * 0.1, p);
        canvas.drawArc(
          Rect.fromLTWH(0.54 * w, 0.56 * h, 0.34 * w, 0.34 * h),
          math.pi,
          math.pi,
          false,
          p,
        );
      case BcIconName.play:
        final Path path = Path()
          ..moveTo(0.34 * w, 0.2 * h)
          ..lineTo(0.82 * w, 0.5 * h)
          ..lineTo(0.34 * w, 0.8 * h)
          ..close();
        canvas.drawPath(path, fill..style = PaintingStyle.fill);
      case BcIconName.pause:
        canvas.drawRect(
          Rect.fromLTWH(0.32 * w, 0.24 * h, 0.1 * w, 0.52 * h),
          fill,
        );
        canvas.drawRect(
          Rect.fromLTWH(0.58 * w, 0.24 * h, 0.1 * w, 0.52 * h),
          fill,
        );
      case BcIconName.file:
        final Path path = Path()
          ..moveTo(0.26 * w, 0.12 * h)
          ..lineTo(0.58 * w, 0.12 * h)
          ..lineTo(0.74 * w, 0.3 * h)
          ..lineTo(0.74 * w, 0.88 * h)
          ..lineTo(0.26 * w, 0.88 * h)
          ..close();
        canvas.drawPath(path, p);
        canvas.drawLine(pt(0.58, 0.12), pt(0.58, 0.3), p);
        canvas.drawLine(pt(0.58, 0.3), pt(0.74, 0.3), p);
      case BcIconName.more:
        for (final double x in <double>[0.3, 0.5, 0.7]) {
          canvas.drawCircle(pt(x, 0.5), w * 0.045, fill);
        }
      case BcIconName.copy:
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(0.16 * w, 0.16 * h, 0.5 * w, 0.5 * h),
            Radius.circular(0.05 * w),
          ),
          p,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(0.34 * w, 0.34 * h, 0.5 * w, 0.5 * h),
            Radius.circular(0.05 * w),
          ),
          p,
        );
      case BcIconName.plus:
        canvas.drawLine(pt(0.24, 0.5), pt(0.76, 0.5), p);
        canvas.drawLine(pt(0.5, 0.24), pt(0.5, 0.76), p);
      case BcIconName.search:
        canvas.drawCircle(pt(0.44, 0.44), w * 0.26, p);
        canvas.drawLine(pt(0.64, 0.64), pt(0.86, 0.86), p);
      case BcIconName.pin:
        final Path path = Path()
          ..moveTo(0.36 * w, 0.22 * h)
          ..lineTo(0.64 * w, 0.22 * h)
          ..lineTo(0.58 * w, 0.5 * h)
          ..lineTo(0.72 * w, 0.62 * h)
          ..lineTo(0.28 * w, 0.62 * h)
          ..lineTo(0.42 * w, 0.5 * h)
          ..close();
        canvas.drawPath(path, p);
        canvas.drawLine(pt(0.5, 0.62), pt(0.5, 0.86), p);
      case BcIconName.archive:
        canvas.drawRect(
          Rect.fromLTWH(0.16 * w, 0.26 * h, 0.68 * w, 0.12 * h),
          p,
        );
        final Path path = Path()
          ..moveTo(0.22 * w, 0.38 * h)
          ..lineTo(0.26 * w, 0.8 * h)
          ..lineTo(0.74 * w, 0.8 * h)
          ..lineTo(0.78 * w, 0.38 * h);
        canvas.drawPath(path, p);
        canvas.drawLine(pt(0.42, 0.54), pt(0.58, 0.54), p);
      case BcIconName.bell:
        final Path path = Path()
          ..moveTo(0.26 * w, 0.66 * h)
          ..lineTo(0.3 * w, 0.36 * h)
          ..quadraticBezierTo(0.5 * w, 0.08 * h, 0.7 * w, 0.36 * h)
          ..lineTo(0.74 * w, 0.66 * h)
          ..close();
        canvas.drawPath(path, p);
        canvas.drawLine(pt(0.2, 0.66), pt(0.8, 0.66), p);
        canvas.drawArc(
          Rect.fromLTWH(0.42 * w, 0.66 * h, 0.16 * w, 0.18 * h),
          0,
          math.pi,
          false,
          p,
        );
      case BcIconName.bellOff:
        final Path path = Path()
          ..moveTo(0.26 * w, 0.66 * h)
          ..lineTo(0.3 * w, 0.36 * h)
          ..quadraticBezierTo(0.5 * w, 0.08 * h, 0.7 * w, 0.36 * h)
          ..lineTo(0.74 * w, 0.66 * h);
        canvas.drawPath(path, p);
        canvas.drawLine(pt(0.2, 0.66), pt(0.8, 0.66), p);
        canvas.drawLine(pt(0.16, 0.16), pt(0.84, 0.84), p);
      case BcIconName.edit:
        final Path path = Path()
          ..moveTo(0.2 * w, 0.8 * h)
          ..lineTo(0.26 * w, 0.62 * h)
          ..lineTo(0.68 * w, 0.2 * h)
          ..lineTo(0.8 * w, 0.32 * h)
          ..lineTo(0.38 * w, 0.74 * h)
          ..close();
        canvas.drawPath(path, p);
        canvas.drawLine(pt(0.62, 0.26), pt(0.74, 0.38), p);
      case BcIconName.info:
        canvas.drawCircle(pt(0.5, 0.5), w * 0.34, p);
        canvas.drawLine(pt(0.5, 0.44), pt(0.5, 0.7), p);
        canvas.drawCircle(pt(0.5, 0.32), w * 0.035, fill);
      case BcIconName.sun:
        canvas.drawCircle(pt(0.5, 0.5), w * 0.18, p);
        for (int i = 0; i < 8; i++) {
          final double a = i * math.pi / 4;
          canvas.drawLine(
            Offset(
              w * 0.5 + math.cos(a) * w * 0.3,
              h * 0.5 + math.sin(a) * h * 0.3,
            ),
            Offset(
              w * 0.5 + math.cos(a) * w * 0.42,
              h * 0.5 + math.sin(a) * h * 0.42,
            ),
            p,
          );
        }
      case BcIconName.moon:
        final Path path = Path()
          ..moveTo(0.62 * w, 0.16 * h)
          ..quadraticBezierTo(0.24 * w, 0.3 * h, 0.34 * w, 0.62 * h)
          ..quadraticBezierTo(0.44 * w, 0.88 * h, 0.78 * w, 0.8 * h)
          ..quadraticBezierTo(0.5 * w, 0.66 * h, 0.62 * w, 0.16 * h);
        canvas.drawPath(path, p);
      case BcIconName.userX:
        canvas.drawCircle(pt(0.4, 0.32), w * 0.15, p);
        canvas.drawArc(
          Rect.fromLTWH(0.16 * w, 0.56 * h, 0.48 * w, 0.42 * h),
          math.pi,
          math.pi,
          false,
          p,
        );
        canvas.drawLine(pt(0.7, 0.4), pt(0.86, 0.56), p);
        canvas.drawLine(pt(0.86, 0.4), pt(0.7, 0.56), p);
      case BcIconName.smile:
        canvas.drawCircle(pt(0.5, 0.5), w * 0.36, p);
        canvas.drawCircle(pt(0.38, 0.42), w * 0.035, fill);
        canvas.drawCircle(pt(0.62, 0.42), w * 0.035, fill);
        canvas.drawArc(
          Rect.fromLTWH(0.32 * w, 0.48 * h, 0.36 * w, 0.24 * h),
          0.2,
          math.pi - 0.4,
          false,
          p,
        );
      case BcIconName.paw:
        canvas.drawCircle(pt(0.5, 0.62), w * 0.16, p);
        for (final Offset at in <Offset>[
          Offset(0.26, 0.42),
          Offset(0.42, 0.3),
          Offset(0.58, 0.3),
          Offset(0.74, 0.42),
        ]) {
          canvas.drawCircle(pt(at.dx, at.dy), w * 0.075, p);
        }
      case BcIconName.cup:
        final Path path = Path()
          ..moveTo(0.18 * w, 0.34 * h)
          ..lineTo(0.68 * w, 0.34 * h)
          ..lineTo(0.64 * w, 0.8 * h)
          ..lineTo(0.22 * w, 0.8 * h)
          ..close();
        canvas.drawPath(path, p);
        canvas.drawArc(
          Rect.fromLTWH(0.64 * w, 0.42 * h, 0.2 * w, 0.22 * h),
          -math.pi / 2,
          math.pi,
          false,
          p,
        );
        canvas.drawLine(pt(0.14, 0.88), pt(0.72, 0.88), p);
      case BcIconName.ball:
        canvas.drawCircle(pt(0.5, 0.5), w * 0.36, p);
        canvas.drawArc(
          Rect.fromLTWH(0.3 * w, 0.3 * h, 0.4 * w, 0.4 * h),
          -0.6,
          2.2,
          false,
          p,
        );
        canvas.drawLine(pt(0.28, 0.3), pt(0.6, 0.5), p);
        canvas.drawLine(pt(0.6, 0.5), pt(0.34, 0.7), p);
      case BcIconName.car:
        final Path body = Path()
          ..moveTo(0.12 * w, 0.64 * h)
          ..lineTo(0.12 * w, 0.5 * h)
          ..lineTo(0.26 * w, 0.5 * h)
          ..lineTo(0.36 * w, 0.34 * h)
          ..lineTo(0.66 * w, 0.34 * h)
          ..lineTo(0.78 * w, 0.5 * h)
          ..lineTo(0.88 * w, 0.5 * h)
          ..lineTo(0.88 * w, 0.64 * h)
          ..close();
        canvas.drawPath(body, p);
        canvas.drawCircle(pt(0.3, 0.68), w * 0.08, p);
        canvas.drawCircle(pt(0.7, 0.68), w * 0.08, p);
      case BcIconName.bulb:
        canvas.drawCircle(pt(0.5, 0.4), w * 0.22, p);
        canvas.drawLine(pt(0.42, 0.6), pt(0.42, 0.72), p);
        canvas.drawLine(pt(0.58, 0.6), pt(0.58, 0.72), p);
        canvas.drawLine(pt(0.4, 0.8), pt(0.6, 0.8), p);
        canvas.drawLine(pt(0.46, 0.88), pt(0.54, 0.88), p);
      case BcIconName.hash:
        canvas.drawLine(pt(0.38, 0.16), pt(0.3, 0.84), p);
        canvas.drawLine(pt(0.66, 0.16), pt(0.58, 0.84), p);
        canvas.drawLine(pt(0.2, 0.38), pt(0.84, 0.38), p);
        canvas.drawLine(pt(0.16, 0.64), pt(0.8, 0.64), p);
      case BcIconName.backspace:
        final Path path = Path()
          ..moveTo(0.42 * w, 0.24 * h)
          ..lineTo(0.88 * w, 0.24 * h)
          ..lineTo(0.88 * w, 0.76 * h)
          ..lineTo(0.42 * w, 0.76 * h)
          ..lineTo(0.12 * w, 0.5 * h)
          ..close();
        canvas.drawPath(path, p);
        canvas.drawLine(pt(0.5, 0.4), pt(0.72, 0.6), p);
        canvas.drawLine(pt(0.72, 0.4), pt(0.5, 0.6), p);
      case BcIconName.done:
        final Path path = Path()
          ..moveTo(0.22 * w, 0.52 * h)
          ..lineTo(0.42 * w, 0.72 * h)
          ..lineTo(0.78 * w, 0.3 * h);
        canvas.drawPath(path, p);
      case BcIconName.doneAll:
        canvas.drawPath(
          Path()
            ..moveTo(0.1 * w, 0.52 * h)
            ..lineTo(0.26 * w, 0.7 * h)
            ..lineTo(0.52 * w, 0.4 * h),
          p,
        );
        canvas.drawPath(
          Path()
            ..moveTo(0.36 * w, 0.52 * h)
            ..lineTo(0.62 * w, 0.8 * h)
            ..lineTo(0.94 * w, 0.3 * h),
          p,
        );
      case BcIconName.clock:
        canvas.drawCircle(pt(0.5, 0.5), w * 0.34, p);
        canvas.drawLine(pt(0.5, 0.3), pt(0.5, 0.52), p);
        canvas.drawLine(pt(0.5, 0.52), pt(0.66, 0.62), p);
      case BcIconName.radioOn:
        canvas.drawCircle(pt(0.5, 0.5), w * 0.34, p);
        canvas.drawCircle(pt(0.5, 0.5), w * 0.18, fill);
      case BcIconName.radioOff:
        canvas.drawCircle(pt(0.5, 0.5), w * 0.34, p);
      case BcIconName.mix:
        canvas.drawCircle(pt(0.38, 0.5), w * 0.26, p);
        canvas.drawCircle(pt(0.62, 0.5), w * 0.26, p);
        canvas.drawCircle(pt(0.5, 0.5), w * 0.06, fill);
      case BcIconName.shield:
        final Path path = Path()
          ..moveTo(0.5 * w, 0.1 * h)
          ..lineTo(0.82 * w, 0.24 * h)
          ..lineTo(0.78 * w, 0.62 * h)
          ..quadraticBezierTo(0.66 * w, 0.82 * h, 0.5 * w, 0.9 * h)
          ..quadraticBezierTo(0.34 * w, 0.82 * h, 0.22 * w, 0.62 * h)
          ..lineTo(0.18 * w, 0.24 * h)
          ..close();
        canvas.drawPath(path, p);
        canvas.drawPath(
          Path()
            ..moveTo(0.34 * w, 0.5 * h)
            ..lineTo(0.46 * w, 0.62 * h)
            ..lineTo(0.68 * w, 0.36 * h),
          p,
        );
      case BcIconName.doc:
        final Path path = Path()
          ..moveTo(0.26 * w, 0.1 * h)
          ..lineTo(0.6 * w, 0.1 * h)
          ..lineTo(0.76 * w, 0.28 * h)
          ..lineTo(0.76 * w, 0.9 * h)
          ..lineTo(0.26 * w, 0.9 * h)
          ..close();
        canvas.drawPath(path, p);
        canvas.drawLine(pt(0.6, 0.1), pt(0.6, 0.28), p);
        canvas.drawLine(pt(0.6, 0.28), pt(0.76, 0.28), p);
        for (final double y in <double>[0.46, 0.6, 0.74]) {
          canvas.drawLine(pt(0.36, y), pt(0.66, y), p);
        }
      case BcIconName.refresh:
        canvas.drawArc(
          Rect.fromLTWH(0.2 * w, 0.2 * h, 0.6 * w, 0.6 * h),
          -math.pi * 0.35,
          math.pi * 1.6,
          false,
          p,
        );
        canvas.drawPath(
          Path()
            ..moveTo(0.66 * w, 0.14 * h)
            ..lineTo(0.82 * w, 0.28 * h)
            ..lineTo(0.62 * w, 0.32 * h),
          p,
        );
    }
  }

  @override
  bool shouldRepaint(covariant _BcIconPainter oldDelegate) =>
      oldDelegate.name != name ||
      oldDelegate.color != color ||
      oldDelegate.stroke != stroke;
}
