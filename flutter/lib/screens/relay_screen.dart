import 'package:flutter/material.dart';

import '../state/app_state.dart';
import '../theme/bc_theme.dart';
import '../theme/bc_widgets.dart';

class RelayScreen extends StatelessWidget {
  const RelayScreen({required this.state, super.key});

  final AppState state;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Bc.bg,
      appBar: AppBar(
        backgroundColor: Bc.bg,
        elevation: 0,
        foregroundColor: Bc.white,
        title: const Text(
          'Portée',
          style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
        ),
      ),
      body: ListenableBuilder(
        listenable: state,
        builder: (BuildContext context, _) {
          final int nearby = state.mesh.connectedEndpoints.length;
          final double ko = state.relayedBytes / 1024;
          return ListView(
            padding: const EdgeInsets.fromLTRB(18, 8, 18, 28),
            children: <Widget>[
              const BcSectionTitle('Maintenant'),
              const SizedBox(height: 6),
              _Line(
                label: 'Téléphones à portée',
                value: '$nearby',
              ),
              Divider(height: 1, color: Bc.line),
              _Line(
                label: 'Messages relayés en attente',
                value: '${state.relayActiveCount}',
              ),
              Divider(height: 1, color: Bc.line),
              _Line(
                label: 'Messages relayés depuis le début',
                value: '${state.relayedMessages}',
              ),
              Divider(height: 1, color: Bc.line),
              _Line(
                label: 'Données relayées',
                value: '${ko.toStringAsFixed(1)} Ko',
              ),
              const SizedBox(height: 20),
              const BcSectionTitle('Réglage'),
              const SizedBox(height: 6),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: state.relayEnabled,
                onChanged: (bool value) async {
                  await state.setRelayEnabled(value);
                },
                title: const Text(
                  'Relayer les messages des autres',
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                ),
                subtitle: Text(
                  state.relayStateLabel,
                  style: TextStyle(fontSize: 12, color: Bc.muted, height: 1.4),
                ),
              ),
              Divider(height: 1, color: Bc.line),
              const SizedBox(height: 12),
              Text(
                'Un message en attente part dès qu\'un téléphone arrive à portée. '
                'Il est supprimé après 7 jours sans envoi.',
                style: TextStyle(fontSize: 12.5, color: Bc.muted, height: 1.5),
              ),
              if (state.relayNotice != null) ...<Widget>[
                const SizedBox(height: 12),
                Text(
                  state.relayNotice!,
                  style: TextStyle(fontSize: 12, color: Bc.blue),
                ),
              ],
              const SizedBox(height: 20),
              Text(
                'Un téléphone entre deux transporte le message sans pouvoir '
                'le lire : il est chiffré pour le destinataire seul.',
                style: TextStyle(fontSize: 12, color: Bc.muted, height: 1.5),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _Line extends StatelessWidget {
  const _Line({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Text(label, style: const TextStyle(fontSize: 13.5)),
          ),
          Text(
            value,
            style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700),
          ),
        ],
      ),
    );
  }
}
