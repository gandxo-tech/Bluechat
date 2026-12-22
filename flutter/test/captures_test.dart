// Captures réelles en mode clair, 390 px de large (entre 360 et 412).
//
// Lancer : flutter test --update-goldens test/captures_test.dart
// Sortie  : docs/captures/*.png
//
// Chaque capture suit une maquette validée (screens-clair.html).

import 'dart:convert';
import 'dart:io';

import 'package:bluechat/data/veille.dart';
import 'package:bluechat/nearby/mesh.dart';
import 'package:bluechat/nearby/nearby_transport.dart';
import 'package:bluechat/screens/blocked_contacts_screen.dart';
import 'package:bluechat/screens/chat_screen.dart';
import 'package:bluechat/screens/contacts_screen.dart';
import 'package:bluechat/screens/conversations_screen.dart';
import 'package:bluechat/screens/device_profile_screen.dart';
import 'package:bluechat/screens/diagnostics_screen.dart';
import 'package:bluechat/screens/onboarding_screen.dart';
import 'package:bluechat/screens/room_profile_screen.dart';
import 'package:bluechat/screens/security_settings_screen.dart';
import 'package:bluechat/screens/settings_screen.dart';
import 'package:bluechat/state/app_state.dart';
import 'package:bluechat/state/veille_controller.dart';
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
        'pub': base64Encode(List<int>.generate(32, (int i) => i + 1)),
        'lastSeen': day.millisecondsSinceEpoch,
        'bio': 'Cotonou',
      },
      <String, dynamic>{
        'id': 'contact-2',
        'name': 'Kossi',
        'pub': base64Encode(List<int>.generate(32, (int i) => i + 11)),
        'lastSeen': day.millisecondsSinceEpoch,
        'bio': 'Porto-Novo',
      },
      <String, dynamic>{
        'id': 'contact-3',
        'name': 'Bérénice',
        'pub': base64Encode(List<int>.generate(32, (int i) => i + 21)),
        'lastSeen': day.millisecondsSinceEpoch,
        'bio': 'Calavi',
      },
      <String, dynamic>{
        'id': 'contact-4',
        'name': 'Yao',
        'pub': base64Encode(List<int>.generate(32, (int i) => i + 31)),
        'lastSeen': day.millisecondsSinceEpoch,
        'bio': 'Lomé',
      },
    ],
    'rooms': <dynamic>[
      <String, dynamic>{
        'id': 'room-1',
        'name': 'Les amis',
        'photo': File('assets/entree/message-qui-voyage.png').absolute.path,
        'owner': 'me',
        'members': <dynamic>['contact-1', 'contact-2', 'contact-3', 'contact-4'],
        'names': <String, dynamic>{
          'contact-1': 'Awa',
          'contact-2': 'Kossi',
          'contact-3': 'Bérénice',
          'contact-4': 'Yao',
        },
        'status': 'active',
        'requests': <dynamic>[],
        'createdAt': day.millisecondsSinceEpoch,
      },
    ],
    'messages': <dynamic>[
      <String, dynamic>{
        'id': 'm1',
        'text': 'Salut ! Tu es à portée ?',
        'at': at(8),
        'out': false,
        'state': 'received',
        'contact': 'contact-1',
        'safety': 'off',
      },
      <String, dynamic>{
        'id': 'm2',
        'text': 'Oui, je suis au marché. Et toi ?',
        'at': at(9),
        'out': true,
        'state': 'read',
        'contact': 'contact-1',
        'safety': 'off',
      },
      <String, dynamic>{
        'id': 'm3',
        'text': 'Je suis à Calavi, je passe vers 11 h.',
        'at': at(10),
        'out': false,
        'state': 'received',
        'contact': 'contact-1',
        'safety': 'off',
      },
      <String, dynamic>{
        'id': 'm4',
        'text': 'Parfait, je t\'attends devant l\'entrée.',
        'at': at(11),
        'out': true,
        'state': 'read',
        'contact': 'contact-1',
        'safety': 'off',
      },
      <String, dynamic>{
        'id': 'm5',
        'text': 'Ça marche !',
        'at': at(12),
        'out': false,
        'state': 'unread',
        'contact': 'contact-1',
        'safety': 'off',
      },
      <String, dynamic>{
        'id': 'm6',
        'text': 'On se retrouve au marché.',
        'at': at(7),
        'out': false,
        'state': 'received',
        'room': 'room-1',
        'sender': 'contact-2',
        'senderName': 'Kossi',
        'safety': 'off',
      },
      <String, dynamic>{
        'id': 'm7',
        'text': 'Photo',
        'at': at(6),
        'out': false,
        'state': 'unread',
        'contact': 'contact-2',
        'safety': 'off',
      },
      <String, dynamic>{
        'id': 'm8',
        'text': 'Merci pour l\'info !',
        'at': at(5),
        'out': false,
        'state': 'read',
        'contact': 'contact-3',
        'safety': 'off',
      },
      <String, dynamic>{
        'id': 'm9',
        'text': 'À plus tard',
        'at': at(4),
        'out': true,
        'state': 'read',
        'contact': 'contact-4',
        'safety': 'off',
      },
    ],
  };
}

/// Veille allumée pour les captures : montre l'état réel d'un téléphone prêt.
class _RunningVeille implements VeillePlatform {
  @override
  Future<VeilleStatus> status() async => const VeilleStatus(
    level: VeilleLevel.normal,
    boot: true,
    running: true,
  );

  @override
  Future<void> configure({required String name, required String hello}) async {}

  @override
  Future<void> start(VeilleLevel level) async {}

  @override
  Future<void> stop() async {}

  @override
  Future<void> pauseUntil(DateTime until) async {}

  @override
  Future<void> resume() async {}

  @override
  Future<void> setBoot(bool enabled) async {}

  @override
  Future<List<Map<String, String>>> drainQueue() async =>
      <Map<String, String>>[];

  @override
  Future<bool> requestNotifications() async => true;

  @override
  Future<void> openNotificationSettings() async {}

  @override
  Future<void> openBatterySettings() async {}

  @override
  Future<void> openAutostartSettings() async {}

  @override
  Future<bool> takeOpenVeille() async => false;
}

Future<AppState> _state({bool connected = false, bool alerts = false}) async {
  final AppState state = AppState(
    MemoryStore()..snapshot = _snapshot(),
    transport: FakeTransport(),
    veilleController: VeilleController(platform: _RunningVeille()),
  );
  await state.load();
  state.mesh.advertisingName = 'Exaucé';
  if (connected) {
    state.mesh.permissions = const NearbyPermissions(granted: true, bluetooth: true);
    state.mesh.endpoints['ep-awa'] = MeshEndpoint(id: 'ep-awa', name: 'Awa')
      ..contactId = 'contact-1'
      ..contactName = 'Awa'
      ..connected = true;
    state.mesh.endpoints['ep-kossi'] = MeshEndpoint(id: 'ep-kossi', name: 'Kossi')
      ..contactId = 'contact-2'
      ..contactName = 'Kossi';
    state.mesh.status = MeshStatus.connected;
  }
  if (alerts) {
    state.veille.level = VeilleLevel.normal;
    state.mesh.permissions = const NearbyPermissions(granted: true, bluetooth: true);
    state.mesh.endpoints['ep-awa'] = MeshEndpoint(id: 'ep-awa', name: 'Awa')
      ..contactId = 'contact-1'
      ..contactName = 'Awa'
      ..connected = true;
    state.mesh.endpoints['ep-kossi'] = MeshEndpoint(id: 'ep-kossi', name: 'Kossi')
      ..contactId = 'contact-2'
      ..contactName = 'Kossi';
    state.mesh.status = MeshStatus.connected;
    state.mesh.events.addAll(<String>[
      '10:32:20  Message reçu de « Awa »',
      '10:32:04  Connexion établie avec « Awa »',
      '10:32:02  Appareil trouvé : « Kossi »',
    ]);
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
  final String roomPhoto =
      File('assets/entree/message-qui-voyage.png').absolute.path;
  if (File(roomPhoto).existsSync()) {
    await tester.runAsync(
      () => precacheImage(
        FileImage(File(roomPhoto)),
        tester.element(find.byType(MaterialApp)),
      ),
    );
    await tester.pumpAndSettle();
  }
  await expectLater(
    find.byType(MaterialApp),
    matchesGoldenFile('../docs/captures/$name.png'),
  );
}

Future<void> _precacheStickers(WidgetTester tester) async {
  await tester.runAsync(() async {
    for (final String id in <String>[
      'code',
      'cool',
      'abonne',
      'relax',
      'oui',
      'ok',
      'hein',
    ]) {
      await precacheImage(
        AssetImage('assets/stickers/renard/renard-$id.webp'),
        tester.element(find.byType(MaterialApp)),
      );
    }
  });
  await tester.pumpAndSettle();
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

  testWidgets('01 entree', (WidgetTester tester) async {
    await _capture(
      tester,
      '01-entree',
      OnboardingScreen(state: await _state(), onFinish: () {}),
    );
  });

  testWidgets('02 discussions', (WidgetTester tester) async {
    await _capture(tester, '02-discussions', ConversationsScreen(state: await _state()));
  });

  testWidgets('03 conversation', (WidgetTester tester) async {
    await _capture(
      tester,
      '03-conversation',
      ChatScreen(state: await _state(connected: true), contactId: 'contact-1'),
    );
  });

  testWidgets('04 autocollants', (WidgetTester tester) async {
    final String fox = File(
      'assets/stickers/renard/renard-relax.webp',
    ).absolute.path;
    final Map<String, dynamic> snapshot = _snapshot();
    final List<dynamic> messages = snapshot['messages'] as List<dynamic>;
    final DateTime now = DateTime.now();
    final DateTime day = DateTime(now.year, now.month, now.day, 9, 12);
    int at(int minute) => day.add(Duration(minutes: minute)).millisecondsSinceEpoch;
    snapshot['messages'] = <dynamic>[
      <String, dynamic>{
        'id': 's1',
        'text': 'Regarde ce renard.',
        'at': at(0),
        'out': true,
        'state': 'read',
        'contact': 'contact-1',
        'safety': 'off',
      },
      <String, dynamic>{
        'id': 's2',
        'kind': 'sticker',
        'file': fox,
        'name': 'autocollant.webp',
        'size': File(fox).lengthSync(),
        'at': at(1),
        'out': true,
        'state': 'read',
        'contact': 'contact-1',
        'safety': 'off',
      },
      <String, dynamic>{
        'id': 's3',
        'text': 'Haha il est drôle !',
        'at': at(2),
        'out': false,
        'state': 'received',
        'contact': 'contact-1',
        'safety': 'off',
      },
      ...messages.where((dynamic m) => (m as Map<String, dynamic>)['contact'] != 'contact-1' || (m['room'] == 'room-1')),
    ];
    final AppState state = AppState(
      MemoryStore()..snapshot = snapshot,
      transport: FakeTransport(),
    );
    await state.load();
    state.mesh.advertisingName = 'Exaucé';
    state.mesh.permissions = const NearbyPermissions(granted: true, bluetooth: true);
    state.mesh.endpoints['ep-awa'] = MeshEndpoint(id: 'ep-awa', name: 'Awa')
      ..contactId = 'contact-1'
      ..contactName = 'Awa'
      ..connected = true;
    state.mesh.status = MeshStatus.connected;
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    Bc.apply(Brightness.light);
    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: Bc.theme(Brightness.light),
        home: ChatScreen(state: state, contactId: 'contact-1'),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Plus d\'actions'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Autocollants'));
    await tester.pumpAndSettle();
    for (int i = 0; i < 10; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 60)),
      );
      await tester.pump();
    }
    await _precacheStickers(tester);
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('../docs/captures/04-autocollants.png'),
    );
  });

  testWidgets('05 appareil', (WidgetTester tester) async {
    await _capture(
      tester,
      '05-appareil',
      DeviceProfileScreen(state: await _state(), contactId: 'contact-1'),
    );
  });

  testWidgets('06 salon', (WidgetTester tester) async {
    await _capture(
      tester,
      '06-salon',
      RoomProfileScreen(state: await _state(), roomId: 'room-1'),
    );
  });

  testWidgets('07 reglages', (WidgetTester tester) async {
    await _capture(tester, '07-reglages', SettingsScreen(state: await _state()));
  });

  testWidgets('08 securite', (WidgetTester tester) async {
    await _capture(
      tester,
      '08-securite',
      SecuritySettingsScreen(state: await _state()),
    );
  });

  testWidgets('09 diagnostic', (WidgetTester tester) async {
    await _capture(
      tester,
      '09-diagnostic',
      DiagnosticsScreen(state: await _state(alerts: true)),
    );
  });

  testWidgets('10 contacts bloques', (WidgetTester tester) async {
    final AppState state = await _state();
    await state.setBlocked('contact-4', true);
    await _capture(tester, '10-contacts-bloques', BlockedContactsScreen(state: state));
  });

  testWidgets('11 contacts', (WidgetTester tester) async {
    await _capture(
      tester,
      '11-contacts',
      ContactsScreen(state: await _state(connected: true)),
    );
  });
}
