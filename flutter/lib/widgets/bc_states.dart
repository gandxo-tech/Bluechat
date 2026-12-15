import 'dart:async';

import 'package:flutter/material.dart';

import '../nearby/mesh.dart';
import '../theme/bc_theme.dart';
import '../theme/bc_widgets.dart';

/// Durées des animations Bluechat, entre 120 et 180 ms.
class BcMotion {
  const BcMotion._();

  static const Duration fast = Duration(milliseconds: 120);
  static const Duration normal = Duration(milliseconds: 160);
  static const Duration slow = Duration(milliseconds: 180);

  /// Zéro si le téléphone demande moins d'animations.
  static Duration of(BuildContext context, [Duration d = normal]) {
    final bool reduce = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    return reduce ? Duration.zero : d;
  }
}

/// Dessin au trait bleu, phrase courte, bouton qui fait ce que dit la phrase.
class BcEmptyState extends StatelessWidget {
  const BcEmptyState({
    required this.icon,
    required this.title,
    required this.message,
    super.key,
    this.actionLabel,
    this.onAction,
    this.actionIcon,
    this.query,
  });

  final BcIconName icon;
  final String title;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;
  final BcIconName? actionIcon;

  /// Texte cherché, affiché entre guillemets dans la phrase.
  final String? query;

  @override
  Widget build(BuildContext context) {
    return Center(
      key: const ValueKey<String>('bc-empty'),
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Container(
              width: 76,
              height: 76,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Bc.blueWash,
                border: Border.all(color: Bc.blueTint),
              ),
              alignment: Alignment.center,
              child: BcIcon(name: icon, size: 32, color: Bc.blueSoft),
            ),
            const SizedBox(height: 16),
            Text(
              title,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
                color: Bc.white,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              message,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 14, height: 1.45, color: Bc.muted),
            ),
            if (actionLabel != null && onAction != null) ...<Widget>[
              const SizedBox(height: 18),
              BcBar(
                label: actionLabel!,
                icon: actionIcon,
                onPressed: onAction,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Bandeau d'erreur : blanc, trait bleu à gauche, une croix pour fermer.
/// Jamais de boîte de dialogue bloquante.
class BcErrorBanner extends StatelessWidget {
  const BcErrorBanner({
    required this.message,
    super.key,
    this.actionLabel,
    this.onAction,
    this.onClose,
    this.icon = BcIconName.info,
  });

  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;
  final VoidCallback? onClose;
  final BcIconName icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const ValueKey<String>('bc-error-banner'),
      decoration: BoxDecoration(
        color: Bc.surface,
        border: Border(
          left: BorderSide(color: Bc.blue, width: 4),
          bottom: BorderSide(color: Bc.line),
        ),
      ),
      padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
      child: Row(
        children: <Widget>[
          BcIcon(name: icon, size: 20, color: Bc.blueSoft),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Text(
                  message,
                  style: TextStyle(fontSize: 13, height: 1.35, color: Bc.white),
                ),
                if (actionLabel != null && onAction != null)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton(
                      onPressed: onAction,
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        minimumSize: const Size(48, 48),
                        tapTargetSize: MaterialTapTargetSize.padded,
                        foregroundColor: Bc.blueSoft,
                      ),
                      child: Text(
                        actionLabel!,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: Bc.blueSoft,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          IconButton(
            onPressed: onClose,
            tooltip: 'Fermer le bandeau',
            constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
            icon: BcIcon(name: BcIconName.close, size: 17, color: Bc.muted),
          ),
        ],
      ),
    );
  }
}

/// Barre de progression fine en haut de l'écran.
/// Au-delà de 3 secondes, affiche « La recherche continue ».
class BcProgressLine extends StatefulWidget {
  const BcProgressLine({required this.active, super.key, this.label});

  final bool active;
  final String? label;

  static const Duration slowAfter = Duration(seconds: 3);

  @override
  State<BcProgressLine> createState() => _BcProgressLineState();
}

class _BcProgressLineState extends State<BcProgressLine> {
  bool _slow = false;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _arm();
  }

  @override
  void didUpdateWidget(covariant BcProgressLine oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.active != widget.active) {
      if (widget.active) {
        _slow = false;
        _arm();
      } else {
        _timer?.cancel();
        _slow = false;
      }
    }
  }

  void _arm() {
    _timer?.cancel();
    if (!widget.active) return;
    _timer = Timer(BcProgressLine.slowAfter, () {
      if (mounted && widget.active) setState(() => _slow = true);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.active) return const SizedBox.shrink();
    return Column(
      key: const ValueKey<String>('bc-progress'),
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        SizedBox(
          height: 2,
          child: TweenAnimationBuilder<double>(
            key: ValueKey<String>('progress-${identityHashCode(this)}'),
            tween: Tween<double>(begin: 0, end: 0.92),
            duration: BcMotion.of(context, BcMotion.normal),
            curve: Curves.easeOut,
            builder: (BuildContext context, double value, _) =>
                LinearProgressIndicator(
                  value: value,
                  minHeight: 2,
                  color: Bc.blue,
                  backgroundColor: Bc.blueTint,
                ),
          ),
        ),
        if (_slow)
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 6, 14, 0),
            child: Row(
              children: <Widget>[
                BcIcon(name: BcIconName.info, size: 14, color: Bc.muted),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    widget.label ?? 'La recherche continue',
                    style: TextStyle(fontSize: 12, color: Bc.muted),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

/// Ligne discrète sous la barre de la conversation, quand l'appareil
/// n'est plus à portée. Elle disparaît d'elle-même au retour.
class BcOfflineLine extends StatelessWidget {
  const BcOfflineLine({super.key});

  static const String text = "En attente · l'appareil n'est pas à portée";

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const ValueKey<String>('bc-offline-line'),
      width: double.infinity,
      color: Bc.page,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: <Widget>[
          BcIcon(name: BcIconName.info, size: 13, color: Bc.muted),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              text,
              style: TextStyle(fontSize: 12, color: Bc.muted),
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }
}


/// Bandeau d'état du Bluetooth, des permissions ou de la recherche.
/// Il ne bloque jamais l'écran, et il se ferme avec la croix.
class BcMeshBanner extends StatefulWidget {
  const BcMeshBanner({required this.mesh, super.key});

  final MeshController mesh;

  @override
  State<BcMeshBanner> createState() => _BcMeshBannerState();
}

class _BcMeshBannerState extends State<BcMeshBanner> {
  MeshStatus? _closed;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.mesh,
      builder: (BuildContext context, _) {
        final MeshStatus status = widget.mesh.status;
        if (status == _closed) return const SizedBox.shrink();
        String? message;
        String? action;
        VoidCallback? onAction;
        BcIconName icon = BcIconName.info;
        switch (status) {
          case MeshStatus.bluetoothOff:
            icon = BcIconName.bluetooth;
            message = 'Le Bluetooth est éteint. Allume-le pour trouver les téléphones à portée.';
            action = 'Allumer le Bluetooth';
            onAction = () => widget.mesh.transport.openSettings();
          case MeshStatus.permissionNeeded:
          case MeshStatus.permissionDenied:
            icon = BcIconName.lock;
            message = 'La permission à portée manque. Ouvre les réglages du téléphone pour l\'accorder.';
            action = 'Ouvrir les réglages';
            onAction = () => widget.mesh.transport.openSettings();
          case MeshStatus.error:
            icon = BcIconName.info;
            message = 'La recherche a échoué. Vérifie le Bluetooth, puis réessaie.';
            action = 'Réessayer';
            onAction = () => widget.mesh.refresh();
          default:
            break;
        }
        if (message == null) return const SizedBox.shrink();
        return BcErrorBanner(
          message: message,
          icon: icon,
          actionLabel: action,
          onAction: onAction,
          onClose: () => setState(() => _closed = status),
        );
      },
    );
  }
}
