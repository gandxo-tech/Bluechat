import 'dart:io';
import 'dart:typed_data';

import 'package:bluechat/data/models.dart';
import 'package:bluechat/state/app_state.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fakes.dart';

Future<void> waitUntil(bool Function() condition, {String reason = 'condition', int seconds = 8}) async {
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

  static Future<Pair> create({BcVisibility visibility = BcVisibility.visible}) async {
    final FakeTransport tA = FakeTransport(endpointId: 'ep-a')..peerEndpointId = 'ep-b';
    final FakeTransport tB = FakeTransport(endpointId: 'ep-b')..peerEndpointId = 'ep-a';
    tA.peer = tB;
    tB.peer = tA;
    final AppState a = AppState(MemoryStore(), transport: tA);
    final AppState b = AppState(MemoryStore(), transport: tB);
    await a.createProfile(pseudo: 'Exaucé', bio: '');
    await b.createProfile(pseudo: 'Awa', bio: '');
    if (visibility != BcVisibility.visible) await a.setVisibility(visibility);
    await a.startNearby();
    await b.startNearby();
    tA.emit('connected', <String, dynamic>{});
    tB.emit('connected', <String, dynamic>{});
    await waitUntil(() => a.contacts.isNotEmpty && b.contacts.isNotEmpty, reason: 'appairage');
    return Pair(a, b, tA, tB);
  }
}

void main() {
  test('visibilité invisible : les autres voient « Contact Bluechat »', () async {
    final Pair pair = await Pair.create(visibility: BcVisibility.invisible);
    expect(pair.a.displayName, 'Contact Bluechat');
    expect(pair.b.contacts.values.first.name, 'Contact Bluechat');
  });

  test('visibilité anonyme : quatre caractères tirés de la clé', () async {
    final Pair pair = await Pair.create(visibility: BcVisibility.anonymous);
    final String name = pair.b.contacts.values.first.name;
    expect(name.startsWith('Anonyme '), isTrue);
    expect(name.substring(8).length, 4);
    expect(name, pair.a.displayName);
  });

  test('salon : invitation, demande d\'entrée, acceptation puis message', () async {
    final Pair pair = await Pair.create();
    final String contactId = pair.a.contacts.values.first.id;

    final Room room = await pair.a.createRoom('Atelier', <String>[contactId]);
    await waitUntil(() => pair.b.rooms.isNotEmpty, reason: 'invitation reçue');
    expect(pair.b.rooms.first.name, 'Atelier');
    expect(pair.b.rooms.first.status, RoomStatus.invited);

    await pair.b.requestJoin(room.id);
    await waitUntil(() => pair.a.roomById(room.id)!.requests.isNotEmpty, reason: 'demande reçue');
    expect(pair.a.roomById(room.id)!.requests.first.contactId, pair.a.contacts.values.first.id);

    final String requesterId = pair.a.roomById(room.id)!.requests.first.contactId;
    await pair.a.acceptJoin(room.id, requesterId);
    await waitUntil(
      () => pair.b.roomById(room.id)?.status == RoomStatus.active,
      reason: 'salon accepté',
    );
    expect(pair.b.roomById(room.id)!.members, contains(requesterId));

    await pair.a.sendText('Bienvenue dans le salon', roomId: room.id);
    await waitUntil(() => pair.b.messages.isNotEmpty, reason: 'message de salon reçu');
    expect(pair.b.messages.first.roomId, room.id);
    expect(pair.b.messages.first.text, 'Bienvenue dans le salon');
  });

  test('un membre déconnecté ne bloque pas le salon', () async {
    final Pair pair = await Pair.create();
    final String contactId = pair.a.contacts.values.first.id;
    await pair.a.createRoom('Atelier', <String>[contactId]);
    await waitUntil(() => pair.b.rooms.isNotEmpty, reason: 'invitation reçue');
    final String roomId = pair.b.rooms.first.id;
    await pair.b.requestJoin(roomId);
    await waitUntil(() => pair.a.roomById(roomId)!.requests.isNotEmpty, reason: 'demande');
    await pair.a.acceptJoin(roomId, pair.a.roomById(roomId)!.requests.first.contactId);
    await waitUntil(() => pair.b.roomById(roomId)?.status == RoomStatus.active, reason: 'actif');

    // Le contact disparaît : le message reste en file, sans blocage.
    pair.tA.emit('disconnected', <String, dynamic>{});
    await Future<void>.delayed(const Duration(milliseconds: 100));
    await pair.a.sendText('Toujours là ?', roomId: roomId);
    await Future<void>.delayed(const Duration(milliseconds: 200));
    expect(pair.a.messages.last.state, MessageState.queued);

    pair.tA.emit('connected', <String, dynamic>{});
    await waitUntil(
      () => pair.b.messages.any((ChatMessage item) => item.text == 'Toujours là ?'),
      reason: 'file vidée au retour',
    );
  });

  test('photo ou fichier : transfert par morceaux, message à la fin', () async {
    final Pair pair = await Pair.create();
    final Directory dir = Directory.systemTemp.createTempSync('bluechat-test');
    final File file = File('${dir.path}/plan.bin');
    final Uint8List bytes = Uint8List.fromList(
      List<int>.generate(40 * 1024, (int index) => index % 251),
    );
    await file.writeAsBytes(bytes);

    await pair.a.sendAttachment(
      path: file.path,
      name: 'plan.bin',
      size: bytes.length,
      kind: MessageKind.file,
    );

    await waitUntil(
      () => pair.b.messages.any((ChatMessage item) => item.kind == MessageKind.file),
      reason: 'fichier reçu',
    );
    final ChatMessage received =
        pair.b.messages.firstWhere((ChatMessage item) => item.kind == MessageKind.file);
    expect(received.fileSize, bytes.length);
    expect(received.progress, 1.0);
    final List<int> copy = await File(received.filePath!).readAsBytes();
    expect(copy.length, bytes.length);
    expect(copy, bytes);

    await waitUntil(
      () => pair.a.messages.first.state == MessageState.delivered,
      reason: 'accusé de fin de transfert',
    );
    dir.deleteSync(recursive: true);
  });

  test('réponse citée et suppression pour tout le monde', () async {
    final Pair pair = await Pair.create();
    await pair.a.sendText('Premier message');
    await waitUntil(() => pair.b.messages.isNotEmpty, reason: 'premier message');

    final String originalId = pair.b.messages.first.id;
    await pair.b.sendText('Je réponds', replyToId: originalId);
    await waitUntil(
      () => pair.a.messages.any((ChatMessage item) => item.text == 'Je réponds'),
      reason: 'réponse reçue',
    );
    final ChatMessage reply =
        pair.a.messages.firstWhere((ChatMessage item) => item.text == 'Je réponds');
    expect(reply.replyText, 'Premier message');

    await pair.a.deleteForAll(pair.a.messages.first.id);
    await waitUntil(
      () => pair.b.messages.first.deleted,
      reason: 'suppression reçue',
    );
  });
}
