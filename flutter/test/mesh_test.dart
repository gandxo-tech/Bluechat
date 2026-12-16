import 'dart:convert';

import 'package:bluechat/data/models.dart';
import 'package:bluechat/nearby/mesh.dart';
import 'package:bluechat/state/app_state.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fakes.dart';

class CountingTransport extends FakeTransport {
  int stops = 0;
  int starts = 0;
  @override
  Future<void> stop() async {
    stops++;
  }

  @override
  Future<void> start(String name) async {
    starts++;
  }
}

Future<void> _settle([int ms = 400]) =>
    Future<void>.delayed(Duration(milliseconds: ms));

/// Attend qu'une condition devienne vraie : le Bluetooth est asynchrone.
Future<void> _waitFor(bool Function() condition, {String? reason}) async {
  final DateTime end = DateTime.now().add(const Duration(seconds: 5));
  while (!condition()) {
    if (DateTime.now().isAfter(end)) {
      fail('Délai dépassé : ${reason ?? 'condition jamais vraie'}');
    }
    await Future<void>.delayed(const Duration(milliseconds: 20));
  }
}

class Pair {
  Pair(this.a, this.b, this.transportA, this.transportB);

  final AppState a;
  final AppState b;
  final FakeTransport transportA;
  final FakeTransport transportB;

  static Future<Pair> create() async {
    final FakeTransport transportA = FakeTransport(endpointId: 'ep-a')
      ..peerEndpointId = 'ep-b';
    final FakeTransport transportB = FakeTransport(endpointId: 'ep-b')
      ..peerEndpointId = 'ep-a';
    transportA.peer = transportB;
    transportB.peer = transportA;

    final AppState a = AppState(MemoryStore(), transport: transportA);
    final AppState b = AppState(MemoryStore(), transport: transportB);
    await a.createProfile(pseudo: 'Exaucé', bio: 'Cotonou');
    await b.createProfile(pseudo: 'Awa', bio: 'Cotonou');
    await a.startNearby();
    await b.startNearby();
    return Pair(a, b, transportA, transportB);
  }

  Future<void> connect() async {
    transportA.emit('connected', <String, dynamic>{});
    transportB.emit('connected', <String, dynamic>{});
    await _settle();
    await _settle();
  }
}

void main() {
  test('appairage : les deux appareils échangent leur clé et se connaissent', () async {
    final Pair pair = await Pair.create();
    await pair.connect();
    await _waitFor(
      () => pair.a.contacts.length == 1 && pair.b.contacts.length == 1,
      reason: 'clés échangées',
    );

    expect(pair.a.contacts.length, 1);
    expect(pair.b.contacts.length, 1);
    expect(pair.a.contacts.values.first.name, 'Awa');
    expect(pair.b.contacts.values.first.name, 'Exaucé');
    expect(pair.a.mesh.anyConnected, isTrue);
    expect(pair.b.mesh.anyConnected, isTrue);
  });

  test('un message part, arrive, et revient « remis »', () async {
    final Pair pair = await Pair.create();
    await pair.connect();

    await pair.a.sendText('Bonjour Awa');
    await _waitFor(
      () => pair.b.messages.isNotEmpty && pair.a.messages.first.state == MessageState.delivered,
      reason: 'message reçu et accusé',
    );

    expect(pair.b.messages.length, 1);
    expect(pair.b.messages.first.text, 'Bonjour Awa');
    expect(pair.b.messages.first.outgoing, isFalse);

    expect(pair.a.messages.length, 1);
    expect(pair.a.messages.first.state, MessageState.delivered);
  });

  test('rien ne circule en clair sur le Bluetooth', () async {
    final Pair pair = await Pair.create();
    await pair.connect();
    await pair.a.sendText('mot secret');
    await _waitFor(() => pair.b.messages.isNotEmpty, reason: 'message reçu');

    for (final List<int> payload in pair.transportA.sentPayloads) {
      final String text = utf8.decode(payload, allowMalformed: true);
      expect(text.contains('mot secret'), isFalse);
    }
  });

  test('la file survit au redémarrage puis part seule', () async {
    final FakeTransport transportA = FakeTransport(endpointId: 'ep-a')
      ..peerEndpointId = 'ep-b';
    final MemoryStore storeA = MemoryStore();
    final AppState first = AppState(storeA, transport: transportA);
    await first.createProfile(pseudo: 'Exaucé', bio: '');
    await first.sendText('message en attente');
    expect(first.messages.first.state, MessageState.queued);

    // Redémarrage : nouvel état, même stockage.
    final FakeTransport transportB = FakeTransport(endpointId: 'ep-b')
      ..peerEndpointId = 'ep-a';
    final MemoryStore storeB = MemoryStore();
    final FakeTransport linking = FakeTransport(endpointId: 'ep-b')
      ..peerEndpointId = 'ep-a';
    transportA.peer = linking;
    linking.peer = transportA;

    final AppState restarted = AppState(storeA, transport: transportA);
    await restarted.load();
    final AppState peer = AppState(storeB, transport: transportB);
    await peer.createProfile(pseudo: 'Awa', bio: '');
    transportB.peer = transportA;
    transportA.peer = transportB;

    expect(restarted.messages.first.state, MessageState.queued);

    await restarted.startNearby();
    await peer.startNearby();
    transportA.emit('connected', <String, dynamic>{});
    transportB.emit('connected', <String, dynamic>{});
    await _waitFor(
      () => peer.messages.isNotEmpty && restarted.messages.first.state == MessageState.delivered,
      reason: 'file vidée après redémarrage',
    );

    expect(peer.messages.length, 1);
    expect(peer.messages.first.text, 'message en attente');
    expect(restarted.messages.first.state, MessageState.delivered);
  });


test('envoi instantané vers un contact déjà ajouté : pas d’attente de scan', () async {
  final Pair pair = await Pair.create();
  await pair.connect();
  await _waitFor(
    () => pair.a.contacts.length == 1 && pair.b.contacts.length == 1,
    reason: 'contact ajouté',
  );

  final int before = pair.transportA.sentPayloads.length;
  await pair.a.sendText('Message instantané');
  // L’envoi direct doit écrire sur le transport sans délai ni rediscovery.
  expect(pair.transportA.sentPayloads.length, greaterThan(before));
  expect(pair.a.messages, isNotEmpty);
  expect(pair.a.messages.first.text, 'Message instantané');
  expect(pair.a.mesh.anyConnected, isTrue);
});

test('refresh ne coupe pas le Bluetooth', () async {
  final CountingTransport transport = CountingTransport();
  final MeshController mesh = MeshController(transport);
  await mesh.start();
  await mesh.refresh();
  expect(transport.stops, 0);
  expect(transport.starts, greaterThanOrEqualTo(2));
});
}