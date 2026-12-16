import 'dart:convert';

/// Les trois familles de règles du filtre local.
enum SafetyCategory {
  links('Liens'),
  texts('Textes'),
  behaviour('Comportement');

  const SafetyCategory(this.label);

  final String label;

  static SafetyCategory fromId(String? value) => SafetyCategory.values.firstWhere(
    (SafetyCategory item) => item.name == value,
    orElse: () => SafetyCategory.texts,
  );
}

/// Ce que fait le filtre pour une catégorie.
enum SafetyLevel {
  off('Rien'),
  warn('Avertir'),
  hide('Masquer'),
  block('Bloquer');

  const SafetyLevel(this.label);

  final String label;

  static SafetyLevel fromId(String? value) => SafetyLevel.values.firstWhere(
    (SafetyLevel item) => item.id == value,
    orElse: () => SafetyLevel.warn,
  );

  String get id => name;
}

/// Réglages du filtre : un niveau par catégorie, et les seuils du blocage.
class SafetySettings {
  const SafetySettings({
    this.links = SafetyLevel.off,
    this.texts = SafetyLevel.off,
    this.behaviour = SafetyLevel.off,
    this.autoBlockCount = 20,
    this.autoBlockWindowMinutes = 10,
    this.autoBlockDays = 7,
  });

  /// Réglage proposé à l'entrée : avertir partout, jamais bloquer.
  static const SafetySettings recommended = SafetySettings(
    links: SafetyLevel.warn,
    texts: SafetyLevel.warn,
    behaviour: SafetyLevel.warn,
  );

  final SafetyLevel links;
  final SafetyLevel texts;
  final SafetyLevel behaviour;
  final int autoBlockCount;
  final int autoBlockWindowMinutes;
  final int autoBlockDays;

  SafetyLevel levelFor(SafetyCategory category) => switch (category) {
    SafetyCategory.links => links,
    SafetyCategory.texts => texts,
    SafetyCategory.behaviour => behaviour,
  };

  bool get enabled =>
      links != SafetyLevel.off ||
      texts != SafetyLevel.off ||
      behaviour != SafetyLevel.off;

  SafetySettings withLevel(SafetyCategory category, SafetyLevel level) =>
      SafetySettings(
        links: category == SafetyCategory.links ? level : links,
        texts: category == SafetyCategory.texts ? level : texts,
        behaviour: category == SafetyCategory.behaviour ? level : behaviour,
        autoBlockCount: autoBlockCount,
        autoBlockWindowMinutes: autoBlockWindowMinutes,
        autoBlockDays: autoBlockDays,
      );

  SafetySettings withThresholds({
    int? autoBlockCount,
    int? autoBlockWindowMinutes,
    int? autoBlockDays,
  }) => SafetySettings(
    links: links,
    texts: texts,
    behaviour: behaviour,
    autoBlockCount: autoBlockCount ?? this.autoBlockCount,
    autoBlockWindowMinutes:
        autoBlockWindowMinutes ?? this.autoBlockWindowMinutes,
    autoBlockDays: autoBlockDays ?? this.autoBlockDays,
  );

  Map<String, dynamic> toJson() => <String, dynamic>{
    'links': links.name,
    'texts': texts.name,
    'behaviour': behaviour.name,
    'autoBlockCount': autoBlockCount,
    'autoBlockWindowMinutes': autoBlockWindowMinutes,
    'autoBlockDays': autoBlockDays,
  };

  static SafetySettings fromJson(Map<String, dynamic>? json) {
    if (json == null) return const SafetySettings();
    return SafetySettings(
      links: SafetyLevel.fromId(json['links'] as String?),
      texts: SafetyLevel.fromId(json['texts'] as String?),
      behaviour: SafetyLevel.fromId(json['behaviour'] as String?),
      autoBlockCount: (json['autoBlockCount'] as num?)?.toInt() ?? 20,
      autoBlockWindowMinutes:
          (json['autoBlockWindowMinutes'] as num?)?.toInt() ?? 10,
      autoBlockDays: (json['autoBlockDays'] as num?)?.toInt() ?? 7,
    );
  }
}

/// Une règle déclenchée, avec sa raison en français simple.
class SafetyHit {
  const SafetyHit({
    required this.category,
    required this.rule,
    required this.why,
    this.weight = 1,
  });

  final SafetyCategory category;
  final String rule;
  final String why;
  final int weight;
}

/// Ce que le filtre a besoin de savoir pour juger un message reçu.
class SafetyInput {
  const SafetyInput({
    this.text = '',
    this.fileName,
    this.unknownContact = false,
    this.burstCount = 0,
    this.sameTextThreads = 0,
  });

  final String text;
  final String? fileName;
  final bool unknownContact;
  final int burstCount;
  final int sameTextThreads;
}

/// Règles locales, rapides, sans réseau ni modèle.
///
/// Chaque règle est une fonction courte et lisible pour qu'on puisse la
/// comprendre et la modifier.
class SafetyEngine {
  const SafetyEngine._();

  static final RegExp _url = RegExp(
    r'''https?://[^\s<>"']+|www\.[^\s<>"']+''',
    caseSensitive: false,
  );

  /// Domaines de raccourcis connus : ils cachent la vraie destination.
  static const Set<String> shortHosts = <String>{
    'bit.ly', 'tinyurl.com', 't.co', 'goo.gl', 'ow.ly', 'is.gd', 'cutt.ly',
    'rebrand.ly', 'shorturl.at', 't.ly', 's.id', 'tiny.cc', 'rb.gy',
  };

  /// Extensions qui exécutent du code ou cachent un programme.
  static const Set<String> riskyExtensions = <String>{
    '.apk', '.exe', '.scr', '.zip', '.rar',
  };

  static final List<String> _moneyWords = <String>[
    'envoie moi de l\'argent', 'envoie-moi de l\'argent', 'transfere moi',
    'transfère moi', 'fais un transfert', 'wave', 'orange money', 'mobile money',
    'mtn money', 'moov money', 'payer maintenant', 'paie maintenant',
    'numero de carte', 'numéro de carte', 'code de carte', 'rib',
  ];
  static final List<String> _codeWords = <String>[
    'code de verification', 'code de vérification', 'code secret',
    'mot de passe', 'ton code', 'votre code', 'code a 4 chiffres',
    'code à 4 chiffres', 'code sms', 'code recu', 'code reçu', 'otp',
    'pin code', 'identifiant et mot de passe',
  ];
  static final List<String> _closedWords = <String>[
    'compte sera ferme', 'compte sera fermé', 'compte suspendu',
    'compte bloque', 'compte bloqué', 'verifie ton compte', 'vérifie ton compte',
    'dernier avertissement', 'derniere chance', 'dernière chance',
    'sous 24 heures', 'sous 48 heures',
  ];
  static final List<String> _gainWords = <String>[
    'tu as gagne', 'tu as gagné', 'vous avez gagne', 'vous avez gagné',
    'gain de', 'loterie', 'cadeau gratuit', 'clique pour recevoir',
    'reclame ton prix', 'réclame ton prix', 'argent facile',
  ];
  static final List<String> _chainWords = <String>[
    'envoie ce message a', 'envoie ce message à', 'transfere a 10',
    'transfère à 10', 'partage a tous', 'partage à tous',
    'envoie a tes amis', 'envoie à tes amis', 'envoie ce code a ton ami',
    'envoie ce code à ton ami', 'copie colle ce message',
  ];

  /// Analyse un message reçu. Ne lit jamais un message envoyé.
  static List<SafetyHit> inspect(SafetyInput input) {
    final List<SafetyHit> hits = <SafetyHit>[];
    final String text = input.text.toLowerCase();
    hits.addAll(_links(text, input.fileName));
    hits.addAll(_texts(text));
    hits.addAll(_behaviour(input));
    return hits;
  }

  /// Liens : raccourci, adresse trompeuse, extension risquée, réseau .onion.
  static List<SafetyHit> _links(String text, String? fileName) {
    final List<SafetyHit> hits = <SafetyHit>[];
    final String lowerName = (fileName ?? '').toLowerCase();
    // Un fichier joint avec une extension qui s'exécute.
    for (final String extension in riskyExtensions) {
      if (lowerName.endsWith(extension)) {
        hits.add(
          SafetyHit(
            category: SafetyCategory.links,
            rule: 'fichier-risque',
            why: 'Ce fichier ($extension) peut installer un programme.',
            weight: 3,
          ),
        );
      }
    }
    for (final RegExpMatch match in _url.allMatches(text)) {
      final String raw = match.group(0)!;
      final String url = raw.toLowerCase().startsWith('http') ? raw : 'http://$raw';
      final Uri? uri = Uri.tryParse(url);
      if (uri == null) continue;
      final String host = uri.host.toLowerCase();
      if (host.endsWith('.onion')) {
        hits.add(
          const SafetyHit(
            category: SafetyCategory.links,
            rule: 'reseau-onion',
            why: 'Ce lien mène à un réseau caché, souvent utilisé pour arnaquer.',
            weight: 3,
          ),
        );
      }
      if (shortHosts.contains(host)) {
        hits.add(
          SafetyHit(
            category: SafetyCategory.links,
            rule: 'lien-raccourci',
            why: 'Ce lien est raccourci : on ne voit pas où il mène vraiment.',
            weight: 2,
          ),
        );
      }
      for (final String extension in riskyExtensions) {
        if (uri.path.toLowerCase().endsWith(extension)) {
          hits.add(
            SafetyHit(
              category: SafetyCategory.links,
              rule: 'lien-fichier-risque',
              why: 'Ce lien télécharge un fichier $extension qui peut être dangereux.',
              weight: 3,
            ),
          );
        }
      }
    }
    // Le texte affiché d'un lien ne correspond pas à sa destination.
    final RegExp markdown = RegExp(r'\[([^\]]+)\]\((https?://[^)]+)\)');
    for (final RegExpMatch match in markdown.allMatches(text)) {
      final String label = match.group(1)!.toLowerCase();
      final Uri? target = Uri.tryParse(match.group(2)!);
      if (target == null) continue;
      final RegExpMatch? labelDomain = RegExp(
        r'([a-z0-9-]+\.[a-z]{2,})',
      ).firstMatch(label);
      if (labelDomain != null &&
          !target.host.toLowerCase().endsWith(labelDomain.group(1)!)) {
        hits.add(
          const SafetyHit(
            category: SafetyCategory.links,
            rule: 'lien-trompeur',
            why: 'Le texte du lien et sa vraie adresse ne sont pas les mêmes.',
            weight: 3,
          ),
        );
      }
    }
    return hits;
  }

  /// Textes : argent, code, faux compte fermé, gain, chaîne à relayer.
  static List<SafetyHit> _texts(String text) {
    final List<SafetyHit> hits = <SafetyHit>[];
    if (_moneyWords.any(text.contains)) {
      hits.add(
        const SafetyHit(
          category: SafetyCategory.texts,
          rule: 'demande-argent',
          why: 'On te demande de l\'argent ou un moyen de payer.',
          weight: 2,
        ),
      );
    }
    if (_codeWords.any(text.contains)) {
      hits.add(
        const SafetyHit(
          category: SafetyCategory.texts,
          rule: 'demande-code',
          why: 'On te demande un code : personne d\'autre ne doit le connaître.',
          weight: 3,
        ),
      );
    }
    if (_closedWords.any(text.contains)) {
      hits.add(
        const SafetyHit(
          category: SafetyCategory.texts,
          rule: 'compte-ferme',
          why: 'Ce message fait pression avec une fausse fermeture de compte.',
          weight: 2,
        ),
      );
    }
    if (_gainWords.any(text.contains)) {
      hits.add(
        const SafetyHit(
          category: SafetyCategory.texts,
          rule: 'promesse-gain',
          why: 'Ce message promet un gain : c\'est une technique d\'arnaque.',
          weight: 2,
        ),
      );
    }
    if (_chainWords.any(text.contains)) {
      hits.add(
        const SafetyHit(
          category: SafetyCategory.texts,
          rule: 'chaine',
          why: 'Ce message demande de le relayer à d\'autres personnes.',
          weight: 2,
        ),
      );
    }
    return hits;
  }

  /// Comportement : rafale, premier fichier d'un inconnu, texte recopié.
  static List<SafetyHit> _behaviour(SafetyInput input) {
    final List<SafetyHit> hits = <SafetyHit>[];
    if (input.burstCount >= 12) {
      hits.add(
        SafetyHit(
          category: SafetyCategory.behaviour,
          rule: 'rafale',
          why: 'Ce contact écrit beaucoup de messages très vite.',
          weight: 1,
        ),
      );
    }
    if (input.unknownContact && (input.fileName?.isNotEmpty ?? false)) {
      hits.add(
        const SafetyHit(
          category: SafetyCategory.behaviour,
          rule: 'inconnu-fichier',
          why: 'Un contact inconnu t\'envoie un fichier dès le premier message.',
          weight: 2,
        ),
      );
    }
    if (input.unknownContact && _url.hasMatch(input.text)) {
      hits.add(
        const SafetyHit(
          category: SafetyCategory.behaviour,
          rule: 'inconnu-lien',
          why: 'Un contact inconnu t\'envoie un lien dès le premier message.',
          weight: 2,
        ),
      );
    }
    if (input.sameTextThreads >= 3) {
      hits.add(
        SafetyHit(
          category: SafetyCategory.behaviour,
          rule: 'texte-copie',
          why: 'Ce même texte arrive dans ${input.sameTextThreads} discussions.',
          weight: 2,
        ),
      );
    }
    return hits;
  }
}

/// Une entrée du journal local. Jamais le texte complet.
class SafetyLogEntry {
  const SafetyLogEntry({
    required this.at,
    required this.threadKey,
    required this.conversation,
    required this.category,
    required this.rule,
    required this.action,
    required this.excerpt,
    this.contactId,
  });

  final DateTime at;
  final String threadKey;
  final String conversation;
  final SafetyCategory category;
  final String rule;
  final SafetyLevel action;
  final String excerpt;
  final String? contactId;

  Map<String, dynamic> toJson() => <String, dynamic>{
    'at': at.millisecondsSinceEpoch,
    'thread': threadKey,
    'conversation': conversation,
    'category': category.name,
    'rule': rule,
    'action': action.name,
    'excerpt': excerpt,
    'contact': contactId,
  };

  static SafetyLogEntry fromJson(Map<String, dynamic> json) => SafetyLogEntry(
    at: DateTime.fromMillisecondsSinceEpoch((json['at'] as num?)?.toInt() ?? 0),
    threadKey: (json['thread'] as String?) ?? '',
    conversation: (json['conversation'] as String?) ?? '',
    category: SafetyCategory.fromId(json['category'] as String?),
    rule: (json['rule'] as String?) ?? '',
    action: SafetyLevel.fromId(json['action'] as String?),
    excerpt: (json['excerpt'] as String?) ?? '',
    contactId: json['contact'] as String?,
  );
}

/// Premiers mots seulement, pour le journal.
String safetyExcerpt(String text) {
  final String clean = text.replaceAll(RegExp(r'\s+'), ' ').trim();
  if (clean.isEmpty) return '';
  final List<String> words = clean.split(' ');
  final String short = words.take(6).join(' ');
  return short.length > 48 ? '${short.substring(0, 45)}…' : short;
}

/// Choisit l'action la plus forte parmi les règles déclenchées.
SafetyLevel safetyAction(
  List<SafetyHit> hits,
  SafetySettings settings,
) {
  SafetyLevel action = SafetyLevel.off;
  for (final SafetyHit hit in hits) {
    final SafetyLevel level = settings.levelFor(hit.category);
    if (level.index > action.index) action = level;
  }
  return action;
}

/// La règle la plus lourde, pour expliquer le bandeau.
SafetyHit? strongestHit(List<SafetyHit> hits, SafetySettings settings) {
  SafetyHit? best;
  int bestWeight = -1;
  for (final SafetyHit hit in hits) {
    if (settings.levelFor(hit.category) == SafetyLevel.off) continue;
    if (hit.weight > bestWeight) {
      bestWeight = hit.weight;
      best = hit;
    }
  }
  return best;
}

String encodeSafetySettings(SafetySettings settings) =>
    jsonEncode(settings.toJson());
