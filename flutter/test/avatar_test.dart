import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:bluechat/data/avatar.dart';
import 'package:bluechat/data/models.dart';
import 'package:bluechat/screens/conversations_screen.dart';
import 'package:bluechat/screens/room_screen.dart';
import 'package:bluechat/state/app_state.dart';
import 'package:bluechat/theme/bc_theme.dart';
import 'package:bluechat/widgets/bc_avatar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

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

/// Photo de test : 1400 x 900, avec un dégradé pour que la réduction se voie.
Uint8List _bigPhoto() {
  final img.Image picture = img.Image(width: 1400, height: 900);
  for (int y = 0; y < picture.height; y++) {
    for (int x = 0; x < picture.width; x++) {
      picture.setPixelRgb(x, y, x * 180 ~/ 1400, y * 200 ~/ 900, 120);
    }
  }
  return Uint8List.fromList(img.encodePng(picture));
}

String _writePhoto(String dir, String name, Uint8List bytes) {
  final File file = File('$dir/$name');
  file.writeAsBytesSync(bytes);
  return file.path;
}

/// Vrai si l'avatar dessine vraiment une image (et pas des initiales).
bool _drawsPhoto(WidgetTester tester, {String? path}) {
  final Iterable<BcAvatar> avatars = tester
      .widgetList<BcAvatar>(find.byType(BcAvatar))
      .where((BcAvatar item) => path == null || item.photoPath == path);
  if (avatars.isEmpty) return false;
  final Container box = tester.widget<Container>(
    find
        .descendant(
          of: find.byWidget(avatars.first),
          matching: find.byType(Container),
        )
        .first,
  );
  final BoxDecoration decoration = box.decoration! as BoxDecoration;
  return decoration.image != null;
}

void main() {
  test('la photo est réduite en carré 512 et reste sous 90 Ko', () {
    final Uint8List prepared = prepareAvatar(_bigPhoto());
    expect(prepared.length, lessThanOrEqualTo(avatarMaxBytes));
    final img.Image? decoded = img.decodeJpg(prepared);
    expect(decoded, isNotNull);
    expect(decoded!.width, avatarSide);
    expect(decoded.height, avatarSide);
  });

  testWidgets('une photo reçue s\'affiche dans la liste et dans un salon', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 2280);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    Bc.apply(Brightness.light);

    final Directory dir = Directory.systemTemp.createTempSync('bluechat-avatar');
    addTearDown(() => dir.deleteSync(recursive: true));
    final String photo = _writePhoto(dir.path, 'awa.jpg', prepareAvatar(_bigPhoto()));

    final MemoryStore store = MemoryStore()
      ..snapshot = <String, dynamic>{
        'v': 5,
        'profile': <String, dynamic>{'pseudo': 'Exaucé', 'bio': ''},
        'contacts': <dynamic>[
          <String, dynamic>{
            'id': 'c1',
            'name': 'Awa',
            'pub': 'AAAA',
            'lastSeen': DateTime.now().millisecondsSinceEpoch,
            'bio': 'Cotonou',
            'photo': photo,
            'photoFp': 'AAAA',
          },
        ],
        'rooms': <dynamic>[
          <String, dynamic>{
            'id': 'room-1',
            'name': 'Atelier design',
            'owner': 'me',
            'members': <dynamic>['c1'],
            'names': <String, dynamic>{'c1': 'Awa'},
            'status': 'active',
            'requests': <dynamic>[],
          },
        ],
        'messages': <dynamic>[
          <String, dynamic>{
            'id': 'm1',
            'text': 'Bonjour depuis le salon',
            'at': DateTime.now().millisecondsSinceEpoch,
            'out': false,
            'state': 'received',
            'room': 'room-1',
            'contact': 'c1',
            'kind': 'text',
          },
        ],
      };
    final AppState state = AppState(store, transport: FakeTransport());
    await state.load();
    expect(state.contactPhotoFor('c1'), photo);

    await tester.pumpWidget(
      MaterialApp(
        theme: Bc.theme(Brightness.light),
        home: ConversationsScreen(state: state),
      ),
    );
    await tester.pumpAndSettle();
    expect(_drawsPhoto(tester, path: photo), isTrue);

    await tester.pumpWidget(
      MaterialApp(
        theme: Bc.theme(Brightness.light),
        home: RoomScreen(state: state, roomId: 'room-1'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Bonjour depuis le salon'), findsOneWidget);
    expect(_drawsPhoto(tester, path: photo), isTrue);
  });

  testWidgets('sans photo, l\'avatar garde les initiales', (
    WidgetTester tester,
  ) async {
    Bc.apply(Brightness.light);
    await tester.pumpWidget(
      MaterialApp(
        theme: Bc.theme(Brightness.light),
        home: const Scaffold(body: BcAvatar(pseudo: 'Awa')),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('AW'), findsOneWidget);
    expect(_drawsPhoto(tester), isFalse);
  });

  test('une nouvelle photo remplace l\'ancienne, une seule version gardée', () async {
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

    final String contactId = b.contacts.values.first.id;
    final Uint8List bytes = prepareAvatar(_bigPhoto());
    final String first = await a.store.keepPhoto(bytes, 'jpg');
    await a.saveProfile(
      const Profile(pseudo: 'Exaucé', bio: '').copyWith(photoPath: first),
    );
    await waitUntil(
      () => b.contactPhotoFor(contactId) != null,
      reason: 'première photo reçue',
    );
    final String? received = b.contactPhotoFor(contactId);
    expect(received, isNotNull);
    expect(File(received!).existsSync(), isTrue);

    // Deuxième photo : elle remplace la première chez l'autre appareil.
    final String second = await a.store.keepPhoto(
      Uint8List.fromList(<int>[...bytes.sublist(0, bytes.length ~/ 2), 0]),
      'jpg',
    );
    await a.saveProfile(
      Profile(pseudo: 'Exaucé', bio: '', photoPath: second),
    );
    await waitUntil(
      () =>
          b.contactPhotoFor(contactId) != null &&
          File(b.contactPhotoFor(contactId)!).readAsBytesSync().length ==
              File(second).readAsBytesSync().length,
      reason: 'photo remplacée',
    );
    final String? replaced = b.contactPhotoFor(contactId);
    expect(replaced, isNotNull);
    expect(File(replaced!).existsSync(), isTrue);
    // Une seule version gardée : un seul fichier pour ce contact.
    final List<String> files = (b.store as MemoryStore).photoDir
        .listSync()
        .whereType<File>()
        .map((File item) => item.uri.pathSegments.last)
        .where((String name) => name.startsWith('contact-'))
        .toList();
    expect(files.length, 1);
  });

  test('une photo venue d\'une autre empreinte est ignorée', () async {
    final FakeTransport tA = FakeTransport(endpointId: 'ep-a')
      ..peerEndpointId = 'ep-b';
    final FakeTransport tB = FakeTransport(endpointId: 'ep-b')
      ..peerEndpointId = 'ep-a';
    tA.peer = tB;
    tB.peer = tA;
    final AppState b = AppState(MemoryStore(), transport: tB);
    await b.createProfile(pseudo: 'Awa', bio: '');
    await b.startNearby();
    tB.emit('connected', <String, dynamic>{});
    await Future<void>.delayed(const Duration(milliseconds: 100));

    final String pub = base64Encode(List<int>.generate(32, (int i) => i + 1));
    final String photo = base64Encode(prepareAvatar(_bigPhoto()));
    final String hello = jsonEncode(<String, dynamic>{
      'v': 1,
      'k': 'hello',
      'name': 'Faux profil',
      'pub': pub,
      'bio': '',
      'photo': photo,
      'fp': 'ZZZZ-ZZZZ',
      'reply': true,
    });
    tB.emit('payload', <String, dynamic>{
      'data': base64Encode(utf8.encode(hello)),
    });
    await waitUntil(
      () => b.contacts.values.any((NearbyContact c) => c.name == 'Faux profil'),
      reason: 'contact créé',
    );

    final NearbyContact fake = b.contacts.values.firstWhere(
      (NearbyContact c) => c.name == 'Faux profil',
    );
    expect(fake.photoPath, isNull);
  });
}
