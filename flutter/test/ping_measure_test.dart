// Mesure du ping entre deux appareils Bluechat, côté test uniquement.
//
// Aucun bouton « ping » n'existe dans l'application. Ce fichier simule deux
// téléphones reliés par un transport Bluetooth en mémoire, avec un délai
// radio réglable (30 ms par trajet). Il mesure :
//   - le délai d'envoi à réception (A -> B) ;
//   - le temps aller-retour de l'accusé de réception (A -> B -> A).
//
// Lancer : flutter test test/ping_measure_test.dart --reporter expanded

import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:bluechat/data/models.dart';
import 'package:bluechat/nearby/nearby_transport.dart';
import 'package:bluechat/state/app_state.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fakes.dart';

/// Radio simulée : chaque envoi met [oneWay] avant d'arriver chez l'autre.
class RadioTransport implements NearbyTransport {
  RadioTransport({
    required this.endpointId,
    required this.peerEndpointId,
    this.oneWay = const Duration(milliseconds: 30),
  });

  final String endpointId;
  final String peerEndpointId;
  final StreamController<NearbySignal> _signals =
      StreamController<NearbySignal>.broadcast();
  final Duration oneWay;
  RadioTransport? peer;

  /// Coupe le lien radio : les envois sont perdus sans erreur.
  bool cut = false;

  /// Perd le prochain bloc envoyé (simule une trame Bluetooth perdue).
  bool dropNext = false;

  @override
  Stream<NearbySignal> get signals => _signals.stream;

  void emit(String type, [Map<String, dynamic> data = const <String, dynamic>{}]) {
    _signals.add(NearbySignal(type, <String, dynamic>{'id': peerEndpointId, ...data}));
  }

  @override
  Future<void> send(String id, Uint8List bytes) async {
    if (cut) return;
    if (dropNext) {
      dropNext = false;
      return;
    }
    final RadioTransport? other = peer;
    if (other == null) return;
    Timer(other.oneWay, () {
      if (other.cut || _signals.isClosed) return;
      other._signals.add(
        NearbySignal('payload', <String, dynamic>{
          'id': other.peerEndpointId,
          'data': base64Encode(bytes),
        }),
      );
    });
  }

  @override
  Future<NearbyPermissions> checkPermissions() async =>
      const NearbyPermissions(granted: true, bluetooth: true);
  @override
  Future<NearbyPermissions> requestPermissions() async =>
      const NearbyPermissions(granted: true, bluetooth: true);
  @override
  Future<Map<String, dynamic>> status() async => <String, dynamic>{
    'bluetooth': true,
    'advertising': true,
    'discovering': true,
  };
  @override
  Future<void> start(String name) async {}
  @override
  Future<void> startTransfer(String name) async {}
  @override
  Future<void> stop() async {}
  @override
  Future<void> connect(String id) async {}
  @override
  Future<void> accept(String id) async {}
  @override
  Future<void> reject(String id) async {}
  @override
  Future<void> disconnect(String id) async {}
  @override
  Future<void> openSettings() async {}
}

class PingPair {
  PingPair(this.a, this.b, this.ta, this.tb);
  final AppState a;
  final AppState b;
  final RadioTransport ta;
  final RadioTransport tb;

  static Future<PingPair> create({
    Duration oneWay = const Duration(milliseconds: 30),
  }) async {
    final RadioTransport ta = RadioTransport(
      endpointId: 'ep-a',
      peerEndpointId: 'ep-b',
      oneWay: oneWay,
    );
    final RadioTransport tb = RadioTransport(
      endpointId: 'ep-b',
      peerEndpointId: 'ep-a',
      oneWay: oneWay,
    );
    ta.peer = tb;
    tb.peer = ta;
    final AppState a = AppState(MemoryStore(), transport: ta);
    final AppState b = AppState(MemoryStore(), transport: tb);
    await a.createProfile(pseudo: 'Exaucé', bio: 'Cotonou');
    await b.createProfile(pseudo: 'Awa', bio: 'Cotonou');
    await a.startNearby();
    await b.startNearby();
    return PingPair(a, b, ta, tb);
  }

  Future<void> connect() async {
    ta.emit('connected');
    tb.emit('connected');
    final DateTime end = DateTime.now().add(const Duration(seconds: 5));
    while (!(a.contacts.length == 1 && b.contacts.length == 1)) {
      if (DateTime.now().isAfter(end)) fail('clés non échangées');
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
  }
}

Future<int> _msUntil(bool Function() condition, {required int timeoutMs}) async {
  final Stopwatch watch = Stopwatch()..start();
  while (!condition()) {
    if (watch.elapsedMilliseconds > timeoutMs) return -1;
    await Future<void>.delayed(const Duration(milliseconds: 1));
  }
  return watch.elapsedMilliseconds;
}

void main() {
  const int radioMs = 30;

  test('mesure 1 : délai de réception et ping aller-retour, à portée', () async {
    final PingPair pair = await PingPair.create(oneWay: const Duration(milliseconds: radioMs));
    await pair.connect();
    final Stopwatch watch = Stopwatch()..start();
    await pair.a.sendText('ping 1');
    final int receive = await _msUntil(
      () => pair.b.messages.any((ChatMessage m) => m.text == 'ping 1'),
      timeoutMs: 5000,
    );
    final int rtt = await _msUntil(
      () => pair.a.messages.first.state == MessageState.delivered,
      timeoutMs: 5000,
    );
    watch.stop();
    // ignore: avoid_print
    print('MESURE|à portée|radio=$radioMs ms|réception=${receive}ms|ping_RTT=${rtt}ms');
    expect(receive, greaterThanOrEqualTo(radioMs));
    expect(rtt, greaterThan(0));
  });

  test('mesure 2 : un bloc perdu est-il rattrapé ?', () async {
    final PingPair pair = await PingPair.create(oneWay: const Duration(milliseconds: radioMs));
    await pair.connect();
    pair.ta.dropNext = true; // le message part dans le vide
    final Stopwatch watch = Stopwatch()..start();
    await pair.a.sendText('ping perdu');
    final int recover = await _msUntil(
      () =>
          pair.b.messages.any((ChatMessage m) => m.text == 'ping perdu') &&
          pair.a.messages.first.state == MessageState.delivered,
      timeoutMs: 8000,
    );
    watch.stop();
    // ignore: avoid_print
    print('MESURE|bloc perdu|radio=$radioMs ms|récupération=${recover < 0 ? 'ÉCHEC (> 8000ms)' : '${recover}ms'}');
    expect(recover, greaterThanOrEqualTo(0), reason: 'message perdu jamais rattrapé');
  });

  test('mesure 3 : hors portée puis retour, délai depuis la reconnexion', () async {
    final PingPair pair = await PingPair.create(oneWay: const Duration(milliseconds: radioMs));
    await pair.connect();
    pair.ta.cut = true;
    pair.tb.cut = true;
    pair.ta.emit('disconnected');
    pair.tb.emit('disconnected');
    await Future<void>.delayed(const Duration(milliseconds: 30));
    await pair.a.sendText('ping hors portée');
    await Future<void>.delayed(const Duration(milliseconds: 200));
    expect(
      pair.a.messages.first.state,
      isNot(MessageState.delivered),
      reason: 'pas de remise hors portée',
    );
    pair.ta.cut = false;
    pair.tb.cut = false;
    pair.ta.emit('connected');
    pair.tb.emit('connected');
    final int after = await _msUntil(
      () =>
          pair.b.messages.any((ChatMessage m) => m.text == 'ping hors portée') &&
          pair.a.messages.first.state == MessageState.delivered,
      timeoutMs: 8000,
    );
    // ignore: avoid_print
    print('MESURE|hors portée → retour|radio=$radioMs ms|délai après reconnexion=${after < 0 ? 'ÉCHEC (> 8000ms)' : '${after}ms'}');
    expect(after, greaterThanOrEqualTo(0));
  });

  test('mesure 4 : l\'accusé perdu est-il renvoyé ?', () async {
    final PingPair pair = await PingPair.create(oneWay: const Duration(milliseconds: radioMs));
    await pair.connect();
    pair.tb.dropNext = true; // l'accusé de B vers A est perdu
    final Stopwatch watch = Stopwatch()..start();
    await pair.a.sendText('ping ack perdu');
    final int recover = await _msUntil(
      () => pair.a.messages.first.state == MessageState.delivered,
      timeoutMs: 8000,
    );
    watch.stop();
    // ignore: avoid_print
    print('MESURE|accusé perdu|radio=$radioMs ms|récupération=${recover < 0 ? 'ÉCHEC (> 8000ms)' : '${recover}ms'}');
    expect(recover, greaterThanOrEqualTo(0), reason: 'accusé perdu jamais renvoyé');
  });
}
