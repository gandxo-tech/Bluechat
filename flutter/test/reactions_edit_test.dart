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

    await pair.a.setReaction(id, '❤️');
    expect(pair.a.messages.first.reactions['me'], '❤️');
    await pair.a.setReaction(id, '👍');
    expect(pair.a.messages.first.reactions['me'], '👍');
    expect(pair.a.messages.first.reactions.length, 1);
    await pair.a.setReaction(id, '👍');
    expect(pair.a.messages.first.reactions, isEmpty);
  });

  test('la réaction arrive par Bluetooth et survit au redémarrage', () async {
    final Pair pair = await Pair.create();
    final String contactA = pair.a.contacts.values.first.id;
    await pair.a.sendText('Regarde ça', contactId: contactA);
    await waitUntil(() => pair.b.messages.isNotEmpty, reason: 'message reçu');
    final String id = pair.a.messages.first.id;

    await pair.a.setReaction(id, '😂');
    await waitUntil(
      () => pair.b.messages.first.reactions.values.contains('😂'),
      reason: 'réaction reçue',
    );

    final int index = pair.b.messages.indexWhere(
      (ChatMessage item) => item.id == id,
    );
    final ChatMessage copy = ChatMessage.fromJson(
      Map<String, dynamic>.from(pair.b.messages[index].toJson()),
    );
    expect(copy.reactions.values, contains('😂'));
    expect(copy.reactions.length, 1);
  });

  test('hors ligne, la réaction attend dans la file', () async {
    final Pair pair = await Pair.create();
    final String contactId = pair.a.contacts.values.first.id;
    await pair.a.sendText('Pour plus tard', contactId: contactId);
    final String id = pair.a.messages.first.id;
    await pair.a.stopNearby();
    await pair.a.setReaction(id, '🙏');
    expect(pair.a.outbox, hasLength(1));
    expect(pair.a.outbox.first['kind'], 'react');
    await pair.a.setReaction(id, '😮');
    expect(pair.a.outbox, hasLength(1));
    expect(pair.a.outbox.first['emoji'], '😮');
  });

  test('hors ligne, la réaction part au retour à portée', () async {
    final Pair pair = await Pair.create();
    final String contactId = pair.a.contacts.values.first.id;
    await pair.a.sendText('À réagir plus tard', contactId: contactId);
    await waitUntil(() => pair.b.messages.isNotEmpty, reason: 'reçu');
    final String id = pair.a.messages.first.id;
    await pair.a.stopNearby();
    await pair.a.setReaction(id, '😢');
    expect(pair.a.outbox, hasLength(1));

    await pair.a.startNearby();
    pair.tA.emit('connected', <String, dynamic>{});
    pair.tB.emit('connected', <String, dynamic>{});
    await waitUntil(
      () => pair.a.outbox.isEmpty &&
          pair.b.messages.first.reactions.values.contains('😢'),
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
    expect(find.text('❤️'), findsOneWidget);

    await tester.tap(find.text('❤️'));
    await tester.pumpAndSettle();
    expect(state.messages.first.reactions['me'], '❤️');
  });
}
