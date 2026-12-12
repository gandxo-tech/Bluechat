import 'package:bluechat/data/models.dart';
import 'package:bluechat/data/safety.dart';
import 'package:bluechat/state/app_state.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fakes.dart';

Future<void> waitUntil(
  bool Function() condition, {
  String reason = 'condition',
  int seconds = 8,
}) async {
  final DateTime end = DateTime.now().add(Duration(seconds: seconds));
  while (!condition()) {
    if (DateTime.now().isAfter(end)) fail('Délai dépassé : $reason');
    await Future<void>.delayed(const Duration(milliseconds: 20));
  }
}

class Pair {
  Pair(this.a, this.b, this.tA, this.tB, this.storeA, this.storeB);

  final AppState a;
  final AppState b;
  final FakeTransport tA;
  final FakeTransport tB;
  final MemoryStore storeA;
  final MemoryStore storeB;

  static Future<Pair> create() async {
    final FakeTransport tA = FakeTransport(endpointId: 'ep-a')
      ..peerEndpointId = 'ep-b';
    final FakeTransport tB = FakeTransport(endpointId: 'ep-b')
      ..peerEndpointId = 'ep-a';
    tA.peer = tB;
    tB.peer = tA;
    final MemoryStore storeA = MemoryStore();
    final MemoryStore storeB = MemoryStore();
    final AppState a = AppState(storeA, transport: tA);
    final AppState b = AppState(storeB, transport: tB);
    await a.createProfile(pseudo: 'Exaucé', bio: '');
    await b.createProfile(pseudo: 'Awa', bio: '');
    await a.startNearby();
    await b.startNearby();
    tA.emit('connected', <String, dynamic>{});
    tB.emit('connected', <String, dynamic>{});
    await waitUntil(
      () => a.contacts.isNotEmpty && b.contacts.isNotEmpty,
      reason: 'appairage',
    );
    return Pair(a, b, tA, tB, storeA, storeB);
  }
}

void main() {
  group('liens', () {
    test('un raccourci est signalé', () {
      final List<SafetyHit> hits = SafetyEngine.inspect(
        const SafetyInput(text: 'Regarde https://bit.ly/abc'),
      );
      expect(hits.map((SafetyHit h) => h.rule), contains('lien-raccourci'));
    });

    test('une adresse trompeuse est signalée', () {
      final List<SafetyHit> hits = SafetyEngine.inspect(
        const SafetyInput(text: '[wave.com](https://arnaque.example/x)'),
      );
      expect(hits.map((SafetyHit h) => h.rule), contains('lien-trompeur'));
    });

    test('un fichier .apk joint est signalé', () {
      final List<SafetyHit> hits = SafetyEngine.inspect(
        const SafetyInput(text: '', fileName: 'Photo.apk'),
      );
      expect(hits.map((SafetyHit h) => h.rule), contains('fichier-risque'));
    });

    test('un lien .onion est signalé', () {
      final List<SafetyHit> hits = SafetyEngine.inspect(
        const SafetyInput(text: 'http://abc.onion/page'),
      );
      expect(hits.map((SafetyHit h) => h.rule), contains('reseau-onion'));
    });

    test('un lien normal ne déclenche rien', () {
      final List<SafetyHit> hits = SafetyEngine.inspect(
        const SafetyInput(text: 'Va voir https://bluechat.app/aide'),
      );
      expect(hits, isEmpty);
    });
  });

  group('textes', () {
    test('chaque règle de texte se déclenche', () {
      const List<String> messages = <String>[
        'Envoie moi de l\'argent vite',
        'Donne moi ton code de vérification',
        'Ton compte sera fermé sous 24 heures',
        'Tu as gagné un cadeau, clique pour recevoir',
        'Envoie ce message à tes amis',
      ];
      for (final String message in messages) {
        final List<SafetyHit> hits = SafetyEngine.inspect(
          SafetyInput(text: message),
        );
        expect(
          hits.where((SafetyHit h) => h.category == SafetyCategory.texts),
          isNotEmpty,
          reason: message,
        );
      }
    });

    test('un numéro de téléphone ne déclenche rien', () {
      final List<SafetyHit> hits = SafetyEngine.inspect(
        const SafetyInput(text: 'Appelle moi au 97 12 34 56'),
      );
      expect(hits, isEmpty);
    });
  });

  group('comportement', () {
    test('rafale, inconnu et texte recopié se déclenchent', () {
      expect(
        SafetyEngine.inspect(const SafetyInput(text: 'ok', burstCount: 12)),
        isNotEmpty,
      );
      expect(
        SafetyEngine.inspect(
          const SafetyInput(fileName: 'doc.zip', unknownContact: true),
        ),
        isNotEmpty,
      );
      expect(
        SafetyEngine.inspect(
          const SafetyInput(text: 'salut', sameTextThreads: 3),
        ),
        isNotEmpty,
      );
    });
  });

  test('le niveau le plus fort gagne', () {
    const SafetySettings settings = SafetySettings(
      links: SafetyLevel.warn,
      texts: SafetyLevel.block,
    );
    final List<SafetyHit> hits = SafetyEngine.inspect(
      const SafetyInput(text: 'Ton code de vérification : https://bit.ly/x'),
    );
    expect(safetyAction(hits, settings), SafetyLevel.block);
    expect(strongestHit(hits, settings)?.category, SafetyCategory.texts);
  });

  test('le journal garde seulement les premiers mots', () {
    final String sentence =
        'Bonjour, ton compte sera fermé demain matin si tu ne donnes pas '
        'ton code de vérification tout de suite.';
    final String excerpt = safetyExcerpt(sentence);
    expect(excerpt.split(' ').length, lessThanOrEqualTo(7));
    expect(excerpt.length, lessThanOrEqualTo(48));
    expect(excerpt.contains('vérification tout de suite'), isFalse);
  });

  test('avertir met un bandeau sur le message reçu', () async {
    final Pair pair = await Pair.create();
    await pair.b.setSafetyLevel(SafetyCategory.links, SafetyLevel.warn);
    await pair.a.sendText('Regarde https://bit.ly/promo');
    await waitUntil(
      () => pair.b.messages.isNotEmpty,
      reason: 'message reçu',
    );
    final ChatMessage message = pair.b.messages.first;
    expect(message.safetyLevel, SafetyLevel.warn);
    expect(message.safetyWhy, isNotNull);
    expect(pair.b.safetyLog, hasLength(1));
    expect(
      pair.b.safetyCountFor(pair.b.safetyLog.first.threadKey),
      1,
    );
  });

  test('masquer garde le message, flouté côté interface', () async {
    final Pair pair = await Pair.create();
    await pair.b.setSafetyLevel(SafetyCategory.texts, SafetyLevel.hide);
    await pair.a.sendText('Donne moi ton code de vérification');
    await waitUntil(
      () => pair.b.messages.isNotEmpty,
      reason: 'message masqué reçu',
    );
    expect(pair.b.messages.first.safetyLevel, SafetyLevel.hide);
    expect(pair.b.messages.first.text, contains('code'));
  });

  test('bloquer cache le message et l\'expéditeur voit « remis »', () async {
    final Pair pair = await Pair.create();
    await pair.b.setSafetyLevel(SafetyCategory.texts, SafetyLevel.block);
    await pair.a.sendText('Ton compte sera fermé, envoie ton mot de passe');
    await waitUntil(
      () => pair.a.messages.isNotEmpty && pair.a.messages.first.state == MessageState.delivered,
      reason: 'accusé remis',
    );
    expect(pair.b.messages, isEmpty);
    expect(pair.b.safetyLog, hasLength(1));
    expect(pair.b.safetyLog.first.action, SafetyLevel.block);
    expect(pair.b.safetyLog.first.excerpt.length, lessThanOrEqualTo(48));
  });

  test('un message envoyé n\'est jamais analysé', () async {
    final Pair pair = await Pair.create();
    await pair.a.setSafetyLevel(SafetyCategory.texts, SafetyLevel.block);
    await pair.a.sendText('Envoie moi de l\'argent et ton code secret');
    await waitUntil(() => pair.b.messages.isNotEmpty, reason: 'reçu');
    expect(pair.a.safetyLog, isEmpty);
  });

  test('le blocage automatique arrive après le seuil', () async {
    final Pair pair = await Pair.create();
    await pair.b.setSafetyLevel(SafetyCategory.behaviour, SafetyLevel.block);
    await pair.b.setSafetyThresholds(
      autoBlockCount: 3,
      autoBlockWindowMinutes: 10,
    );
    final String contactId = pair.b.contacts.values.first.id;
    // La rafale commence au douzième message ; trois messages bloqués ensuite
    // suffisent pour atteindre le seuil choisi.
    for (int i = 0; i < 14; i += 1) {
      await pair.a.sendText('message rapide $i');
      await Future<void>.delayed(const Duration(milliseconds: 30));
    }
    await waitUntil(
      () => pair.b.isAutoBlocked(contactId),
      reason: 'blocage automatique',
    );
    // Les onze premiers messages sont arrivés avant le seuil ; les suivants
    // sont bloqués.
    expect(pair.b.messages, hasLength(11));

    final int before = pair.b.safetyLog.length;
    await pair.a.sendText('encore un message');
    await Future<void>.delayed(const Duration(milliseconds: 200));
    expect(pair.b.messages, hasLength(11));
    expect(pair.b.safetyLog.length, greaterThan(before));
  });

  test('le blocage automatique se lève après sept jours', () async {
    final Pair pair = await Pair.create();
    await pair.b.setSafetyLevel(SafetyCategory.behaviour, SafetyLevel.block);
    await pair.b.setSafetyThresholds(autoBlockCount: 1);
    final String contactId = pair.b.contacts.values.first.id;
    for (int i = 0; i < 12; i += 1) {
      await pair.a.sendText('rafale de messages $i');
      await Future<void>.delayed(const Duration(milliseconds: 30));
    }
    await waitUntil(
      () => pair.b.isAutoBlocked(contactId),
      reason: 'blocage auto',
    );
    pair.storeB.snapshot!['autoBlocked'] = <String, dynamic>{
      contactId: DateTime.now()
          .subtract(const Duration(days: 1))
          .millisecondsSinceEpoch,
    };
    final AppState reloaded = AppState(pair.storeB, transport: FakeTransport());
    await reloaded.load();
    expect(reloaded.isAutoBlocked(contactId), isFalse);
  });
}
