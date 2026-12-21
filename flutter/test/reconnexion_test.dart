import 'dart:async';
import 'dart:convert';

import 'package:bluechat/data/models.dart';
import 'package:bluechat/nearby/mesh.dart';
import 'package:bluechat/nearby/nearby_transport.dart';
import 'package:bluechat/state/app_state.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fakes.dart';

/// Transport qui retient les appels de connexion et d'acceptation.
class LinkTransport extends FakeTransport {
  LinkTransport({super.endpointId});

  final List<String> connectedTo = <String>[];
  final List<String> accepted = <String>[];

  @override
  Future<void> connect(String id) async => connectedTo.add(id);

  @override
  Future<void> accept(String id) async => accepted.add(id);
}

Future<AppState> _pair(AppState state, FakeTransport transport) async {
  await state.createProfile(pseudo: 'Exaucé', bio: 'Cotonou');
  await state.startNearby();
  return state;
}

void main() {
  test('le nom diffusé porte le début du code du téléphone', () async {
    final LinkTransport transport = LinkTransport(endpointId: 'ep-a');
    final AppState state = await _pair(AppState(MemoryStore(), transport: transport), transport);
    final String? fp = state.myFingerprint;
    expect(fp, isNotNull);
    expect(state.advertisingName, endsWith(fp!.substring(0, 8)));
    expect(state.advertisingName.length, lessThanOrEqualTo(24));
  });

  test('un contact connu se reconnecte et s\'accepte sans geste', () async {
    // Appairage initial réel pour obtenir la clé de l'autre téléphone.
    final FakeTransport ta = FakeTransport(endpointId: 'ep-a')..peerEndpointId = 'ep-b';
    final FakeTransport tb = FakeTransport(endpointId: 'ep-b')..peerEndpointId = 'ep-a';
    ta.peer = tb;
    tb.peer = ta;
    final AppState a = AppState(MemoryStore(), transport: ta);
    final AppState b = AppState(MemoryStore(), transport: tb);
    await a.startNearby();
    await b.startNearby();
    ta.emit('connected', <String, dynamic>{});
    tb.emit('connected', <String, dynamic>{});
    final DateTime end = DateTime.now().add(const Duration(seconds: 3));
    while (!(a.contacts.length == 1 && b.contacts.length == 1)) {
      if (DateTime.now().isAfter(end)) fail('appairage initial échoué');
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }

    // Après une coupure, B retrouve A par son nom diffusé (nom + code).
    final LinkTransport link = LinkTransport(endpointId: 'ep-new');
    final AppState b2 = AppState(
      MemoryStore()
        ..snapshot = <String, dynamic>{
          'v': 5,
          'profile': <String, dynamic>{'pseudo': 'Awa', 'bio': ''},
          'identity': <String, dynamic>{
            'seed': base64Encode(List<int>.filled(32, 7)),
          },
          'contacts': b.contacts.values.map((NearbyContact c) => c.toJson()).toList(),
          'messages': <dynamic>[],
        },
      transport: link,
    );
    await b2.load();
    await b2.startNearby();
    final String advertised = a.advertisingName;
    link.emit('endpointFound', <String, dynamic>{'id': 'ep-a2', 'name': advertised});
    await Future<void>.delayed(const Duration(milliseconds: 30));
    expect(link.connectedTo, contains('ep-a2'));

    // L'autre côté voit la demande : contact connu = accepté tout seul.
    link.emit('connectionInitiated', <String, dynamic>{
      'id': 'ep-a2',
      'name': advertised,
      'code': '1234',
      'incoming': true,
    });
    await Future<void>.delayed(const Duration(milliseconds: 30));
    expect(link.accepted, contains('ep-a2'));
    expect(b2.mesh.pending, isEmpty);
  });

  test('un inconnu demande toujours confirmation', () async {
    final LinkTransport link = LinkTransport(endpointId: 'ep-x');
    final AppState state = AppState(MemoryStore(), transport: link);
    await _pair(state, link);
    link.emit('connectionInitiated', <String, dynamic>{
      'id': 'ep-inconnu',
      'name': 'Téléphone inconnu',
      'code': '9999',
      'incoming': true,
    });
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(link.accepted, isEmpty);
    expect(state.mesh.pending.length, 1);
    expect(state.mesh.pending.first.codeLabel, '99 99');
  });

  test('le message chiffré porte l\'expéditeur pour la veille', () async {
    final FakeTransport ta = FakeTransport(endpointId: 'ep-a')..peerEndpointId = 'ep-b';
    final FakeTransport tb = FakeTransport(endpointId: 'ep-b')..peerEndpointId = 'ep-a';
    ta.peer = tb;
    tb.peer = ta;
    final AppState a = AppState(MemoryStore(), transport: ta);
    final AppState b = AppState(MemoryStore(), transport: tb);
    await a.startNearby();
    await b.startNearby();
    ta.emit('connected', <String, dynamic>{});
    tb.emit('connected', <String, dynamic>{});
    final DateTime end = DateTime.now().add(const Duration(seconds: 3));
    while (!(a.contacts.length == 1 && b.contacts.length == 1)) {
      if (DateTime.now().isAfter(end)) fail('appairage échoué');
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    await a.sendText('coucou');
    await Future<void>.delayed(const Duration(milliseconds: 50));
    final Map<String, dynamic> sealed =
        jsonDecode(utf8.decode(ta.sentPayloads.last)) as Map<String, dynamic>;
    expect(sealed['from'], a.myContactId);
    expect(utf8.decode(ta.sentPayloads.last), isNot(contains('coucou')));
  });

  test('le retour au premier plan garde le lien existant', () async {
    final FakeTransport ta = FakeTransport(endpointId: 'ep-a')..peerEndpointId = 'ep-b';
    final FakeTransport tb = FakeTransport(endpointId: 'ep-b')..peerEndpointId = 'ep-a';
    ta.peer = tb;
    tb.peer = ta;
    final AppState a = AppState(MemoryStore(), transport: ta);
    await a.startNearby();
    ta.emit('connected', <String, dynamic>{});
    await Future<void>.delayed(const Duration(milliseconds: 10));
    expect(a.mesh.anyConnected, isTrue);
    await a.onAppResumed();
    expect(a.appInBackground, isFalse);
    expect(a.mesh.anyConnected, isTrue);
  });
}
