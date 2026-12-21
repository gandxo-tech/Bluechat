// Captures réelles en mode clair, 390 px de large (entre 360 et 412).
//
// Lancer : flutter test --update-goldens test/captures_test.dart
// Sortie  : docs/captures/*.png

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:bluechat/data/models.dart';
import 'package:bluechat/nearby/mesh.dart';
import 'package:bluechat/nearby/nearby_transport.dart';
import 'package:bluechat/screens/chat_screen.dart';
import 'package:bluechat/screens/contacts_screen.dart';
import 'package:bluechat/screens/conversations_screen.dart';
import 'package:bluechat/screens/device_profile_screen.dart';
import 'package:bluechat/screens/room_screen.dart';
import 'package:bluechat/screens/settings_screen.dart';
import 'package:bluechat/state/app_state.dart';
import 'package:bluechat/theme/bc_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fakes.dart';

Map<String, dynamic> _snapshot() {
  final DateTime now = DateTime.now();
  final DateTime day = DateTime(now.year, now.month, now.day, 9, 12);
  int at(int minute) => day.add(Duration(minutes: minute)).millisecondsSinceEpoch;
  return <String, dynamic>{
    'v': 5,
    'profile': <String, dynamic>{'pseudo': 'Exaucé', 'bio': 'Développeur à Cotonou'},
    'visibility': 'visible',
    'termsAt': day.millisecondsSinceEpoch,
    'identity': <String, dynamic>{
      'seed': base64Encode(List<int>.generate(32, (int i) => i + 5)),
    },
    'contacts': <dynamic>[
      <String, dynamic>{
        'id': 'contact-1',
        'name': 'Awa',
        'pub': 'AAAA',
        'lastSeen': day.millisecondsSinceEpoch,
        'bio': 'Cotonou',
      },
      <String, dynamic>{
        'id': 'contact-2',
        'name': 'Kofi',
        'pub': 'BBBB',
        'lastSeen': day.millisecondsSinceEpoch,
        'bio': 'Porto-Novo',
      },
    ],
    'rooms': <dynamic>[
      <String, dynamic>{
        'id': 'room-1',
        'name': 'Atelier design',
        'owner': 'me',
        'members': <dynamic>['contact-1', 'contact-2'],
        'names': <String, dynamic>{'contact-1': 'Awa', 'contact-2': 'Kofi'},
        'status': 'active',
        'requests': <dynamic>[],
        'createdAt': day.millisecondsSinceEpoch,
      },
    ],
    'messages': <dynamic>[
      <String, dynamic>{
        'id': 'm1',
        'text': 'Salut Awa, tu es à portée ?',
        'at': at(0),
        'out': true,
        'state': 'read',
        'contact': 'contact-1',
        'safety': 'off',
      },
      <String, dynamic>{
        'id': 'm2',
        'text': 'Oui, je suis au marché. Le message est chiffré.',
        'at': at(2),
        'out': false,
        'state': 'received',
        'contact': 'contact-1',
        'safety': 'off',
      },
      <String, dynamic>{
        'id': 'm3',
        'text': 'Parfait. On reste sans internet.',
        'at': at(4),
        'out': true,
        'state': 'delivered',
        'contact': 'contact-1',
        'safety': 'off',
      },
      <String, dynamic>{
        'id': 'm4',
        'text': 'Je t’envoie le plan du salon.',
        'at': at(6),
        'out': false,
        'state': 'received',
        'contact': 'contact-2',
      },
      <String, dynamic>{
        'id': 'm5',
        'text': 'Bienvenue dans le salon. On travaille sur la version 1.18.',
        'at': at(8),
        'out': false,
        'state': 'received',
        'room': 'room-1',
        'safety': 'off',
      },
    ],
  };
}

Future<AppState> _state({bool connected = false}) async {
  final AppState state = AppState(
    MemoryStore()..snapshot = _snapshot(),
    transport: FakeTransport(),
  );
  await state.load();
  if (connected) {
    state.mesh.permissions = const NearbyPermissions(granted: true, bluetooth: true);
    state.mesh.endpoints['ep-awa'] = MeshEndpoint(id: 'ep-awa', name: 'Awa')
      ..contactId = 'contact-1'
      ..contactName = 'Awa'
      ..connected = true;
    state.mesh.endpoints['ep-kofi'] = MeshEndpoint(id: 'ep-kofi', name: 'Kofi');
    state.mesh.status = MeshStatus.connected;
  }
  return state;
}

Future<void> _capture(WidgetTester tester, String name, Widget home) async {
  // 390 px de large réels dans le fichier PNG.
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  Bc.apply(Brightness.light);
  await tester.pumpWidget(
    MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: Bc.theme(Brightness.light),
      home: home,
    ),
  );
  await tester.pumpAndSettle();
  await expectLater(
    find.byType(MaterialApp),
    matchesGoldenFile('../docs/captures/$name.png'),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          (MethodCall call) async => Directory.systemTemp.path,
        );
    for (final MapEntry<String, String> font in <String, String>{
      '400': 'assets/fonts/Inter-Regular.ttf',
      '500': 'assets/fonts/Inter-Medium.ttf',
      '600': 'assets/fonts/Inter-SemiBold.ttf',
      '700': 'assets/fonts/Inter-Bold.ttf',
    }.entries) {
      final FontLoader loader = FontLoader('Inter');
      loader.addFont(
        Future<ByteData>.value(
          ByteData.sublistView(File(font.value).readAsBytesSync()),
        ),
      );
      await loader.load();
    }
  });

  testWidgets('01 discussions', (WidgetTester tester) async {
    await _capture(tester, '01-discussions', ConversationsScreen(state: await _state()));
  });

  testWidgets('02 conversation', (WidgetTester tester) async {
    await _capture(
      tester,
      '02-conversation',
      ChatScreen(state: await _state(), contactId: 'contact-1'),
    );
  });

  testWidgets('03 a portee', (WidgetTester tester) async {
    await _capture(
      tester,
      '03-a-portee',
      ContactsScreen(state: await _state(connected: true)),
    );
  });

  testWidgets('04 salon', (WidgetTester tester) async {
    await _capture(
      tester,
      '04-salon',
      RoomScreen(state: await _state(), roomId: 'room-1'),
    );
  });

  testWidgets('05 reglages', (WidgetTester tester) async {
    await _capture(tester, '05-reglages', SettingsScreen(state: await _state()));
  });

  testWidgets('06 code telephone', (WidgetTester tester) async {
    await _capture(
      tester,
      '06-code-telephone',
      DeviceProfileScreen(state: await _state(), contactId: 'contact-1'),
    );
  });
}
