import 'package:flutter/material.dart';

import '../data/safety.dart';
import '../state/app_state.dart';
import '../theme/bc_theme.dart';
import '../theme/bc_widgets.dart';
import 'legal_screen.dart';

/// Ouvre le journal de sécurité (même écran que Réglages → Sécurité).
Future<void> openSafetyJournal(BuildContext context, AppState state) async {
  await Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (BuildContext context) => SecuritySettingsScreen(state: state),
    ),
  );
}

/// Réglages → Sécurité : trois catégories, seuils, compteur, journal.
class SecuritySettingsScreen extends StatefulWidget {
  const SecuritySettingsScreen({required this.state, super.key});

  final AppState state;

  @override
  State<SecuritySettingsScreen> createState() => _SecuritySettingsScreenState();
}

class _SecuritySettingsScreenState extends State<SecuritySettingsScreen> {
  AppState get _state => widget.state;

  Future<void> _set(SafetyCategory category, SafetyLevel level) async {
    await _state.setSafetyLevel(category, level);
    if (mounted) setState(() {});
  }

  Future<void> _clearLog() async {
    await _state.clearSafetyLog();
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final SafetySettings settings = _state.safety;
    final String code = (_state.myFingerprint ?? 'A4CF12889D3E')
        .replaceAll(':', '')
        .toUpperCase();
    return Scaffold(
      body: GridBackground(
        child: SafeArea(
          child: Column(
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 6, 12, 4),
                child: SizedBox(
                  height: 48,
                  child: Row(
                    children: <Widget>[
                      BcIconButton(
                        icon: BcIconName.chevronLeft,
                        semanticLabel: 'Retour',
                        tooltip: 'Retour',
                        onTap: () => Navigator.of(context).pop(),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Sécurité',
                          style: Bc.base.copyWith(
                            fontSize: 18,
                            fontWeight: FontWeight.w600,
                            color: Bc.white,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 6, 16, 30),
                  children: <Widget>[
                    // Carte « Messages chiffrés »
                    BcCard(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        children: <Widget>[
                          Container(
                            width: 54,
                            height: 54,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              gradient: const LinearGradient(
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                                colors: <Color>[
                                  Color(0xFF4C87FF),
                                  Color(0xFF1B4DE4),
                                ],
                              ),
                            ),
                            alignment: Alignment.center,
                            child: BcIcon(
                              name: BcIconName.shield,
                              size: 26,
                              color: Colors.white,
                            ),
                          ),
                          const SizedBox(height: 9),
                          Text(
                            'Messages chiffrés',
                            style: Bc.base.copyWith(
                              fontSize: 16.5,
                              fontWeight: FontWeight.w700,
                              color: Bc.white,
                            ),
                          ),
                          const SizedBox(height: 9),
                          Text(
                            'Les messages passent directement d\'un '
                            'téléphone à l\'autre. Pas de serveur, pas '
                            'd\'Internet.',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 12.5,
                              color: Bc.muted,
                              height: 1.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    const BcSectionTitle('Code du téléphone'),
                    const SizedBox(height: 8),
                    BcCard(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 14,
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: <Widget>[
                          for (int i = 0; i < 6 && i < code.length; i++) ...<Widget>[
                            if (i > 0) const SizedBox(width: 7),
                            Container(
                              width: 42,
                              height: 50,
                              decoration: BoxDecoration(
                                color: Bc.blueWash,
                                borderRadius: BorderRadius.circular(12),
                              ),
                              alignment: Alignment.center,
                              child: Text(
                                code[i],
                                style: TextStyle(
                                  fontSize: 20,
                                  fontWeight: FontWeight.w700,
                                  color: Bc.blue,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      'Lis ce code à la personne en face de toi pour vérifier '
                      'que tu parles au bon téléphone.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 12,
                        color: Bc.muted,
                        height: 1.5,
                      ),
                    ),
                    const SizedBox(height: 14),
                    BcListBlock(
                      children: <Widget>[
                        BcInfoRow(
                          icon: BcIconName.menu,
                          title: 'Comment ça marche',
                          chevron: true,
                          onTap: () => Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => const LegalScreen(),
                            ),
                          ),
                        ),
                        BcInfoRow(
                          icon: BcIconName.doc,
                          title: 'Conditions d\'utilisation',
                          chevron: true,
                          onTap: () => Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => const LegalScreen(),
                            ),
                          ),
                        ),
                        BcInfoRow(
                          icon: BcIconName.info,
                          title: 'Politique de confidentialité',
                          chevron: true,
                          onTap: () => Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) =>
                                  const LegalScreen(startOnPrivacy: true),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Text(
                      'Le filtre regarde seulement ce que tu reçois. '
                      'Il ne lit jamais ce que tu écris et n\'envoie rien.',
                      style: TextStyle(
                        fontSize: 12,
                        color: Bc.muted,
                        height: 1.5,
                      ),
                    ),
                    const SizedBox(height: 12),
                    _counterCard(settings),
                    for (final SafetyCategory category in SafetyCategory.values)
                      ...<Widget>[
                        const SizedBox(height: 14),
                        _categoryCard(category, settings),
                      ],
                    const SizedBox(height: 16),
                    _thresholdsCard(settings),
                    const SizedBox(height: 16),
                    _journalCard(),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _counterCard(SafetySettings settings) {
    final int total = _state.safetyWeekTotal;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Bc.surface,
        border: Border.all(color: Bc.line),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: <Widget>[
          BcIcon(name: BcIconName.shield, size: 18, color: Bc.blueSoft),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              total == 0
                  ? 'Aucun message filtré cette semaine.'
                  : '$total message${total > 1 ? 's' : ''} filtré${total > 1 ? 's' : ''} cette semaine.',
              style: const TextStyle(fontSize: 12.5),
            ),
          ),
        ],
      ),
    );
  }

  Widget _categoryCard(SafetyCategory category, SafetySettings settings) {
    final SafetyLevel current = settings.levelFor(category);
    return BcCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            category.label,
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
            ),
          ),
          Text(
            _categoryHelp(category),
            style: TextStyle(fontSize: 12, color: Bc.muted, height: 1.45),
          ),
          const SizedBox(height: 4),
          for (final SafetyLevel level in SafetyLevel.values)
            InkWell(
              onTap: () => _set(category, level),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(
                  children: <Widget>[
                    if (level == current)
                      BcIcon(
                        name: BcIconName.check,
                        size: 16,
                        color: Bc.blueSoft,
                      ),
                    const SizedBox(width: 8),
                    Text(
                      level.label,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: level == current
                            ? FontWeight.w700
                            : FontWeight.w400,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _levelHelp(level),
                        style: TextStyle(fontSize: 10.5, color: Bc.muted),
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _thresholdsCard(SafetySettings settings) {
    return BcCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          const Text(
            'Blocage automatique',
            style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 2),
          Text(
            'Quand « Bloquer » est choisi pour le comportement : '
            '${settings.autoBlockCount} messages filtrés en '
            '${settings.autoBlockWindowMinutes} minutes bloquent le contact '
            '${settings.autoBlockDays} jours.',
            style: TextStyle(fontSize: 11, color: Bc.muted, height: 1.45),
          ),
          const SizedBox(height: 6),
          _stepper(
            'Messages avant blocage',
            settings.autoBlockCount,
            (int value) => _state.setSafetyThresholds(autoBlockCount: value),
          ),
          _stepper(
            'Fenêtre (minutes)',
            settings.autoBlockWindowMinutes,
            (int value) =>
                _state.setSafetyThresholds(autoBlockWindowMinutes: value),
          ),
          _stepper(
            'Durée du blocage (jours)',
            settings.autoBlockDays,
            (int value) => _state.setSafetyThresholds(autoBlockDays: value),
          ),
        ],
      ),
    );
  }

  Widget _stepper(String label, int value, Future<void> Function(int) onSet) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Text(label, style: const TextStyle(fontSize: 12)),
          ),
          IconButton(
            onPressed: () async {
              await onSet((value - 1).clamp(1, 100));
              if (mounted) setState(() {});
            },
            icon: const Text('−', style: TextStyle(fontSize: 18)),
            tooltip: 'Baisser',
            color: Bc.muted,
          ),
          Text('$value', style: const TextStyle(fontSize: 12.5)),
          IconButton(
            onPressed: () async {
              await onSet((value + 1).clamp(1, 100));
              if (mounted) setState(() {});
            },
            icon: const Text('+', style: TextStyle(fontSize: 17)),
            tooltip: 'Monter',
            color: Bc.muted,
          ),
        ],
      ),
    );
  }

  Widget _journalCard() {
    final List<SafetyLogEntry> entries = _state.safetyLog.take(20).toList();
    return BcCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              const Expanded(
                child: Text(
                  'Journal local',
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                ),
              ),
              TextButton(
                onPressed: entries.isEmpty ? null : _clearLog,
                child: const Text(
                  'Vider le journal',
                  style: TextStyle(fontSize: 11.5),
                ),
              ),
            ],
          ),
          if (entries.isEmpty)
            Text(
              'Rien pour le moment.',
              style: TextStyle(fontSize: 11.5, color: Bc.muted),
            ),
          for (final SafetyLogEntry entry in entries)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    '${entry.at.day}/${entry.at.month} '
                    '${entry.at.hour.toString().padLeft(2, '0')}:'
                    '${entry.at.minute.toString().padLeft(2, '0')} · '
                    '${entry.conversation}',
                    style: const TextStyle(fontSize: 11.5),
                  ),
                  Text(
                    '${entry.category.label} · ${entry.rule} · ${entry.action.label}'
                    '${entry.excerpt.isEmpty ? '' : ' · « ${entry.excerpt} »'}',
                    style: TextStyle(fontSize: 10.5, color: Bc.muted),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  String _categoryHelp(SafetyCategory category) => switch (category) {
    SafetyCategory.links => 'Liens raccourcis, adresses trompeuses, fichiers .apk, .exe, .zip, .onion.',
    SafetyCategory.texts => 'Argent, code, faux compte fermé, gain promis, chaîne à relayer.',
    SafetyCategory.behaviour => 'Rafale de messages, inconnu qui envoie un fichier, texte recopié.',
  };

  String _levelHelp(SafetyLevel level) => switch (level) {
    SafetyLevel.off => 'Le filtre ne fait rien.',
    SafetyLevel.warn => 'Bandeau et « Pourquoi ».',
    SafetyLevel.hide => 'Message flouté, à ouvrir soi-même.',
    SafetyLevel.block => 'Message caché, gardé au journal.',
  };
}
