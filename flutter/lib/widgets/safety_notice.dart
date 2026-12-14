import 'dart:ui';

import 'package:flutter/material.dart';

import '../data/models.dart';
import '../data/safety.dart';
import '../theme/bc_theme.dart';
import '../theme/bc_widgets.dart';

/// Bandeau au-dessus d'un message filtré, avec la raison en clair.
class SafetyNotice extends StatefulWidget {
  const SafetyNotice({required this.message, super.key});

  final ChatMessage message;

  @override
  State<SafetyNotice> createState() => _SafetyNoticeState();
}

class _SafetyNoticeState extends State<SafetyNotice> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final String title = switch (widget.message.safetyCategory) {
      SafetyCategory.links => 'Ce lien n\'a pas l\'air habituel',
      SafetyCategory.texts => 'Ce message ressemble à une arnaque',
      SafetyCategory.behaviour => 'Ce contact se comporte étrangement',
      null => 'Message filtré',
    };
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 300),
      child: Container(
        margin: const EdgeInsets.only(bottom: 4),
        padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
        decoration: BoxDecoration(
          color: Bc.red.withValues(alpha: 0.09),
          border: Border.all(color: Bc.red.withValues(alpha: 0.4)),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                BcIcon(name: BcIconName.shield, size: 14, color: Bc.red),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    title,
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: Bc.red,
                    ),
                  ),
                ),
                InkWell(
                  onTap: () => setState(() => _open = !_open),
                  child: Text(
                    _open ? 'Fermer' : 'Pourquoi',
                    style: TextStyle(fontSize: 10.5, color: Bc.muted),
                  ),
                ),
              ],
            ),
            if (_open) ...<Widget>[
              const SizedBox(height: 5),
              Text(
                widget.message.safetyWhy ?? 'Le filtre local a reconnu ce message.',
                style: TextStyle(fontSize: 11, color: Bc.muted, height: 1.4),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Floute un message masqué jusqu'à ce que la personne demande à le voir.
class SafetyHidden extends StatefulWidget {
  const SafetyHidden({required this.enabled, required this.child, super.key});

  final bool enabled;
  final Widget child;

  @override
  State<SafetyHidden> createState() => _SafetyHiddenState();
}

class _SafetyHiddenState extends State<SafetyHidden> {
  bool _revealed = false;

  @override
  Widget build(BuildContext context) {
    if (!widget.enabled || _revealed) return widget.child;
    return Stack(
      alignment: Alignment.center,
      children: <Widget>[
        ImageFiltered(
          imageFilter: ImageFilter.blur(sigmaX: 8, sigmaY: 8),
          child: widget.child,
        ),
        Positioned.fill(
          child: Center(
            child: TextButton(
              onPressed: () => setState(() => _revealed = true),
              style: TextButton.styleFrom(
                backgroundColor: Bc.surface,
                side: BorderSide(color: Bc.line),
              ),
              child: const Text(
                'Afficher quand même',
                style: TextStyle(fontSize: 11.5),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
