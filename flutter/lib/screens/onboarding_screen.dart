import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/bc_theme.dart';
import '../theme/bc_widgets.dart';

class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({required this.onFinish, super.key});

  final VoidCallback onFinish;

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final PageController _controller = PageController();
  int _index = 0;

  static const List<_Slide> _slides = <_Slide>[
    _Slide(
      title: 'De téléphone\nen téléphone',
      body:
          'Bluechat passe de main à main, par Bluetooth. Pas de serveur, pas de réseau : chaque téléphone relaie le message.',
      art: _ArtKind.relay,
    ),
    _Slide(
      title: 'Sans réseau,\nsans compte',
      body:
          'Aucune connexion, aucun email, aucune inscription en ligne. Ce qui est écrit reste sur les appareils.',
      art: _ArtKind.offline,
    ),
    _Slide(
      title: 'Un pseudo,\nc\'est tout',
      body:
          'Un pseudo, une photo et une phrase. Ton code à 6 chiffres verrouille l\'application.',
      art: _ArtKind.identity,
    ),
  ];

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _next() {
    if (_index < _slides.length - 1) {
      _controller.nextPage(
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOutCubic,
      );
    } else {
      widget.onFinish();
    }
  }

  @override
  Widget build(BuildContext context) {
    final bool last = _index == _slides.length - 1;

    return Scaffold(
      body: GridBackground(
        child: SafeArea(
          child: Column(
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.fromLTRB(22, 18, 22, 6),
                child: Row(
                  children: <Widget>[
                    const BcPastille(),
                    const SizedBox(width: 10),
                    const BcTitle('Bluechat', size: 22),
                    const Spacer(),
                    Text(
                      '0${_index + 1} / 0${_slides.length}',
                      style: const TextStyle(
                        fontSize: 11,
                        letterSpacing: 2,
                        fontWeight: FontWeight.w600,
                        color: Bc.muted,
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: PageView.builder(
                  controller: _controller,
                  itemCount: _slides.length,
                  onPageChanged: (int value) => setState(() => _index = value),
                  itemBuilder: (BuildContext context, int i) =>
                      _SlideView(slide: _slides[i]),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(22, 8, 22, 22),
                child: Column(
                  children: <Widget>[
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: List<Widget>.generate(_slides.length, (int i) {
                        final bool on = i == _index;
                        return AnimatedContainer(
                          duration: const Duration(milliseconds: 200),
                          margin: const EdgeInsets.symmetric(horizontal: 3),
                          width: on ? 26 : 8,
                          height: 3,
                          decoration: BoxDecoration(
                            color: on ? Bc.white : Bc.line,
                            borderRadius: BorderRadius.circular(2),
                          ),
                        );
                      }),
                    ),
                    const SizedBox(height: 18),
                    BcBar(
                      label: last ? 'Créer mon pseudo' : 'Suivant',
                      icon: last ? null : BcIconName.send,
                      onPressed: _next,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

enum _ArtKind { relay, offline, identity }

class _Slide {
  const _Slide({required this.title, required this.body, required this.art});

  final String title;
  final String body;
  final _ArtKind art;
}

class _SlideView extends StatelessWidget {
  const _SlideView({required this.slide});

  final _Slide slide;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final double artHeight = math.min(
          280,
          math.max(180, constraints.maxHeight * 0.46),
        );
        return SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(22, 10, 22, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              SizedBox(
                height: artHeight,
                child: CustomPaint(
                  painter: _IllustrationPainter(kind: slide.art),
                  size: Size.infinite,
                ),
              ),
              const SizedBox(height: 26),
              BcTitle(slide.title, size: 34),
              const SizedBox(height: 14),
              Text(
                slide.body,
                style: const TextStyle(
                  fontSize: 14.5,
                  height: 1.55,
                  color: Bc.muted,
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Illustrations dessinées au trait fin, sans image ni emoji.
class _IllustrationPainter extends CustomPainter {
  _IllustrationPainter({required this.kind});

  final _ArtKind kind;

  @override
  void paint(Canvas canvas, Size size) {
    final Paint line = Paint()
      ..color = Bc.white.withValues(alpha: 0.85)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final Paint faint = Paint()
      ..color = Bc.white.withValues(alpha: 0.22)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;
    final Paint blue = Paint()
      ..color = Bc.blue
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8;
    final Paint blueFill = Paint()..color = Bc.blue.withValues(alpha: 0.22);
    final Paint redFill = Paint()..color = Bc.red;

    final double w = size.width;
    final double h = size.height;
    final Offset center = Offset(w / 2, h / 2);

    // Cadre de repère, comme une planche de dessin.
    canvas.drawLine(Offset(0, h - 1), Offset(w, h - 1), faint);

    switch (kind) {
      case _ArtKind.relay:
        _phone(canvas, line, faint, Offset(w * 0.13, h * 0.24), 0.62);
        _phone(canvas, line, faint, Offset(w * 0.61, h * 0.34), 0.62);
        final double midY = h * 0.5;
        for (int i = 1; i <= 3; i++) {
          final Path arc = Path()
            ..moveTo(w * 0.3 + i * 10, midY - 8 - i * 12)
            ..quadraticBezierTo(w * 0.5, midY - 26 - i * 16, w * 0.7 - i * 10, midY - 8 - i * 12);
          canvas.drawPath(arc, i == 1 ? blue : faint);
        }
        canvas.drawCircle(center, 4, redFill);
        canvas.drawLine(
          Offset(w * 0.34, midY + 26),
          Offset(w * 0.66, midY + 26),
          faint,
        );
        canvas.drawCircle(Offset(w * 0.5, midY + 26), 2.5, redFill);
      case _ArtKind.offline:
        _phone(canvas, line, faint, Offset(w * 0.18, h * 0.3), 0.66);
        final Offset tower = Offset(w * 0.72, h * 0.42);
        canvas.drawLine(tower, Offset(tower.dx, tower.dy + h * 0.18), faint);
        canvas.drawLine(
          Offset(tower.dx - w * 0.05, tower.dy + h * 0.18),
          Offset(tower.dx + w * 0.05, tower.dy + h * 0.18),
          faint,
        );
        canvas.drawCircle(tower, 3, redFill);
        for (int i = 1; i <= 3; i++) {
          final double r = i * 18;
          canvas.drawArc(
            Rect.fromCircle(center: Offset(tower.dx, tower.dy - 6), radius: r),
            -math.pi * 0.85,
            math.pi * 0.7,
            false,
            i == 2 ? blue : faint,
          );
        }
        canvas.drawLine(
          Offset(w * 0.58, h * 0.72),
          Offset(w * 0.88, h * 0.24),
          redFill..strokeWidth = 2,
        );
        canvas.drawLine(
          Offset(w * 0.2, h * 0.14),
          Offset(w * 0.28, h * 0.14),
          blue,
        );
      case _ArtKind.identity:
        final Rect card = Rect.fromLTWH(w * 0.1, h * 0.3, w * 0.8, h * 0.42);
        canvas.drawRRect(
          RRect.fromRectAndRadius(card, const Radius.circular(14)),
          line,
        );
        canvas.drawCircle(Offset(card.left + 42, card.top + 40), 20, blue);
        canvas.drawCircle(Offset(card.left + 42, card.top + 34), 6.5, blue);
        canvas.drawArc(
          Rect.fromLTWH(card.left + 28, card.top + 44, 28, 26),
          math.pi,
          math.pi,
          false,
          blue,
        );
        canvas.drawLine(
          Offset(card.left + 78, card.top + 30),
          Offset(card.right - 22, card.top + 30),
          line,
        );
        canvas.drawLine(
          Offset(card.left + 78, card.top + 48),
          Offset(card.right - 52, card.top + 48),
          faint,
        );
        canvas.drawLine(
          Offset(card.left + 20, card.bottom - 16),
          Offset(card.right - 60, card.bottom - 16),
          faint,
        );
        // Pastille rouge : le code d'accès.
        canvas.drawCircle(Offset(w * 0.82, h * 0.8), 5, redFill);
        canvas.drawArc(
          Rect.fromCircle(center: Offset(w * 0.82, h * 0.8), radius: 16),
          0,
          math.pi * 1.5,
          false,
          blueFill,
        );
        // Trois points du code.
        for (int i = 0; i < 3; i++) {
          canvas.drawCircle(
            Offset(w * 0.22 + i * 16, h * 0.82),
            3.4,
            i == 2 ? redFill : blueFill,
          );
        }
    }
  }

  void _phone(Canvas canvas, Paint line, Paint faint, Offset at, double scale) {
    final double pw = 92 * scale;
    final double ph = 168 * scale;
    final Rect body = Rect.fromLTWH(at.dx, at.dy, pw, ph);
    canvas.drawRRect(
      RRect.fromRectAndRadius(body, Radius.circular(14 * scale)),
      line,
    );
    canvas.drawLine(
      Offset(body.left + pw * 0.38, body.top + 10 * scale),
      Offset(body.right - pw * 0.38, body.top + 10 * scale),
      faint,
    );
    canvas.drawLine(
      Offset(body.left + 14 * scale, body.bottom - 22 * scale),
      Offset(body.right - 14 * scale, body.bottom - 22 * scale),
      faint,
    );
  }

  @override
  bool shouldRepaint(covariant _IllustrationPainter oldDelegate) =>
      oldDelegate.kind != kind;
}
