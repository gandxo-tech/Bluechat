import 'dart:io';

import 'package:path_provider/path_provider.dart';

/// Un article des conditions ou une partie de la politique.
class BcLegalSection {
  const BcLegalSection(this.title, this.body);

  final String title;
  final String body;
}

/// Un document légal complet.
class BcLegalPage {
  const BcLegalPage({
    required this.title,
    required this.intro,
    required this.sections,
  });

  final String title;
  final String intro;
  final List<BcLegalSection> sections;

  String get plainText {
    final StringBuffer buffer = StringBuffer()
      ..writeln(title)
      ..writeln()
      ..writeln(intro)
      ..writeln();
    for (final BcLegalSection section in sections) {
      buffer
        ..writeln(section.title)
        ..writeln(section.body)
        ..writeln();
    }
    return buffer.toString().trimRight();
  }
}

const String conditionsTitle = "Conditions d'utilisation";
const String privacyTitle = 'Politique de confidentialité';
const String legalVersion = 'Version 1, décembre 2026';

/// Neuf articles, phrases courtes, aucun jargon.
const BcLegalPage conditionsPage = BcLegalPage(
  title: conditionsTitle,
  intro:
      'Ces règles disent ce que tu peux attendre de Bluechat et ce que Bluechat attend de toi. '
      'Elles sont courtes parce que l\'application est simple.',
  sections: <BcLegalSection>[
    BcLegalSection(
      '1. Ce qu\'est Bluechat',
      'Bluechat est une application de discussion entre téléphones proches. '
          'Les messages passent par Bluetooth. Aucun serveur ne les garde.',
    ),
    BcLegalSection(
      '2. Qui peut l\'utiliser',
      'Il faut avoir 13 ans ou plus. Si tu es mineur, demande l\'accord d\'un parent ou d\'un tuteur.',
    ),
    BcLegalSection(
      '3. Ton profil',
      'Tu choisis un pseudo, une bio et une photo. Ces informations restent sur ton téléphone. '
          'Elles sont montrées aux téléphones que tu appaires, selon la visibilité que tu choisis.',
    ),
    BcLegalSection(
      '4. Ce qui est interdit',
      'Pas de menaces, pas de harcèlement, pas de contenu illégal, pas d\'usurpation d\'identité. '
          'Pas d\'envoi de virus ni de fichiers qui abîment un autre téléphone.',
    ),
    BcLegalSection(
      '5. Ce qui reste sur le téléphone',
      'Tes messages, tes photos, tes fichiers et tes notes vocales sont enregistrés dans ce téléphone, '
          'dans un fichier chiffré. Rien n\'est envoyé vers un service en ligne.',
    ),
    BcLegalSection(
      '6. Limites du service',
      'Bluechat dépend du Bluetooth. La portée est courte et le débit est lent. '
          'Un message peut attendre longtemps si personne n\'est à portée. '
          'L\'application ne remplace pas un appel d\'urgence.',
    ),
    BcLegalSection(
      '7. Responsabilité',
      'Bluechat est fourni tel quel. Nous ne pouvons pas garantir qu\'un message arrive, '
          'ni réparer un téléphone qui ne fonctionne plus. Tu restes responsable de ce que tu envoies.',
    ),
    BcLegalSection(
      '8. Changements',
      'Si ces conditions changent, la nouvelle version s\'affiche dans l\'application. '
          'Tu devras l\'accepter pour continuer à envoyer des messages.',
    ),
    BcLegalSection(
      '9. Nous écrire',
      'Pour une question ou un problème, écris à bluechat.app@gmail.com. '
          'Nous répondons dans les meilleurs délais, sans promesse de délai fixe.',
    ),
    BcLegalSection(
      '10. La veille',
      'La veille est un service de premier plan qui garde le Bluetooth actif '
          'pour recevoir les messages. Android impose une notification permanente. '
          'Tu peux l\'arrêter à tout moment dans les réglages.',
    ),
    BcLegalSection(
      '11. Le filtre de sécurité',
      'Le filtre lit seulement les messages reçus, sur ce téléphone. '
          'Il peut se tromper : il ne remplace pas ton jugement. '
          'Tu peux changer son niveau ou le couper dans Réglages → Sécurité.',
    ),
    BcLegalSection(
      '12. Le transfert et la sauvegarde',
      'Le transfert envoie tes données directement à un autre téléphone, par '
          'Bluetooth. Le fichier de sauvegarde est chiffré par le mot de passe que '
          'tu choisis : sans ce mot de passe, personne ne peut le lire, pas même '
          'nous. Si tu perds le mot de passe, le contenu est perdu. Une fois le '
          'fichier sorti de l\'application, tu restes responsable de ce fichier.',
    ),
    BcLegalSection(
      '13. Le relais entre téléphones',
      'Un téléphone entre deux peut transporter un message sans pouvoir le lire. '
          'Le message est chiffré pour son destinataire seul : le téléphone qui '
          'relaie ne voit que l\'adresse et le nombre de sauts restants. '
          'Tu peux couper le relais dans Réglages → Portée. Sous 15 % de batterie, '
          'il s\'arrête tout seul.',
    ),
  ],
);

/// Une phrase, puis les parties qui comptent.
const BcLegalPage privacyPage = BcLegalPage(
  title: privacyTitle,
  intro:
      'Bluechat ne collecte rien : ce que tu écris reste sur ton téléphone et passe seulement '
      'par Bluetooth vers le téléphone de ton contact.',
  sections: <BcLegalSection>[
    BcLegalSection(
      'Ce que l\'application n\'a pas',
      'Pas de compte, pas de serveur, pas de connexion internet, pas de publicité, '
          'pas de mesure d\'audience, pas de pisteur.',
    ),
    BcLegalSection(
      'Ce qui est gardé sur le téléphone',
      'Ton profil, ton code à quatre ou six chiffres, tes contacts appairés, tes messages, '
          'tes photos, tes fichiers, tes notes vocales et tes réglages. '
          'Tout est dans un fichier chiffré, protégé par une clé gardée par Android.',
    ),
    BcLegalSection(
      'Ce qui circule en Bluetooth',
      'Ton pseudo ou ton nom choisi, ta bio, ta clé publique et le contenu chiffré des messages. '
          'Le contenu ne peut être lu que par le téléphone de ton contact.',
    ),
    BcLegalSection(
      'Combien de temps',
      'Les données restent tant que tu ne les effaces pas. '
          '« Effacer toutes les données » supprime le profil, les contacts, les messages et la clé locale.',
    ),
    BcLegalSection(
      'Tes droits',
      'Tu peux voir, modifier et effacer tes données depuis les réglages. '
          'Aucune demande à nous faire : tout est sur ton téléphone.',
    ),
    BcLegalSection(
      'La veille',
      'La veille ne collecte rien et n\'envoie rien. Elle garde seulement le Bluetooth actif '
          'pour recevoir les messages déjà chiffrés. La position Bluetooth ne sort pas du téléphone.',
    ),
    BcLegalSection(
      'Le transfert et la sauvegarde',
      'Ni le transfert vers un autre téléphone ni la sauvegarde ne passent par internet. '
          'Aucune donnée ne quitte les deux téléphones. Le fichier de sauvegarde est chiffré '
          'sur l\'appareil avant d\'être enregistré.',
    ),
    BcLegalSection(
      'Le relais entre téléphones',
      'Un message peut passer par un téléphone entre toi et ton contact, par exemple '
          'quand vous êtes trop loin. Ce téléphone transporte le message sans '
          'pouvoir le lire : il est chiffré pour ton contact seul. Il ne garde que '
          'l\'adresse, le nombre de sauts et la liste des téléphones déjà traversés. '
          'Le relais s\'arrête sous 15 % de batterie et tu peux le couper dans '
          'Réglages → Portée.',
    ),
    BcLegalSection(
      'Le filtre de sécurité',
      'Le filtre lit seulement les messages que tu reçois : leur texte, le nom '
          'd\'un fichier joint et le rythme d\'envoi. Il ne lit jamais les '
          'messages que tu écris et il n\'envoie rien. Le journal reste sur ce '
          'téléphone, dans le même fichier chiffré que le reste. Il ne garde que '
          'les premiers mots, jamais le message complet. Le filtre peut se tromper '
          'et ne remplace pas ton jugement : tu peux le régler ou le couper.',
    ),
    BcLegalSection(
      'Enfants',
      'L\'application n\'est pas prévue pour les moins de 13 ans. '
          'Nous ne collectons aucune donnée, donc nous ne gardons rien sur un enfant.',
    ),
  ],
);

/// Lit et écrit les deux pages dans le stockage local de l'application.
///
/// Les textes sont posés au premier lancement, puis relus depuis le téléphone :
/// une page affichée vient toujours du stockage local.
class LegalStore {
  const LegalStore({this.directory});

  final Future<Directory> Function()? directory;

  static const String termsFile = 'conditions-utilisation.txt';
  static const String privacyFile = 'politique-de-confidentialite.txt';

  Future<Directory> _root() async {
    final Future<Directory> Function()? custom = directory;
    if (custom != null) return custom();
    final Directory base = await getApplicationDocumentsDirectory();
    final Directory legal = Directory('${base.path}/legal');
    await legal.create(recursive: true);
    return legal;
  }

  Future<File> _file(String name) async =>
      File('${(await _root()).path}/$name');

  Future<void> ensureSeeded() async {
    final File terms = await _file(termsFile);
    if (!await terms.exists()) {
      await terms.writeAsString(conditionsPage.plainText, flush: true);
    }
    final File privacy = await _file(privacyFile);
    if (!await privacy.exists()) {
      await privacy.writeAsString(privacyPage.plainText, flush: true);
    }
  }

  Future<String> readTerms() => _read(termsFile, conditionsPage);
  Future<String> readPrivacy() => _read(privacyFile, privacyPage);

  Future<String> _read(String name, BcLegalPage fallback) async {
    try {
      await ensureSeeded();
      final File file = await _file(name);
      final String text = await file.readAsString();
      return text.trim().isEmpty ? fallback.plainText : text;
    } on Object {
      return fallback.plainText;
    }
  }
}
