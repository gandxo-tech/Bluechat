import 'package:bluechat/data/models.dart';
import 'package:bluechat/screens/room_screen.dart';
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
  Pair(this.a, this.b, this.contactOnB, this.contactOnA);

  final AppState a;
  final AppState b;
  final String contactOnB;
  final String contactOnA;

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
    return Pair(a, b, a.contacts.values.first.id, b.contacts.values.first.id);
  }

  Future<Room> activeRoom() async {
    final Room room = await a.createRoom('Atelier', <String>[contactOnB]);
    await waitUntil(
      () => b.rooms.isNotEmpty,
      reason: 'invitation reçue',
    );
    await b.requestJoin(room.id);
    await waitUntil(
      () => a.roomById(room.id)!.requests.isNotEmpty,
      reason: 'demande reçue',
    );
    await a.acceptJoin(room.id, a.roomById(room.id)!.requests.first.contactId);
    await waitUntil(
      () => b.roomById(room.id)?.status == RoomStatus.active,
      reason: 'salon actif',
    );
    return room;
  }
}

void main() {
  test('le créateur retire un membre, des deux côtés', () async {
    final Pair pair = await Pair.create();
    final Room room = await pair.activeRoom();
    await pair.a.removeRoomMember(room.id, pair.contactOnB);

    final Room ownerRoom = pair.a.roomById(room.id)!;
    expect(ownerRoom.members, isEmpty);
    expect(ownerRoom.memberNames.containsKey(pair.contactOnB), isFalse);

    await waitUntil(
      () => pair.b.roomById(room.id)?.status == RoomStatus.removed,
      reason: 'retrait reçu',
    );
    expect(pair.b.activeRooms.map((Room item) => item.id), isNot(contains(room.id)));

    // Le membre retiré ne peut plus envoyer dans le salon.
    final int before = pair.b.messages.length;
    await pair.b.sendText('Encore là ?', roomId: room.id);
    expect(pair.b.messages.length, before);
  });

  test('un simple membre ne peut pas retirer quelqu\'un', () async {
    final Pair pair = await Pair.create();
    final Room room = await pair.activeRoom();
    await pair.b.removeRoomMember(room.id, pair.contactOnA);
    expect(pair.b.roomById(room.id)!.status, RoomStatus.active);
    expect(pair.a.roomById(room.id)!.members, contains(pair.contactOnB));
  });

  test('le journal local note qui a retiré qui, sans contenu', () async {
    final Pair pair = await Pair.create();
    final Room room = await pair.activeRoom();
    await pair.a.removeRoomMember(room.id, pair.contactOnB);
    final Map<String, dynamic> entry = pair.a.roomLog.first;
    expect(entry['action'], 'retrait');
    expect(entry['roomName'], 'Atelier');
    expect(entry['actor'], 'Exaucé');
    expect(entry['target'], 'Awa');
    expect(entry['at'], isA<int>());
    expect(entry.keys.any((String key) => key.contains('text')), isFalse);
  });

  test('le retrait marche sans contact à portée', () async {
    final AppState owner = AppState(MemoryStore(), transport: FakeTransport());
    await owner.createProfile(pseudo: 'Exaucé', bio: '');
    final Room room = await owner.createRoom('Atelier', <String>['absent']);
    await owner.removeRoomMember(room.id, 'absent');
    expect(owner.roomById(room.id)!.members, isEmpty);
    expect(owner.roomLog.first['target'], 'Appareil');
  });

  testWidgets('le créateur voit « Retirer » et une confirmation nommée', (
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
        'rooms': <dynamic>[
          <String, dynamic>{
            'id': 'r1',
            'name': 'Atelier',
            'owner': 'me',
            'members': <String>['c1'],
            'names': <String, String>{'c1': 'Awa'},
            'status': 'active',
          },
        ],
        'messages': <dynamic>[],
      };
    final AppState state = AppState(store, transport: FakeTransport());
    await state.load();

    await tester.pumpWidget(
      MaterialApp(
        theme: Bc.theme(Brightness.light),
        home: RoomScreen(state: state, roomId: 'r1'),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Retirer'), findsOneWidget);
    await tester.tap(find.text('Retirer'));
    await tester.pumpAndSettle();
    expect(find.text('Retirer Awa du salon ?'), findsOneWidget);

    await tester.tap(find.text('Retirer').last);
    await tester.pumpAndSettle();
    expect(state.roomById('r1')!.members, isEmpty);
  });

  testWidgets('un simple membre ne voit pas « Retirer »', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 2280);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    Bc.apply(Brightness.light);

    final MemoryStore store = MemoryStore()
      ..snapshot = <String, dynamic>{
        'v': 5,
        'profile': <String, dynamic>{'pseudo': 'Awa', 'bio': ''},
        'contacts': <dynamic>[
          <String, dynamic>{
            'id': 'c1',
            'name': 'Exaucé',
            'pub': 'AAAA',
            'lastSeen': 0,
            'bio': '',
          },
        ],
        'rooms': <dynamic>[
          <String, dynamic>{
            'id': 'r1',
            'name': 'Atelier',
            'owner': 'c1',
            'members': <String>['c2'],
            'names': <String, String>{'c2': 'Awa'},
            'status': 'active',
          },
        ],
        'messages': <dynamic>[],
      };
    final AppState state = AppState(store, transport: FakeTransport());
    await state.load();

    await tester.pumpWidget(
      MaterialApp(
        theme: Bc.theme(Brightness.light),
        home: RoomScreen(state: state, roomId: 'r1'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Retirer'), findsNothing);
  });
}
