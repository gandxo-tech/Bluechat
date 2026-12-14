import 'package:bluechat/data/diagnostic.dart';
import 'package:flutter_test/flutter_test.dart';

DiagnosticFacts facts({
  bool bluetooth = true,
  bool nearby = true,
  bool receiving = true,
  int atRange = 0,
  List<DiagnosticEndpoint> endpoints = const <DiagnosticEndpoint>[],
}) {
  return DiagnosticFacts(
    version: '1.17.1 (18)',
    name: 'Exaucé',
    code: 'ABCD1234',
    bluetooth: bluetooth,
    nearbyAllowed: nearby,
    receiving: receiving,
    atRange: atRange,
    pending: 0,
    contacts: 2,
    relay: 'actif',
    lastEvent: '10:31:58  Appareil trouvé : « Awa »',
    endpoints: endpoints,
  );
}

void main() {
  test('la phrase d\'état suit Bluetooth, réception et portée', () {
    expect(facts(bluetooth: false).status, 'Bluetooth éteint');
    expect(facts(receiving: false).status, 'Réception arrêtée');
    expect(facts(atRange: 0).status, 'Aucun appareil à portée');
    expect(facts(atRange: 2).status, 'Tout est prêt');
  });

  test('le rapport donne la version et aucune clé', () {
    final String report = facts(
      atRange: 1,
      endpoints: const <DiagnosticEndpoint>[
        DiagnosticEndpoint(name: 'Awa', code: '12ABCD34', connected: true),
      ],
    ).report(now: DateTime(2026, 12, 14, 10, 32));
    expect(report, contains('Version : 1.17.1 (18)'));
    expect(report, contains('Bluechat, rapport de diagnostic'));
    expect(report, contains('Awa (code 12ABCD34), connecté'));
    expect(report.toLowerCase(), isNot(contains('clé')));
    expect(report, isNot(contains('X25519')));
    expect(report, isNot(contains('pub')));
  });

  test('le nombre d\'appareils à portée s\'affiche', () {
    expect(facts(atRange: 2).report(), contains('Appareils à portée : 2'));
    expect(facts(atRange: 0).report(), contains('Appareils à portée : 0'));
  });
}
