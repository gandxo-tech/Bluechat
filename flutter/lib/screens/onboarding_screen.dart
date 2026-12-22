import 'package:flutter/material.dart';

import '../data/legal.dart';
import '../data/safety.dart';
import '../data/veille.dart';
import '../state/app_state.dart';
import '../theme/bc_theme.dart';
import '../theme/bc_widgets.dart';
import 'legal_screen.dart';

/// Cinq écrans d'entrée : quatre accroches, puis l'accord obligatoire.
class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({
    required this.state,
    required this.onFinish,
    super.key,
  });

  final AppState state;
  final VoidCallback onFinish;

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final PageController _controller = PageController();
  final LegalStore _legal = const LegalStore();

  int _index = 0;
  bool _terms = false;
  bool _age = false;
  bool _saving = false;

  static const int _pageCount = 7;

  @override
  void initState() {
    super.initState();
    _legal.ensureSeeded();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  bool get _canStart => _terms && _age && !_saving;

  void _next() {
    if (_index < _pageCount - 1) {
      _controller.nextPage(
        duration: const Duration(milliseconds: 160),
        curve: Curves.easeOutCubic,
      );
    }
  }

  void _skip() {
    _controller.animateToPage(
      _pageCount - 1,
      duration: const Duration(milliseconds: 160),
      curve: Curves.easeOutCubic,
    );
  }

  Future<void> _start() async {
    if (!_canStart) return;
    setState(() => _saving = true);
    try {
      await widget.state.veille.refresh();
      await widget.state.veille.setLevel(widget.state.veille.level);
      await widget.state.acceptTerms();
      if (!mounted) return;
      setState(() => _saving = false);
      widget.onFinish();
    } on Object {
      if (!mounted) return;
      setState(() => _saving = false);
    }
  }

  void _openLegal() {
    Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => const LegalScreen()));
  }

  @override
  Widget build(BuildContext context) {
    final bool last = _index == _pageCount - 1;

    return Scaffold(
      body: GridBackground(
        child: SafeArea(
          child: Column(
            children: <Widget>[
              Expanded(
                child: Stack(
                  children: <Widget>[
                    PageView(
                  controller: _controller,
                  physics: const BouncingScrollPhysics(),
                  onPageChanged: (int value) => setState(() => _index = value),
                                        children: <Widget>[
                    const SizedBox.shrink(),
                    const _SlideView(
                      title: 'Aucun compte, aucun serveur.',
                      body:
                          'Pas d\'email, pas d\'inscription, pas de cloud. '
                          'Ton profil reste sur ce téléphone.',
                      art: _ArtKind.noServer,
                    ),
                    const _SlideView(
                      title: 'Personne ne peut lire à part vous.',
                      body:
                          'Chaque message est chiffré de bout en bout. '
                          'Seul le téléphone de ton contact peut l\'ouvrir.',
                      art: _ArtKind.lock,
                    ),
                    const _SlideView(
                      title: 'Un code à 4 chiffres, et c\'est connecté.',
                      body:
                          'Un code court identifie les téléphones entre eux. '
                          'S\'il est identique des deux côtés, c\'est bien ton contact.',
                      art: _ArtKind.code,
                    ),
                    _VeilleView(
                      level: widget.state.veille.level,
                      notifications: widget.state.veille.notifications,
                      onLevel: (VeilleLevel value) async {
                        await widget.state.veille.setLevel(value);
                        if (value != VeilleLevel.off &&
                            !widget.state.veille.notifications) {
                          await widget.state.veille.askNotifications();
                        }
                        if (mounted) setState(() {});
                      },
                      onAllowNotifications: () async {
                        await widget.state.veille.askNotifications();
                        if (mounted) setState(() {});
                      },
                    ),
                    _SafetyView(
                      active: widget.state.safety.enabled,
                      onActivate: () async {
                        await widget.state.applySafetyPreset(
                          SafetySettings.recommended,
                        );
                        if (mounted) setState(() {});
                        _next();
                      },
                      onLater: () async {
                        await widget.state.applySafetyPreset(
                          const SafetySettings(),
                        );
                        if (mounted) setState(() {});
                        _next();
                      },
                    ),
                    _ConsentView(
                      terms: _terms,
                      age: _age,
                      saving: _saving,
                      canStart: _canStart,
                      onTerms: (bool value) => setState(() => _terms = value),
                      onAge: (bool value) => setState(() => _age = value),
                      onOpenLegal: _openLegal,
                      onStart: _start,
                    ),
                  ],
                ),
                    if (_index == 0)
                      Positioned.fill(
                        child: _HeroPage(onStart: _next, onHow: _openLegal),
                      ),
                  ],
                ),
              ),
              if (_index != 0)
                Padding(
                padding: const EdgeInsets.fromLTRB(22, 6, 22, 18),
                child: Column(
                  children: <Widget>[
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: List<Widget>.generate(_pageCount, (int i) {
                        final bool on = i == _index;
                        return AnimatedContainer(
                          duration: const Duration(milliseconds: 160),
                          margin: const EdgeInsets.symmetric(horizontal: 3.5),
                          width: on ? 20 : 7,
                          height: on ? 7 : 7,
                          decoration: BoxDecoration(
                            color: on ? Bc.blue : const Color(0xFFCBD5E1),
                            borderRadius: BorderRadius.circular(99),
                          ),
                        );
                      }),
                    ),
                    if (!last) ...<Widget>[
                      const SizedBox(height: 16),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 24),
                        child: BcBar(
                          label: 'Suivant',
                          onPressed: _next,
                        ),
                      ),
                      const SizedBox(height: 10),
                      TextButton(
                        onPressed: _skip,
                        child: Text(
                          'Passer',
                          style: TextStyle(fontSize: 13, color: Bc.muted),
                        ),
                      ),
                    ],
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

/// Écran d'entrée des maquettes : anneaux, logo, titre, texte, points, bouton.
class _HeroPage extends StatelessWidget {
  const _HeroPage({required this.onStart, required this.onHow});

  final VoidCallback onStart;
  final VoidCallback onHow;

  @override
  Widget build(BuildContext context) {
    final bool dark = Bc.isDark;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      child: Column(
        children: <Widget>[
          Expanded(
            child: Stack(
              alignment: Alignment.center,
              children: <Widget>[
                Container(
                  width: 260,
                  height: 260,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: Bc.blue.withValues(alpha: 0.16),
                    ),
                  ),
                ),
                Container(
                  width: 360,
                  height: 360,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: Bc.blue.withValues(alpha: 0.16),
                    ),
                  ),
                ),
                Column(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Container(
                      width: 104,
                      height: 104,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: const LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          stops: <double>[0, 0.6, 1],
                          colors: <Color>[
                            Color(0xFF4C87FF),
                            Color(0xFF1B4DE4),
                            Color(0xFF1238B0),
                          ],
                        ),
                        boxShadow: <BoxShadow>[
                          BoxShadow(
                            color: Bc.blue.withValues(alpha: 0.08),
                            spreadRadius: 12,
                          ),
                          BoxShadow(
                            color: Bc.blue.withValues(alpha: 0.05),
                            spreadRadius: 28,
                          ),
                        ],
                      ),
                      alignment: Alignment.center,
                      child: BcIcon(
                        name: BcIconName.bluetooth,
                        size: 44,
                        color: Colors.white,
                        stroke: 2.1,
                      ),
                    ),
                    const SizedBox(height: 30),
                    Text(
                      'Bluechat',
                      style: Bc.base.copyWith(
                        fontSize: 38,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.76,
                        color: Bc.white,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Messagerie Bluetooth sécurisée',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color: dark
                            ? const Color(0xFFC9D6F5)
                            : const Color(0xFF3B4A63),
                      ),
                    ),
                    const SizedBox(height: 12),
                    SizedBox(
                      width: 310,
                      child: Text(
                        'Échangez des messages en toute confidentialité, sans Internet.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 13.5,
                          height: 1.55,
                          color: Bc.muted,
                        ),
                      ),
                    ),
                    const SizedBox(height: 40),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Container(
                          width: 20,
                          height: 7,
                          decoration: BoxDecoration(
                            color: Bc.blue,
                            borderRadius: BorderRadius.circular(99),
                          ),
                        ),
                        const SizedBox(width: 7),
                        for (int i = 0; i < 2; i++) ...<Widget>[
                          Container(
                            width: 7,
                            height: 7,
                            decoration: const BoxDecoration(
                              shape: BoxShape.circle,
                              color: Color(0xFFCBD5E1),
                            ),
                          ),
                          if (i == 0) const SizedBox(width: 7),
                        ],
                      ],
                    ),
                  ],
                ),
              ],
            ),
          ),
          BcBar(label: 'Commencer', onPressed: onStart),
          const SizedBox(height: 4),
          TextButton(
            onPressed: onHow,
            style: TextButton.styleFrom(padding: const EdgeInsets.all(8)),
            child: Text(
              'Comment ça fonctionne ?',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: Bc.blue,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

enum _ArtKind { relay, noServer, lock, code }

class _SlideView extends StatelessWidget {
  const _SlideView({
    required this.title,
    required this.body,
    this.art,
    this.image,
    this.imageColor,
  });

  final String title;
  final String body;
  final _ArtKind? art;
  final String? image;
  final Color? imageColor;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final double artHeight = constraints.maxHeight < 520
            ? constraints.maxHeight * 0.32
            : constraints.maxHeight * 0.42;
        return SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(22, 8, 22, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              if (art != null || image != null) ...<Widget>[
                SizedBox(
                  height: artHeight.clamp(150.0, 300.0),
                  width: double.infinity,
                  child: image == null
                      ? CustomPaint(
                          painter: _IllustrationPainter(kind: art!),
                          size: Size.infinite,
                        )
                      : ColoredBox(
                          color: imageColor ?? const Color(0xFFF7F9FC),
                          child: Image.asset(image!, fit: BoxFit.contain),
                        ),
                ),
                const SizedBox(height: 18),
              ],
              BcTitle(title, size: 30),
              const SizedBox(height: 12),
              Text(
                body,
                style: TextStyle(fontSize: 14.5, height: 1.55, color: Bc.muted),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _VeilleView extends StatelessWidget {
  const _VeilleView({
    required this.level,
    required this.notifications,
    required this.onLevel,
    required this.onAllowNotifications,
  });

  final VeilleLevel level;
  final bool notifications;
  final ValueChanged<VeilleLevel> onLevel;
  final VoidCallback onAllowNotifications;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(22, 6, 22, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          SizedBox(
            height: 150,
            width: double.infinity,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: ColoredBox(
                color: const Color(0xFFD5DCE7),
                child: Image.asset(
                  'assets/entree/veille-discrete.png',
                  fit: BoxFit.contain,
                ),
              ),
            ),
          ),
          const SizedBox(height: 10),
          const BcTitle('Bluechat veille, discrètement.', size: 26),
          const SizedBox(height: 8),
          Text(
            'Tes messages arrivent même quand l\'app est fermée, tant que le Bluetooth est allumé. '
            'Rien ne sort du téléphone.',
            style: TextStyle(fontSize: 13.5, color: Bc.muted, height: 1.5),
          ),
          const SizedBox(height: 10),
          for (final VeilleLevel option in VeilleLevel.values)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: _OnboardingLevel(
                level: option,
                selected: level == option,
                onTap: () => onLevel(option),
              ),
            ),
          Text(
            'Android impose une notification permanente. Elle reste discrète : '
            'aucun son, priorité basse, et deux boutons : Arrêter et Régler.',
            style: TextStyle(fontSize: 11.5, color: Bc.muted, height: 1.45),
          ),
          if (!notifications) ...<Widget>[
            const SizedBox(height: 8),
            BcGhost(
              label: 'Autoriser les notifications',
              icon: BcIconName.bell,
              expand: true,
              onPressed: onAllowNotifications,
            ),
          ],
          const SizedBox(height: 10),
          SizedBox(
            height: 110,
            width: double.infinity,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: ColoredBox(
                color: const Color(0xFFE7EBF3),
                child: Image.asset(
                  'assets/entree/batterie-protegee.png',
                  fit: BoxFit.contain,
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Sous 15 %, la veille s\'arrête seule et reprend dès que tu branches le téléphone. '
            'Sur un Tecno ou un Infinix, ajoute Bluechat aux applications protégées pour que le système ne la coupe pas.',
            style: TextStyle(fontSize: 11.5, color: Bc.muted, height: 1.45),
          ),
        ],
      ),
    );
  }
}

class _OnboardingLevel extends StatelessWidget {
  const _OnboardingLevel({
    required this.level,
    required this.selected,
    required this.onTap,
  });

  final VeilleLevel level;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: selected ? Bc.blue.withValues(alpha: 0.1) : Bc.surface,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: selected ? Bc.blue : Bc.line),
        ),
        child: Row(
          children: <Widget>[
            BcIcon(
              name: selected ? BcIconName.radioOn : BcIconName.radioOff,
              size: 20,
              color: selected ? Bc.blueSoft : Bc.muted,
              filled: selected,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                level.label,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                ),
              ),
            ),
            Text(
              level.cost,
              style: TextStyle(
                fontSize: 11,
                color: selected ? Bc.blueSoft : Bc.muted,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Page d'entrée du filtre : ce qu'il lit, ce qu'il ne lit pas, et le choix.
class _SafetyView extends StatelessWidget {
  const _SafetyView({
    required this.active,
    required this.onActivate,
    required this.onLater,
  });

  final bool active;
  final Future<void> Function() onActivate;
  final Future<void> Function() onLater;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(22, 10, 22, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          SizedBox(
            height: 110,
            child: CustomPaint(
              painter: _IllustrationPainter(kind: _ArtKind.lock),
              size: Size.infinite,
            ),
          ),
          const SizedBox(height: 8),
          const BcTitle('Bluechat regarde ce qui arrive, pas ce que tu écris.', size: 26),
          const SizedBox(height: 10),
          Text(
            'Le filtre lit seulement les messages que tu reçois, sur ce téléphone. '
            'Il ne les envoie nulle part. Tu peux tout régler ou tout couper quand tu veux.',
            style: TextStyle(fontSize: 13, color: Bc.muted, height: 1.55),
          ),
          const SizedBox(height: 16),
          BcBar(
            label: active ? 'Protection activée' : 'Activer la protection',
            icon: BcIconName.shield,
            onPressed: onActivate,
          ),
          const SizedBox(height: 6),
          TextButton(
            onPressed: onLater,
            style: TextButton.styleFrom(
              minimumSize: const Size.fromHeight(40),
            ),
            child: Text(
              'Plus tard',
              style: TextStyle(fontSize: 13, color: Bc.muted),
            ),
          ),
          Text(
            'Par défaut : avertir sur les liens, les textes et le comportement. '
            'Rien n\'est bloqué sans ton accord.',
            style: TextStyle(fontSize: 11, color: Bc.muted, height: 1.45),
          ),
        ],
      ),
    );
  }
}

class _ConsentView extends StatelessWidget {
  const _ConsentView({
    required this.terms,
    required this.age,
    required this.saving,
    required this.canStart,
    required this.onTerms,
    required this.onAge,
    required this.onOpenLegal,
    required this.onStart,
  });

  final bool terms;
  final bool age;
  final bool saving;
  final bool canStart;
  final ValueChanged<bool> onTerms;
  final ValueChanged<bool> onAge;
  final VoidCallback onOpenLegal;
  final VoidCallback onStart;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(22, 10, 22, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          SizedBox(
            height: 110,
            child: CustomPaint(
              painter: _IllustrationPainter(kind: _ArtKind.lock),
              size: Size.infinite,
            ),
          ),
          const SizedBox(height: 8),
          const BcTitle('Avant de commencer.', size: 28),
          const SizedBox(height: 8),
          Text(
            'Deux accords sont nécessaires. Ils restent enregistrés sur ce téléphone.',
            style: TextStyle(fontSize: 13, color: Bc.muted, height: 1.5),
          ),
          const SizedBox(height: 14),
          _CheckTile(
            value: terms,
            onChanged: onTerms,
            label: 'J\'accepte les conditions d\'utilisation et la politique de confidentialité',
          ),
          _CheckTile(
            value: age,
            onChanged: onAge,
            label: 'Je confirme avoir 13 ans ou plus',
          ),
          TextButton(
            onPressed: onOpenLegal,
            style: TextButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              minimumSize: const Size(0, 36),
            ),
            child: Text(
              'Lire les conditions et la confidentialité',
              style: TextStyle(
                fontSize: 12.5,
                color: Bc.blueSoft,
                decoration: TextDecoration.underline,
                decorationColor: Bc.blueSoft,
              ),
            ),
          ),
          const SizedBox(height: 6),
          BcBar(
            label: 'Créer mon profil',
            icon: BcIconName.check,
            busy: saving,
            onPressed: canStart ? onStart : null,
          ),
          const SizedBox(height: 8),
          Text(
            'Rien n\'est envoyé sur internet. Tu pourras tout effacer depuis les réglages.',
            style: TextStyle(fontSize: 11, color: Bc.muted, height: 1.45),
          ),
        ],
      ),
    );
  }
}

class _CheckTile extends StatelessWidget {
  const _CheckTile({
    required this.value,
    required this.onChanged,
    required this.label,
  });

  final bool value;
  final ValueChanged<bool> onChanged;
  final String label;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: () => onChanged(!value),
      borderRadius: BorderRadius.circular(10),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            SizedBox(
              width: 26,
              height: 26,
              child: Checkbox(
                value: value,
                onChanged: (bool? next) => onChanged(next == true),
                side: BorderSide(color: value ? Bc.blue : Bc.muted),
                activeColor: Bc.blue,
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                visualDensity: VisualDensity.compact,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(top: 3),
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 13,
                    height: 1.4,
                    color: value ? Bc.white : Bc.muted,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Illustrations dessinées au trait, sans image ni caractère décoratif.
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
    final Paint dot = Paint()..color = Bc.red;
    final double w = size.width;
    final double h = size.height;
    final Offset center = Offset(w / 2, h / 2);

    canvas.drawLine(Offset(0, h - 1), Offset(w, h - 1), faint);

    switch (kind) {
      case _ArtKind.relay:
        _phone(canvas, line, faint, Offset(w * 0.1, h * 0.2), 0.66);
        _phone(canvas, line, faint, Offset(w * 0.6, h * 0.3), 0.66);
        for (int i = 1; i <= 3; i++) {
          final Path arc = Path()
            ..moveTo(w * 0.32 + i * 8, center.dy - i * 12)
            ..quadraticBezierTo(
              w * 0.5,
              center.dy - 26 - i * 14,
              w * 0.68 - i * 8,
              center.dy - i * 12,
            );
          canvas.drawPath(arc, i == 1 ? blue : faint);
        }
        canvas.drawCircle(Offset(w * 0.5, center.dy + 16), 3.5, dot);
      case _ArtKind.noServer:
        _phone(canvas, line, faint, Offset(w * 0.12, h * 0.3), 0.66);
        final Offset cloud = Offset(w * 0.72, h * 0.38);
        canvas.drawArc(
          Rect.fromCircle(center: cloud, radius: w * 0.1),
          3.4,
          2.6,
          false,
          line,
        );
        canvas.drawLine(
          Offset(cloud.dx - 22, cloud.dy + 10),
          Offset(cloud.dx + 26, cloud.dy + 10),
          line,
        );
        canvas.drawLine(
          Offset(cloud.dx - 24, cloud.dy + 26),
          Offset(cloud.dx + 24, cloud.dy - 10),
          Paint()
            ..color = Bc.red
            ..strokeWidth = 2.2
            ..strokeCap = StrokeCap.round,
        );
        canvas.drawLine(
          Offset(w * 0.42, h * 0.24),
          Offset(w * 0.58, h * 0.24),
          faint,
        );
        canvas.drawCircle(Offset(w * 0.62, h * 0.74), 4, dot);
      case _ArtKind.lock:
        final RRect body = RRect.fromRectAndRadius(
          Rect.fromLTWH(w * 0.32, h * 0.42, w * 0.36, h * 0.34),
          Radius.circular(w * 0.04),
        );
        canvas.drawRRect(body, line);
        canvas.drawArc(
          Rect.fromLTWH(w * 0.38, h * 0.18, w * 0.24, h * 0.4),
          -3.14,
          -3.14,
          false,
          blue,
        );
        canvas.drawCircle(Offset(w * 0.5, h * 0.55), w * 0.025, dot);
        canvas.drawLine(
          Offset(w * 0.5, h * 0.57),
          Offset(w * 0.5, h * 0.66),
          blue,
        );
        canvas.drawLine(
          Offset(w * 0.16, h * 0.74),
          Offset(w * 0.34, h * 0.74),
          faint,
        );
        canvas.drawLine(
          Offset(w * 0.66, h * 0.74),
          Offset(w * 0.84, h * 0.74),
          faint,
        );
      case _ArtKind.code:
        final RRect pad = RRect.fromRectAndRadius(
          Rect.fromLTWH(w * 0.24, h * 0.3, w * 0.52, h * 0.5),
          Radius.circular(w * 0.04),
        );
        canvas.drawRRect(pad, line);
        for (int row = 0; row < 3; row++) {
          for (int col = 0; col < 3; col++) {
            canvas.drawCircle(
              Offset(w * 0.34 + col * w * 0.16, h * 0.42 + row * h * 0.12),
              w * 0.016,
              row == 1 && col == 2 ? dot : blue,
            );
          }
        }
        for (int i = 0; i < 4; i++) {
          canvas.drawCircle(
            Offset(w * 0.4 + i * w * 0.07, h * 0.18),
            w * 0.011,
            i < 3 ? blue : faint,
          );
        }
    }
  }

  void _phone(Canvas canvas, Paint line, Paint faint, Offset at, double scale) {
    final double pw = 88 * scale;
    final double ph = 160 * scale;
    final Rect body = Rect.fromLTWH(at.dx, at.dy, pw, ph);
    canvas.drawRRect(
      RRect.fromRectAndRadius(body, Radius.circular(14 * scale)),
      line,
    );
    canvas.drawLine(
      Offset(body.left + pw * 0.4, body.top + 9 * scale),
      Offset(body.right - pw * 0.4, body.top + 9 * scale),
      faint,
    );
    canvas.drawLine(
      Offset(body.left + 14 * scale, body.bottom - 20 * scale),
      Offset(body.right - 14 * scale, body.bottom - 20 * scale),
      faint,
    );
  }

  @override
  bool shouldRepaint(covariant _IllustrationPainter oldDelegate) =>
      oldDelegate.kind != kind;
}
