import 'package:bluechat/data/models.dart';
import 'package:bluechat/screens/chat_screen.dart';
import 'package:bluechat/state/app_state.dart';
import 'package:bluechat/theme/bc_theme.dart';
import 'package:flutter/material.dart';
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
  Pair(this.a, this.b, this.tA, this.tB);

  final AppState a;
  final AppState b;
  final FakeTransport tA;
  final FakeTransport tB;

  static Future<Pair> create() async {
    final FakeTransport tA = FakeTransport(endpointId: 'ep-a')
      ..peerEndpointId = 'ep-b';
    final FakeTransport tB = FakeTransport(endpointId: 'ep-b')
      ..peerEndpointId = 'ep-a';
    tA.peer = tB;
    tB.peer = tA;
    final AppState a = AppState(MemoryStore(), transport: tA);
    final AppState b = AppState(MemoryStore(), transport: tB);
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
    return Pair(a, b, tA, tB);
  }
}

void main() {
  test('une seule réaction : remplacer puis enlever', () async {
    final Pair pair = await Pair.create();
    final String contactId = pair.a.contacts.values.first.id;
    await pair.a.sendText('Coucou', contactId: contactId);
    final String id = pair.a.messages.first.id;

    await pair.a.setReaction(id, 'coeur');
    expect(pair.a.messages.first.reactions['me'], 'coeur');
    await pair.a.setReaction(id, 'bien-vu');
    expect(pair.a.messages.first.reactions['me'], 'bien-vu');
    expect(pair.a.messages.first.reactions.length, 1);
    await pair.a.setReaction(id, 'bien-vu');
    expect(pair.a.messages.first.reactions, isEmpty);
  });

  test('la réaction arrive par Bluetooth et survit au redémarrage', () async {
    final Pair pair = await Pair.create();
    final String contactA = pair.a.contacts.values.first.id;
    await pair.a.sendText('Regarde ça', contactId: contactA);
    await waitUntil(() => pair.b.messages.isNotEmpty, reason: 'message reçu');
    final String id = pair.a.messages.first.id;

    await pair.a.setReaction(id, 'rire');
    await waitUntil(
      () => pair.b.messages.first.reactions.values.contains('rire'),
      reason: 'réaction reçue',
    );

    final int index = pair.b.messages.indexWhere(
      (ChatMessage item) => item.id == id,
    );
    final ChatMessage copy = ChatMessage.fromJson(
      Map<String, dynamic>.from(pair.b.messages[index].toJson()),
    );
    expect(copy.reactions.values, contains('rire'));
    expect(copy.reactions.length, 1);
  });

  test('hors ligne, la réaction attend dans la file', () async {
    final Pair pair = await Pair.create();
    final String contactId = pair.a.contacts.values.first.id;
    await pair.a.sendText('Pour plus tard', contactId: contactId);
    final String id = pair.a.messages.first.id;
    await pair.a.stopNearby();
    await pair.a.setReaction(id, 'merci');
    expect(pair.a.outbox, hasLength(1));
    expect(pair.a.outbox.first['kind'], 'react');
    await pair.a.setReaction(id, 'surprise');
    expect(pair.a.outbox, hasLength(1));
    expect(pair.a.outbox.first['emoji'], 'surprise');
  });

  test('hors ligne, la réaction part au retour à portée', () async {
    final Pair pair = await Pair.create();
    final String contactId = pair.a.contacts.values.first.id;
    await pair.a.sendText('À réagir plus tard', contactId: contactId);
    await waitUntil(() => pair.b.messages.isNotEmpty, reason: 'reçu');
    final String id = pair.a.messages.first.id;
    await pair.a.stopNearby();
    await pair.a.setReaction(id, 'triste');
    expect(pair.a.outbox, hasLength(1));

    await pair.a.startNearby();
    pair.tA.emit('connected', <String, dynamic>{});
    pair.tB.emit('connected', <String, dynamic>{});
    await waitUntil(
      () => pair.a.outbox.isEmpty &&
          pair.b.messages.first.reactions.values.contains('triste'),
      reason: 'réaction renvoyée',
    );
  });

  test('modifier son texte met « modifié » et se transmet', () async {
    final Pair pair = await Pair.create();
    final String contactId = pair.a.contacts.values.first.id;
    await pair.a.sendText('Version une', contactId: contactId);
    await waitUntil(() => pair.b.messages.isNotEmpty, reason: 'reçu');
    final String id = pair.a.messages.first.id;

    expect(await pair.a.editMessage(id, 'Version deux'), isTrue);
    expect(pair.a.messages.first.text, 'Version deux');
    expect(pair.a.messages.first.edited, isTrue);

    await waitUntil(
      () => pair.b.messages.first.text == 'Version deux',
      reason: 'modification reçue',
    );
    expect(pair.b.messages.first.edited, isTrue);
  });

  test('on ne modifie ni un message reçu, ni un message de plus de 48 h', () async {
    final FakeTransport transport = FakeTransport();
    final MemoryStore store = MemoryStore();
    final AppState state = AppState(store, transport: transport);
    await state.createProfile(pseudo: 'Exaucé', bio: '');

    final ChatMessage old = ChatMessage(
      id: 'old',
      text: 'Ancien',
      at: DateTime.now().subtract(const Duration(hours: 49)),
      outgoing: true,
      state: MessageState.sent,
      kind: MessageKind.text,
    );
    final ChatMessage received = ChatMessage(
      id: 'in',
      text: 'Reçu',
      at: DateTime.now(),
      outgoing: false,
      state: MessageState.delivered,
      kind: MessageKind.text,
    );
    store.snapshot = <String, dynamic>{
      'v': 5,
      'profile': <String, dynamic>{'pseudo': 'Exaucé', 'bio': ''},
      'messages': <dynamic>[old.toJson(), received.toJson()],
      'contacts': <dynamic>[],
    };
    await state.load();

    expect(await state.editMessage('old', 'Nouveau'), isFalse);
    expect(await state.editMessage('in', 'Nouveau'), isFalse);
  });

  testWidgets('appui long : barre de réactions au-dessus du message', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 2280);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    Bc.apply(Brightness.light);

    final MemoryStore store = MemoryStore()
      ..snapshot = <String, dynamic>{
        'v': 5,
        'profile': <String, dynamic>{'pseudo': 'Exaucé', 'bio': ''},
        'contacts': <dynamic>[
          <String, dynamic>{
            'id': 'c1',
            'name': 'Awa',
            'pub': 'AAAA',
            'lastSeen': 0,
            'bio': '',
          },
        ],
        'messages': <dynamic>[
          <String, dynamic>{
            'id': 'm1',
            'text': 'Bonjour Awa',
            'at': DateTime.now().millisecondsSinceEpoch,
            'out': true,
            'state': 'delivered',
            'contact': 'c1',
            'kind': 'text',
          },
        ],
      };
    final AppState state = AppState(store, transport: FakeTransport());
    await state.load();

    await tester.pumpWidget(
      MaterialApp(
        theme: Bc.theme(Brightness.light),
        home: ChatScreen(state: state, contactId: 'c1'),
      ),
    );
    await tester.pumpAndSettle();

    await tester.longPress(find.text('Bonjour Awa'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Cœur'), findsOneWidget);

    await tester.tap(find.byTooltip('Cœur'));
    await tester.pumpAndSettle();
    expect(state.messages.first.reactions['me'], 'coeur');
  });

  test('dans un salon, chaque réaction garde le nom de la personne', () async {
    final FakeTransport transport = FakeTransport();
    final AppState state = AppState(MemoryStore(), transport: transport);
    await state.createProfile(pseudo: 'Exaucé', bio: '');
    final Room room = await state.createRoom('Atelier', <String>[]);
    await state.sendText('Bienvenue', roomId: room.id);
    final String id = state.messages.first.id;

    await state.setReaction(id, 'coeur');
    expect(state.messages.first.reactionNames['me'], 'Exaucé');

    final ChatMessage copy = ChatMessage.fromJson(
      Map<String, dynamic>.from(state.messages.first.toJson()),
    );
    expect(copy.reactionNames['me'], 'Exaucé');
    expect(state.reactionPeople(copy).first.$2, 'Moi');
  });

  testWidgets('les pastilles montrent le compte et le nom', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 2280);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    Bc.apply(Brightness.light);

    final MemoryStore store = MemoryStore()
      ..snapshot = <String, dynamic>{
        'v': 5,
        'profile': <String, dynamic>{'pseudo': 'Exaucé', 'bio': ''},
        'contacts': <dynamic>[
          <String, dynamic>{
            'id': 'c2',
            'name': 'Kofi',
            'pub': 'BBBB',
            'lastSeen': 0,
            'bio': '',
          },
        ],
        'messages': <dynamic>[
          <String, dynamic>{
            'id': 'm1',
            'text': 'Deux réactions',
            'at': DateTime.now().millisecondsSinceEpoch,
            'out': true,
            'state': 'delivered',
            'contact': 'c2',
            'kind': 'text',
            'rx': <String, dynamic>{'me': 'coeur', 'c2': 'coeur'},
            'rxn': <String, dynamic>{'c2': 'Kofi'},
          },
        ],
      };
    final AppState state = AppState(store, transport: FakeTransport());
    await state.load();

    await tester.pumpWidget(
      MaterialApp(
        theme: Bc.theme(Brightness.light),
        home: ChatScreen(state: state, contactId: 'c2'),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('2'), findsOneWidget);
    await tester.tap(find.text('2'));
    await tester.pumpAndSettle();
    expect(find.text('Kofi'), findsWidgets);
    expect(find.text('Moi'), findsWidgets);
  });

  testWidgets('modifier : le champ reprend le texte, puis Enregistrer', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 2280);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    Bc.apply(Brightness.light);

    final MemoryStore store = MemoryStore()
      ..snapshot = <String, dynamic>{
        'v': 5,
        'profile': <String, dynamic>{'pseudo': 'Exaucé', 'bio': ''},
        'contacts': <dynamic>[
          <String, dynamic>{
            'id': 'c1',
            'name': 'Awa',
            'pub': 'AAAA',
            'lastSeen': 0,
            'bio': '',
          },
        ],
        'messages': <dynamic>[
          <String, dynamic>{
            'id': 'm1',
            'text': 'Version une',
            'at': DateTime.now().millisecondsSinceEpoch,
            'out': true,
            'state': 'delivered',
            'contact': 'c1',
            'kind': 'text',
          },
        ],
      };
    final AppState state = AppState(store, transport: FakeTransport());
    await state.load();

    await tester.pumpWidget(
      MaterialApp(
        theme: Bc.theme(Brightness.light),
        home: ChatScreen(state: state, contactId: 'c1'),
      ),
    );
    await tester.pumpAndSettle();

    await tester.longPress(find.text('Version une'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Modifier'));
    await tester.pumpAndSettle();
    expect(find.text('MODIFICATION'), findsOneWidget);

    await tester.enterText(find.byType(TextField).last, 'Version deux');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Enregistrer'));
    await tester.pumpAndSettle();

    expect(state.messages.first.text, 'Version deux');
    expect(state.messages.first.edited, isTrue);
    expect(find.text(' · modifié'), findsOneWidget);
  });

  testWidgets('effacer pour tout le monde : confirmation puis disparition', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 2280);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    Bc.apply(Brightness.light);

    final MemoryStore store = MemoryStore()
      ..snapshot = <String, dynamic>{
        'v': 5,
        'profile': <String, dynamic>{'pseudo': 'Exaucé', 'bio': ''},
        'contacts': <dynamic>[
          <String, dynamic>{
            'id': 'c1',
            'name': 'Awa',
            'pub': 'AAAA',
            'lastSeen': 0,
            'bio': '',
          },
        ],
        'messages': <dynamic>[
          <String, dynamic>{
            'id': 'm1',
            'text': 'À effacer',
            'at': DateTime.now().millisecondsSinceEpoch,
            'out': true,
            'state': 'delivered',
            'contact': 'c1',
            'kind': 'text',
          },
        ],
      };
    final AppState state = AppState(store, transport: FakeTransport());
    await state.load();

    await tester.pumpWidget(
      MaterialApp(
        theme: Bc.theme(Brightness.light),
        home: ChatScreen(state: state, contactId: 'c1'),
      ),
    );
    await tester.pumpAndSettle();

    await tester.longPress(find.text('À effacer'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Effacer pour tout le monde'));
    await tester.pumpAndSettle();

    expect(find.text('Effacer pour tout le monde ?'), findsOneWidget);
    expect(state.messages.first.deleted, isFalse);

    await tester.tap(find.text('Effacer'));
    await tester.pumpAndSettle();
    expect(state.messages.first.deleted, isTrue);
  });

  test('effacer pour tout le monde hors ligne : la demande part au retour', () async {
    final Pair pair = await Pair.create();
    final String contactId = pair.a.contacts.values.first.id;
    await pair.a.sendText('Message à effacer', contactId: contactId);
    await waitUntil(() => pair.b.messages.isNotEmpty, reason: 'reçu');
    final String id = pair.a.messages.first.id;

    await pair.a.stopNearby();
    await pair.a.deleteForAll(id);
    expect(pair.a.messages.first.deleted, isTrue);
    expect(pair.a.outbox.first['kind'], 'delete');

    await pair.a.startNearby();
    pair.tA.emit('connected', <String, dynamic>{});
    pair.tB.emit('connected', <String, dynamic>{});
    await waitUntil(
      () => pair.a.outbox.isEmpty && pair.b.messages.first.deleted,
      reason: 'effacement envoyé',
    );
  });
}
