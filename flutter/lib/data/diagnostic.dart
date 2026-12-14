/// Un appareil vu à portée, tel que le diagnostic le montre.
class DiagnosticEndpoint {
  const DiagnosticEndpoint({
    required this.name,
    required this.code,
    required this.connected,
  });

  final String name;
  final String code;
  final bool connected;

  String get stateLabel => connected ? 'connecté' : 'vu, pas connecté';
}

/// Tout ce que l'écran Diagnostic affiche, en mots simples.
///
/// Aucune clé et aucun contenu de message n'entrent ici : seulement des
/// états, des codes courts et le dernier événement.
class DiagnosticFacts {
  const DiagnosticFacts({
    required this.version,
    required this.name,
    required this.code,
    required this.bluetooth,
    required this.nearbyAllowed,
    required this.receiving,
    required this.atRange,
    required this.pending,
    required this.contacts,
    required this.relay,
    required this.lastEvent,
    this.endpoints = const <DiagnosticEndpoint>[],
  });

  final String version;
  final String name;
  final String code;
  final bool bluetooth;
  final bool nearbyAllowed;
  final bool receiving;
  final int atRange;
  final int pending;
  final int contacts;
  final String relay;
  final String lastEvent;
  final List<DiagnosticEndpoint> endpoints;

  /// La phrase du haut. Une seule, lisible d'un coup d'œil.
  String get status {
    if (!bluetooth) return 'Bluetooth éteint';
    if (!nearbyAllowed) return 'Autorisation de proximité manquante';
    if (!receiving) return 'Réception arrêtée';
    if (atRange == 0) return 'Aucun appareil à portée';
    return 'Tout est prêt';
  }

  bool get allGood => status == 'Tout est prêt';

  /// Texte copié par « Copier le rapport ». En français, sans secret.
  String report({DateTime? now}) {
    final DateTime moment = now ?? DateTime.now();
    String two(int value) => value.toString().padLeft(2, '0');
    final String date =
        '${two(moment.day)}/${two(moment.month)}/${moment.year} '
        '${two(moment.hour)}:${two(moment.minute)}';
    final StringBuffer buffer = StringBuffer()
      ..writeln('Bluechat, rapport de diagnostic')
      ..writeln('Date : $date')
      ..writeln('Version : $version')
      ..writeln('État : $status')
      ..writeln('Appareil : $name (code $code)')
      ..writeln('Bluetooth : ${bluetooth ? 'allumé' : 'éteint'}')
      ..writeln(
        'Autorisation de proximité : '
        '${nearbyAllowed ? 'accordée' : 'manquante'}',
      )
      ..writeln('Recevoir app fermée : ${receiving ? 'actif' : 'arrêté'}')
      ..writeln('Appareils à portée : $atRange')
      ..writeln('Messages en attente : $pending')
      ..writeln('Contacts connus : $contacts')
      ..writeln('Relais : $relay')
      ..writeln('Dernier événement : $lastEvent');
    if (endpoints.isEmpty) {
      buffer.writeln('Appareils : aucun');
    } else {
      buffer.writeln('Appareils :');
      for (final DiagnosticEndpoint endpoint in endpoints) {
        buffer.writeln(
          '- ${endpoint.name} (code ${endpoint.code}), ${endpoint.stateLabel}',
        );
      }
    }
    return buffer.toString().trimRight();
  }
}
