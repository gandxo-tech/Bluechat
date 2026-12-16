import 'dart:convert';

import 'package:bluechat/data/relay.dart';
import 'package:bluechat/state/app_state.dart';
import 'package:cryptography/cryptography.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fakes.dart';

Future<(SimpleKeyPair, String)> phone(int seedByte) async {
  final SimpleKeyPair pair = await X25519().newKeyPairFromSeed(
    List<int>.filled(32, seedByte),
  );
  final SimplePublicKey pub = await pair.extractPublicKey();
  return (pair, base64Encode(pub.bytes));
}

void main() {
  test('l\'enveloppe se construit et se déchiffre pour le destinataire', () async {
    final (SimpleKeyPair alice, String alicePub) = await phone(1);
    final (SimpleKeyPair bob, String bobPub) = await phone(2);
    final (SimpleKeyPair carol, String carolPub) = await phone(3);
    final String aliceId = AppState.contactIdFor(base64Decode(alicePub));
    final String carolId = AppState.contactIdFor(base64Decode(carolPub));

    final RelayEnvelope envelope = await buildRelayEnvelope(
      senderIdentity: alice,
      senderPublic: base64Decode(alicePub),
      senderName: 'Alice',
      from: aliceId,
      to: carolId,
      recipientPublicBase64: carolPub,
      messageId: 'm-1',
      payload: <String, dynamic>{'t': 'msg', 'id': 'm-1', 'text': 'Bonjour'},
    );

    final Map<String, dynamic>? clear = await openRelayEnvelope(
      identity: carol,
      envelope: envelope,
      myContactId: carolId,
    );
    expect(clear?['text'], 'Bonjour');

    // B relais ne peut pas ouvrir : ni pour lui, ni avec sa clé.
    final Map<String, dynamic>? relayer = await openRelayEnvelope(
      identity: bob,
      envelope: envelope,
      myContactId: AppState.contactIdFor(base64Decode(bobPub)),
    );
    expect(relayer, isNull);
    expect(jsonEncode(envelope.toJson()), isNot(contains('Bonjour')));
    expect(envelope.path, <String>[aliceId]);
    expect(canForwardRelay(envelope, aliceId), isFalse);
  });

  test('le compteur de sauts décroît et la liste des passages bloque', () async {
    final (SimpleKeyPair alice, String alicePub) = await phone(4);
    final (_, String bobPub) = await phone(5);
    final (_, String carolPub) = await phone(6);
    final String bobId = AppState.contactIdFor(base64Decode(bobPub));
    final String carolId = AppState.contactIdFor(base64Decode(carolPub));
    final RelayEnvelope start = await buildRelayEnvelope(
      senderIdentity: alice,
      senderPublic: base64Decode(alicePub),
      senderName: 'Alice',
      from: AppState.contactIdFor(base64Decode(alicePub)),
      to: carolId,
      recipientPublicBase64: carolPub,
      messageId: 'm-2',
      payload: <String, dynamic>{'t': 'msg', 'id': 'm-2', 'text': 'x'},
      hops: 2,
    );
    final RelayEnvelope afterBob = start.next(start, bobId);
    expect(afterBob.hops, 1);
    expect(afterBob.path, contains(bobId));
    expect(canForwardRelay(afterBob, bobId), isFalse);
    expect(canForwardRelay(afterBob, carolId), isFalse);

    final Set<String> seen = <String>{'m-2'};
    expect(relayAlreadySeen(start, seen, 'autre'), isTrue);

    final RelayEnvelope exhausted = await buildRelayEnvelope(
      senderIdentity: alice,
      senderPublic: base64Decode(alicePub),
      senderName: 'Alice',
      from: AppState.contactIdFor(base64Decode(alicePub)),
      to: carolId,
      recipientPublicBase64: carolPub,
      messageId: 'm-3',
      payload: <String, dynamic>{'t': 'msg', 'id': 'm-3', 'text': 'x'},
      hops: 1,
    );
    expect(canForwardRelay(exhausted.next(exhausted, bobId), 'bob'), isFalse);
  });

  test('la file survit à la fermeture et se nettoie après 7 jours', () async {
    final (SimpleKeyPair me, String myPub) = await phone(7);
    final (_, String peerPub) = await phone(8);
    final MemoryStore store = MemoryStore()
      ..snapshot = <String, dynamic>{
        'v': 5,
        'identity': <String, dynamic>{
          'seed': base64Encode(
            await me.extractPrivateKeyBytes(),
          ),
          'pub': myPub,
        },
        'contacts': <dynamic>[
          <String, dynamic>{
            'id': 'peer',
            'name': 'Awa',
            'pub': peerPub,
            'lastSeen': 0,
            'bio': '',
          },
        ],
        'messages': <dynamic>[],
      };
    final AppState state = AppState(store, transport: FakeTransport());
    await state.load();
    await state.sendText('En attente', contactId: 'peer');
    expect(state.relayQueue, isNotEmpty);

    final AppState reopened = AppState(store, transport: FakeTransport());
    await reopened.load();
    expect(reopened.relayQueue, isNotEmpty);

    final Map<String, dynamic> entry = reopened.relayQueue.values.first;
    final Map<String, dynamic> env = entry['env'] as Map<String, dynamic>;
    env['at'] = DateTime.now()
        .subtract(const Duration(days: 8))
        .millisecondsSinceEpoch;
    expect(purgeRelayQueue(reopened.relayQueue), 1);
    expect(reopened.relayQueue, isEmpty);
  });

  test('le relais se coupe par le réglage et sous 15 %', () async {
    final AppState state = AppState(MemoryStore(), transport: FakeTransport());
    await state.load();
    expect(state.relayActive, isTrue);
    await state.setRelayEnabled(false);
    expect(state.relayActive, isFalse);
    expect(await state.flushRelay(), 0);

    await state.setRelayEnabled(true);
    expect(state.relayActive, isTrue);
    state.veille.battery = 12;
    state.veille.lowBattery = true;
    expect(state.relayActive, isFalse);
    expect(state.relayStateLabel, contains('15'));
  });

  test('enveloppe forgée avec une autre clé est rejetée', () async {
    final (SimpleKeyPair alice, String alicePub) = await phone(11);
    final (SimpleKeyPair carol, String carolPub) = await phone(12);
    final (SimpleKeyPair eve, String evePub) = await phone(13);
    final String aliceId = AppState.contactIdFor(base64Decode(alicePub));
    final String carolId = AppState.contactIdFor(base64Decode(carolPub));

    // Eve forge une enveloppe prétendant venir d'Alice.
    final RelayEnvelope forged = await buildRelayEnvelope(
      senderIdentity: eve,
      senderPublic: base64Decode(evePub),
      senderName: 'Eve',
      from: aliceId,
      to: carolId,
      recipientPublicBase64: carolPub,
      messageId: 'm-forged',
      payload: <String, dynamic>{'t': 'msg', 'id': 'm-forged', 'text': 'faux'},
    );
    final Map<String, dynamic>? opened = await openRelayEnvelope(
      identity: carol,
      envelope: forged,
      myContactId: carolId,
    );
    expect(opened, isNull);
  });

  test('enveloppe légitime est acceptée', () async {
    final (SimpleKeyPair alice, String alicePub) = await phone(21);
    final (SimpleKeyPair carol, String carolPub) = await phone(22);
    final String aliceId = AppState.contactIdFor(base64Decode(alicePub));
    final String carolId = AppState.contactIdFor(base64Decode(carolPub));

    final RelayEnvelope env = await buildRelayEnvelope(
      senderIdentity: alice,
      senderPublic: base64Decode(alicePub),
      senderName: 'Alice',
      from: aliceId,
      to: carolId,
      recipientPublicBase64: carolPub,
      messageId: 'm-ok',
      payload: <String, dynamic>{'t': 'msg', 'id': 'm-ok', 'text': 'vrai'},
    );
    final Map<String, dynamic>? opened = await openRelayEnvelope(
      identity: carol,
      envelope: env,
      myContactId: carolId,
    );
    expect(opened?['text'], 'vrai');
  });

}
