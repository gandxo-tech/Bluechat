import 'dart:io';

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
  int seconds = 10,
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
  test('transférer un texte crée un nouveau message chez le destinataire', () async {
    final Pair pair = await Pair.create();
    final String contactB = pair.a.contacts.values.first.id;
    await pair.a.sendText('Message à transférer', contactId: contactB);
    final String id = pair.a.messages.first.id;

    final List<String> names = await pair.a.transferMessages(
      <String>[id],
      <String>['contact:$contactB'],
    );
    expect(names, <String>['Awa']);
    await waitUntil(
      () => pair.b.messages.length == 2,
      reason: 'transfert reçu',
    );
    expect(pair.b.messages.last.text, 'Message à transférer');
  });

  test('transférer une photo garde sa légende', () async {
    final Pair pair = await Pair.create();
    final String contactB = pair.a.contacts.values.first.id;
    final Directory dir = Directory.systemTemp.createTempSync('bluechat-t');
    addTearDown(() => dir.deleteSync(recursive: true));
    final File photo = File('${dir.path}/photo.jpg')
      ..writeAsBytesSync(List<int>.filled(120, 7));

    await pair.a.sendAttachment(
      path: photo.path,
      name: 'photo.jpg',
      size: 120,
      kind: MessageKind.photo,
      contactId: contactB,
      caption: 'Ma photo',
    );
    await waitUntil(
      () => pair.b.messages.isNotEmpty,
      reason: 'photo reçue',
    );
    final ChatMessage source = pair.a.messages.last;
    await pair.a.transferMessages(<String>[source.id], <String>[
      'contact:$contactB',
    ]);
    await waitUntil(
      () => pair.b.messages.any(
        (ChatMessage item) =>
            item.kind == MessageKind.photo && item.text == 'Ma photo',
      ),
      reason: 'photo transférée',
    );
    final ChatMessage copy = pair.b.messages.firstWhere(
      (ChatMessage item) => item.kind == MessageKind.photo && item.text == 'Ma photo',
    );
    expect(copy.filePath, isNotNull);
    expect(File(copy.filePath!).existsSync(), isTrue);
  });

  test('transférer vers deux destinataires d\'un coup', () async {
    final Pair pair = await Pair.create();
    final String contactB = pair.a.contacts.values.first.id;
    final Room room = await pair.a.createRoom('Atelier', <String>[contactB]);
    await waitUntil(() => pair.b.rooms.isNotEmpty, reason: 'invitation');
    await pair.b.requestJoin(room.id);
    await waitUntil(
      () => pair.a.roomById(room.id)!.requests.isNotEmpty,
      reason: 'demande',
    );
    await pair.a.acceptJoin(room.id, pair.a.roomById(room.id)!.requests.first.contactId);
    await waitUntil(
      () => pair.b.roomById(room.id)?.status == RoomStatus.active,
      reason: 'salon actif',
    );

    await pair.a.sendText('Deux fois', contactId: contactB);
    final String id = pair.a.messages.first.id;
    final List<String> names = await pair.a.transferMessages(
      <String>[id],
      <String>['contact:$contactB', 'room:${room.id}'],
    );
    expect(names.length, 2);
    await waitUntil(
      () => pair.b.messages.where((ChatMessage item) => item.text == 'Deux fois').length >= 2,
      reason: 'deux transferts reçus',
    );
  });

  test('hors ligne, le transfert attend puis part au retour à portée', () async {
    final Pair pair = await Pair.create();
    final String contactB = pair.a.contacts.values.first.id;
    await pair.a.sendText('En attente', contactId: contactB);
    final String id = pair.a.messages.first.id;
    await pair.a.stopNearby();

    await pair.a.transferMessages(<String>[id], <String>['contact:$contactB']);
    expect(pair.a.transfers, hasLength(1));
    expect(pair.a.transfers.first['to'], 'contact:$contactB');

    await pair.a.startNearby();
    pair.tA.emit('connected', <String, dynamic>{});
    pair.tB.emit('connected', <String, dynamic>{});
    await waitUntil(
      () => pair.a.transfers.isEmpty &&
          pair.b.messages.any((ChatMessage item) => item.text == 'En attente'),
      reason: 'transfert renvoyé',
    );
  });

  test('sélection multiple : on ne supprime que ses propres messages', () async {
    final Pair pair = await Pair.create();
    final String contactB = pair.a.contacts.values.first.id;
    await pair.a.sendText('À moi', contactId: contactB);
    await waitUntil(() => pair.b.messages.isNotEmpty, reason: 'reçu');
    await pair.b.sendText('À toi', contactId: pair.b.contacts.values.first.id);
    await waitUntil(
      () => pair.a.messages.any((ChatMessage item) => !item.outgoing),
      reason: 'message reçu',
    );

    final String mine = pair.a.messages.firstWhere((ChatMessage item) => item.outgoing).id;
    final String theirs = pair.a.messages.firstWhere((ChatMessage item) => !item.outgoing).id;

    expect(await pair.a.deleteOwnMessages(<String>[theirs]), 0);
    expect(pair.a.messages.any((ChatMessage item) => item.id == theirs), isTrue);

    expect(await pair.a.deleteOwnMessages(<String>[mine, theirs]), 1);
    expect(pair.a.messages.any((ChatMessage item) => item.id == mine), isFalse);
    expect(pair.a.messages.any((ChatMessage item) => item.id == theirs), isTrue);
  });

  testWidgets('« Sélectionner » entre en mode sélection multiple', (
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
            'text': 'Premier message',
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
    await tester.longPress(find.text('Premier message'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Plus d\'actions'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sélectionner'));
    await tester.pumpAndSettle();
    expect(find.text('1 sélectionné(s)'), findsOneWidget);
    expect(find.byTooltip('Transférer'), findsWidgets);
  });
}
