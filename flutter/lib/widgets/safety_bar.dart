import 'package:flutter/material.dart';

import '../state/app_state.dart';
import '../theme/bc_theme.dart';
import '../theme/bc_widgets.dart';
import '../screens/security_settings_screen.dart';

/// Bandeau du haut de discussion : compteur de la semaine et blocage auto.
class SafetyBar extends StatefulWidget {
  const SafetyBar({required this.state, required this.threadKey, super.key});

  final AppState state;
  final String threadKey;

  @override
  State<SafetyBar> createState() => _SafetyBarState();
}

class _SafetyBarState extends State<SafetyBar> {
  @override
  Widget build(BuildContext context) {
    final String? contactId = widget.threadKey.startsWith('direct:')
        ? widget.threadKey.substring(7)
        : null;
    final DateTime? until = contactId == null
        ? null
        : widget.state.autoBlockedUntil(contactId);
    final int count = widget.state.safetyCountFor(widget.threadKey);
    if (until == null && count == 0) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 0, 14, 6),
      child: Column(
        children: <Widget>[
          if (until != null)
            Container(
              padding: const EdgeInsets.fromLTRB(10, 8, 6, 8),
              decoration: BoxDecoration(
                color: Bc.red.withValues(alpha: 0.08),
                border: Border.all(color: Bc.red.withValues(alpha: 0.35)),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      BcIcon(name: BcIconName.lock, size: 14, color: Bc.red),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          'Contact bloqué automatiquement jusqu\'au '
                          '${until.day}/${until.month}. Ses messages n\'arrivent plus.',
                          style: TextStyle(fontSize: 11.5, color: Bc.red),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: <Widget>[
                      TextButton(
                        onPressed: () async {
                          await widget.state.unblockAuto(contactId!);
                          if (mounted) setState(() {});
                        },
                        child: const Text(
                          'Débloquer',
                          style: TextStyle(fontSize: 11.5),
                        ),
                      ),
                      TextButton(
                        onPressed: () => openSafetyJournal(context, widget.state),
                        child: const Text(
                          'Voir le journal',
                          style: TextStyle(fontSize: 11.5),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          if (count > 0)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Row(
                children: <Widget>[
                  BcIcon(name: BcIconName.shield, size: 12, color: Bc.muted),
                  const SizedBox(width: 5),
                  Text(
                    '$count message${count > 1 ? 's' : ''} filtré${count > 1 ? 's' : ''} cette semaine',
                    style: TextStyle(fontSize: 10.5, color: Bc.muted),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
