import 'package:flutter/material.dart';

import '../state/app_state.dart';
import '../theme/bc_theme.dart';
import '../theme/bc_widgets.dart';

/// Aide pour les téléphones qui arrêtent les applications en arrière-plan.
class VeilleHelpScreen extends StatelessWidget {
  const VeilleHelpScreen({required this.state, super.key});

  final AppState state;

  static const List<(String, String)> _brands = <(String, String)>[
    (
      'Tecno, Infinix, Itel',
      'Réglages > Applications > Bluechat > Batterie : choisis « Sans restriction ». '
          'Puis Réglages > Batterie > Démarrage automatique : autorise Bluechat.',
    ),
    (
      'Xiaomi, Redmi, Poco',
      'Réglages > Applications > Bluechat > Autostart : active le démarrage automatique. '
          'Puis Batterie > Économiseur > Applications sans restriction : ajoute Bluechat.',
    ),
    (
      'Samsung',
      'Réglages > Batterie > Optimisation de la batterie : retire Bluechat. '
          'Puis Applications > Bluechat > Batterie : choisis « Sans restriction ».',
    ),
    (
      'Autres téléphones',
      'Réglages > Applications > Bluechat > Batterie : choisis « Sans restriction ». '
          'Sur certains téléphones, cherche aussi « démarrage automatique ».',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: GridBackground(
        child: SafeArea(
          child: Column(
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 6, 16, 4),
                child: Row(
                  children: <Widget>[
                    IconButton(
                      onPressed: () => Navigator.of(context).pop(),
                      tooltip: 'Retour',
                      icon: BcIcon(name: BcIconName.back, color: Bc.muted),
                    ),
                    const Expanded(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: BcTitle('Veille et batterie', size: 24),
                      ),
                    ),
                    const BcPastille(),
                  ],
                ),
              ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(18, 6, 18, 28),
                  children: <Widget>[
                    const BcTitle('Si Bluechat s\'arrête tout seul', size: 26),
                    const SizedBox(height: 10),
                    Text(
                      'Certains téléphones coupent les applications en arrière-plan pour '
                      'garder la batterie. Bluechat ne peut pas recevoir de messages quand '
                      'le système le coupe. Voici comment l\'autoriser.',
                      style: TextStyle(
                        fontSize: 13,
                        color: Bc.muted,
                        height: 1.55,
                      ),
                    ),
                    const SizedBox(height: 16),
                    for (final (String, String) brand in _brands)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: BcCard(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Row(
                                children: <Widget>[
                                  BcIcon(
                                    name: BcIconName.gear,
                                    size: 18,
                                    color: Bc.blueSoft,
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      brand.$1,
                                      style: const TextStyle(
                                        fontSize: 13.5,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 6),
                              Text(
                                brand.$2,
                                style: TextStyle(
                                  fontSize: 12,
                                  color: Bc.muted,
                                  height: 1.5,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    const SizedBox(height: 6),
                    Text(
                      'Après ces réglages, ouvre Bluechat une fois. La veille reprend.',
                      style: TextStyle(fontSize: 11.5, color: Bc.muted),
                    ),
                    const SizedBox(height: 14),
                    BcBar(
                      label: 'Ouvrir les réglages de batterie',
                      icon: BcIconName.bulb,
                      onPressed: () => state.veille.openBatterySettings(),
                    ),
                    const SizedBox(height: 8),
                    BcGhost(
                      label: 'Ouvrir le démarrage automatique',
                      icon: BcIconName.play,
                      expand: true,
                      onPressed: () => state.veille.openAutostartSettings(),
                    ),
                    const SizedBox(height: 8),
                    BcGhost(
                      label: 'Réglages de notification',
                      icon: BcIconName.bell,
                      expand: true,
                      onPressed: () => state.veille.openNotificationSettings(),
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
