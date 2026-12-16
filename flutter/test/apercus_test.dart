import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:bluechat/data/app_info.dart';
import 'package:bluechat/screens/blocked_contacts_screen.dart';
import 'package:bluechat/screens/chat_screen.dart';
import 'package:bluechat/screens/device_profile_screen.dart';
import 'package:bluechat/screens/room_profile_screen.dart';
import 'package:bluechat/screens/conversations_screen.dart';
import 'package:bluechat/data/avatar.dart';
import 'package:bluechat/data/veille.dart';
import 'package:bluechat/screens/contacts_screen.dart';
import 'package:bluechat/screens/diagnostics_screen.dart';
import 'package:bluechat/screens/onboarding_screen.dart';
import 'package:bluechat/screens/room_screen.dart';
import 'package:bluechat/screens/search_screen.dart';
import 'package:bluechat/screens/security_settings_screen.dart';
import 'package:bluechat/screens/stickers_settings_screen.dart';
import 'package:bluechat/screens/settings_screen.dart';
import 'package:bluechat/nearby/mesh.dart';
import 'package:bluechat/nearby/nearby_transport.dart';
import 'package:bluechat/state/app_state.dart';
import 'package:bluechat/state/veille_controller.dart';
import 'package:bluechat/theme/bc_theme.dart';
import 'package:bluechat/theme/bc_widgets.dart';
import 'package:bluechat/widgets/bc_avatar.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

import 'support/fakes.dart';

/// Captures de rendu réelles, 1080 px de large, pour le dossier docs/apercus.
///
/// Lancer : flutter test --update-goldens test/apercus_test.dart

Map<String, dynamic> _snapshot() {
  // Date du jour : les libellés « Aujourd'hui » et les heures restent stables.
  final DateTime now = DateTime.now();
  final DateTime day = DateTime(now.year, now.month, now.day, 9, 12);
  int at(int minute) => day.add(Duration(minutes: minute)).millisecondsSinceEpoch;
  return <String, dynamic>{
    'v': 2,
    'profile': <String, dynamic>{
      'pseudo': 'Exaucé',
      'bio': 'Développeur à Cotonou',
    },
    'visibility': 'visible',
    'termsAt': day.millisecondsSinceEpoch,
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
        'names': <String, dynamic>{
          'contact-1': 'Awa',
          'contact-2': 'Kofi',
        },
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
        'text': 'Oui, je suis au marché. Le Bluetooth passe bien.',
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
        'state': 'sent',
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
        'text': 'Bienvenue dans le salon. On travaille sur la version 1.16.',
        'at': at(8),
        'out': false,
        'state': 'received',
        'room': 'room-1',
      },
    ],
  };
}

Future<AppState> _stateFrom(Map<String, dynamic> snapshot) async {
  final AppState state = AppState(
    MemoryStore()..snapshot = snapshot,
    transport: FakeTransport(),
  );
  await state.load();
  return state;
}

Future<AppState> _state() => _stateFrom(_snapshot());

/// Photo de profil de démonstration, écrite une fois pour les captures.
late String photoPath;

String _writeDemoPhoto() {
  final img.Image picture = img.Image(width: 900, height: 900);
  for (int y = 0; y < picture.height; y++) {
    for (int x = 0; x < picture.width; x++) {
      final int r = 27 + x * 150 ~/ 900;
      final int g = 77 + y * 120 ~/ 900;
      final int b = 228 - y * 90 ~/ 900;
      picture.setPixelRgb(x, y, r, g, b);
    }
  }
  final Directory dir = Directory.systemTemp.createTempSync('bluechat-apercu');
  final File file = File('${dir.path}/profil.jpg');
  file.writeAsBytesSync(
    prepareAvatar(img.encodePng(picture)),
  );
  return file.path;
}

/// Profil et contact avec une photo reçue.
Map<String, dynamic> _snapshotWithPhoto() {
  final Map<String, dynamic> snapshot = _snapshot();
  final Map<String, dynamic> profile = Map<String, dynamic>.from(
    snapshot['profile'] as Map<String, dynamic>,
  );
  profile['photo'] = photoPath;
  snapshot['profile'] = profile;
  final List<dynamic> contacts = snapshot['contacts'] as List<dynamic>;
  final Map<String, dynamic> awa = Map<String, dynamic>.from(
    contacts.first as Map<String, dynamic>,
  );
  awa['photo'] = photoPath;
  awa['photoFp'] = 'AAAA';
  contacts[0] = awa;
  final List<dynamic> messages = snapshot['messages'] as List<dynamic>;
  for (int i = 0; i < messages.length; i++) {
    final Map<String, dynamic> message = Map<String, dynamic>.from(
      messages[i] as Map<String, dynamic>,
    );
    if (message['room'] == 'room-1') message['contact'] = 'contact-1';
    messages[i] = message;
  }
  return snapshot;
}

/// Réponses avec citation : une en conversation, une dans le salon.
Map<String, dynamic> _snapshotWithQuotes() {
  final Map<String, dynamic> snapshot = _snapshotWithPhoto();
  final DateTime now = DateTime.now();
  final int at = DateTime(
    now.year,
    now.month,
    now.day,
    9,
    10,
  ).millisecondsSinceEpoch;
  final List<dynamic> messages = snapshot['messages'] as List<dynamic>;
  messages.add(<String, dynamic>{
    'id': 'm6',
    'text': 'Je prends le plan, merci.',
    'at': at,
    'out': true,
    'state': 'read',
    'contact': 'contact-1',
    'reply': 'm2',
    'replyText': 'Oui, je suis au marché. Le Bluetooth passe bien.',
    'replyName': 'Awa',
  });
  messages.add(<String, dynamic>{
    'id': 'm7',
    'text': 'On garde la version 1.16.',
    'at': at,
    'out': true,
    'state': 'sent',
    'room': 'room-1',
    'reply': 'm5',
    'replyText': 'Bienvenue dans le salon. On travaille sur la version 1.16.',
    'replyName': 'Awa',
  });
  return snapshot;
}

/// Le premier message porte deux réactions, une de chaque côté.
Map<String, dynamic> _snapshotWithReactions() {
  final Map<String, dynamic> snapshot = _snapshot();
  final List<dynamic> messages = snapshot['messages'] as List<dynamic>;
  final Map<String, dynamic> first = Map<String, dynamic>.from(
    messages.first as Map<String, dynamic>,
  );
  first['rx'] = <String, dynamic>{
    'me': 'coeur',
    'contact-1': 'coeur',
  };
  first['rxn'] = <String, dynamic>{'contact-1': 'Awa'};
  messages[0] = first;
  return snapshot;
}

/// Veille allumée pour la capture du réglage.
class _WatchOn implements VeillePlatform {
  const _WatchOn();

  @override
  Future<VeilleStatus> status() async => const VeilleStatus(
    level: VeilleLevel.normal,
    boot: true,
    running: true,
    battery: 68,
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

/// Aperçu de la notification Android d'un message reçu app fermée.
class _NoticePreview extends StatelessWidget {
  const _NoticePreview();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFE8EDF6),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 24, 20, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Text(
                    '09:26',
                    style: TextStyle(fontSize: 12, color: Bc.muted),
                  ),
                  const Spacer(),
                  Text(
                    'Bluechat',
                    style: TextStyle(fontSize: 12, color: Bc.muted),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
                decoration: BoxDecoration(
                  color: Bc.surface,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: Bc.line),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    BcAvatar(pseudo: 'Awa', photoPath: photoPath, size: 34),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Row(
                            children: <Widget>[
                              const Expanded(
                                child: Text(
                                  'Awa',
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                              Text(
                                'maintenant',
                                style: TextStyle(fontSize: 11, color: Bc.muted),
                              ),
                            ],
                          ),
                          const SizedBox(height: 3),
                          const Text(
                            'Oui, je suis au marché. Le Bluetooth passe bien.',
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 12.5, height: 1.35),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                  color: Bc.surface,
                  borderRadius: BorderRadius.circular(14),
                  border: Border(left: BorderSide(color: Bc.blue, width: 2)),
                ),
                child: Row(
                  children: <Widget>[
                    BcIcon(name: BcIconName.bluetooth, size: 15),
                    const SizedBox(width: 8),
                    Text(
                      'À portée : 1 appareil',
                      style: TextStyle(fontSize: 11.5, color: Bc.muted),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Lit les images du projet pendant la capture, comme sur le téléphone.
class _ProjectAssets extends CachingAssetBundle {
  /// Pas de manifeste de variantes : chaque image se charge par son chemin.
  @override
  Future<T> loadStructuredBinaryData<T>(
    String key,
    FutureOr<T> Function(ByteData data) load,
  ) async {
    if (key == 'AssetManifest.bin') {
      final ByteData data = const StandardMessageCodec()
          .encodeMessage(<String, Object>{})!;
      return load(data);
    }
    return super.loadStructuredBinaryData<T>(key, load);
  }

  @override
  Future<ByteData> load(String key) async {
    final File file = File(key);
    if (!file.existsSync()) {
      return ByteData.sublistView(
        base64Decode(
          'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8'
          'z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==',
        ),
      );
    }
    return ByteData.sublistView(file.readAsBytesSync());
  }
}

Future<void> _capture(
  WidgetTester tester,
  String name,
  Widget home, {
  Future<void> Function(WidgetTester tester)? after,
  double pixelRatio = 1,
  bool dark = false,
}) async {
  tester.view.physicalSize = const Size(1080, 2100);
  tester.view.devicePixelRatio = pixelRatio;
  addTearDown(tester.view.reset);

  Bc.apply(dark ? Brightness.dark : Brightness.light);
  final ThemeData theme = Bc.theme(dark ? Brightness.dark : Brightness.light);
  await tester.pumpWidget(
    DefaultAssetBundle(
      bundle: _ProjectAssets(),
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: theme,
        home: home,
      ),
    ),
  );
  await tester.pumpAndSettle();
  // La photo de profil se décode hors du test : on la charge avant la capture.
  try {
    await tester.runAsync(
      () => precacheImage(
        FileImage(File(photoPath)),
        tester.element(find.byType(MaterialApp)),
      ),
    );
    await tester.pumpAndSettle();
  } on Object {
    // Pas de photo dans cette capture : rien à faire.
  }
  if (after != null) {
    await after(tester);
    await tester.pumpAndSettle();
  }

  await expectLater(
    find.byType(MaterialApp),
    matchesGoldenFile('../docs/apercus/$name.png'),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    photoPath = _writeDemoPhoto();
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
    Bc.apply(Brightness.light);
    await _capture(
      tester,
      '01-discussions',
      ConversationsScreen(state: await _state()),
    );
  });

  testWidgets('02 conversation', (WidgetTester tester) async {
    Bc.apply(Brightness.light);
    await _capture(
      tester,
      '02-conversation',
      ChatScreen(state: await _state(), contactId: 'contact-1'),
    );
  });

  testWidgets('41 appareil', (WidgetTester tester) async {
    Bc.apply(Brightness.light);
    await _capture(
      tester,
      '41-appareil',
      DeviceProfileScreen(state: await _state(), contactId: 'contact-1'),
      pixelRatio: 3,
    );
  });

  testWidgets('42 salon fiche', (WidgetTester tester) async {
    Bc.apply(Brightness.light);
    await _capture(
      tester,
      '42-salon-fiche',
      RoomProfileScreen(state: await _state(), roomId: 'room-1'),
      pixelRatio: 3,
    );
  });

  testWidgets('03 salons', (WidgetTester tester) async {
    Bc.apply(Brightness.light);
    await _capture(
      tester,
      '03-salons',
      ConversationsScreen(state: await _state()),
      after: (WidgetTester tester) async {
        // Les salons s'ouvrent par la pastille de l'en-tête.
        await tester.tap(find.text('Salons').first);
        await tester.pumpAndSettle();
      },
    );
  });

  testWidgets('04 salon', (WidgetTester tester) async {
    Bc.apply(Brightness.light);
    await _capture(
      tester,
      '04-salon',
      RoomScreen(state: await _state(), roomId: 'room-1'),
      pixelRatio: 3,
    );
  });

  testWidgets('05 profil', (WidgetTester tester) async {
    Bc.apply(Brightness.light);
    await _capture(
      tester,
      '05-profil',
      ConversationsScreen(state: await _state()),
      after: (WidgetTester tester) async {
        await tester.tap(
          find.descendant(
            of: find.byType(BcNavBar),
            matching: find.text('Profil'),
          ),
        );
      },
      pixelRatio: 3,
    );
  });

  testWidgets('06 reglages', (WidgetTester tester) async {
    Bc.apply(Brightness.light);
    await _capture(
      tester,
      '06-reglages',
      SettingsScreen(state: await _state()),
      pixelRatio: 3,
    );
  });

  testWidgets('07 recherche', (WidgetTester tester) async {
    Bc.apply(Brightness.light);
    await _capture(
      tester,
      '07-recherche',
      SearchScreen(state: await _state()),
      after: (WidgetTester tester) async {
        await tester.enterText(find.byType(TextField).first, 'salon');
      },
    );
  });

  testWidgets('09 reactions', (WidgetTester tester) async {
    Bc.apply(Brightness.light);
    await _capture(
      tester,
      '09-reactions',
      ChatScreen(state: await _state(), contactId: 'contact-1'),
      after: (WidgetTester tester) async {
        await tester.longPress(find.text('Salut Awa, tu es à portée ?'));
      },
    );
  });

  testWidgets('10 reactions recues', (WidgetTester tester) async {
    Bc.apply(Brightness.light);
    await _capture(
      tester,
      '10-reactions-recues',
      ChatScreen(state: await _stateFrom(_snapshotWithReactions()), contactId: 'contact-1'),
    );
  });

  testWidgets('11 modifier', (WidgetTester tester) async {
    Bc.apply(Brightness.light);
    await _capture(
      tester,
      '11-modifier',
      ChatScreen(state: await _state(), contactId: 'contact-1'),
      after: (WidgetTester tester) async {
        await tester.longPress(find.text('Salut Awa, tu es à portée ?'));
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Modifier'));
      },
    );
  });

  testWidgets('12 efface pour tous', (WidgetTester tester) async {
    Bc.apply(Brightness.light);
    await _capture(
      tester,
      '12-efface-pour-tous',
      ChatScreen(state: await _state(), contactId: 'contact-1'),
      after: (WidgetTester tester) async {
        await tester.longPress(find.text('Salut Awa, tu es à portée ?'));
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Effacer pour tout le monde'));
      },
    );
  });

  testWidgets('13 avatar liste', (WidgetTester tester) async {
    Bc.apply(Brightness.light);
    await _capture(
      tester,
      '13-avatar-liste',
      ConversationsScreen(state: await _stateFrom(_snapshotWithPhoto())),
    );
  });

  testWidgets('14 avatar salon', (WidgetTester tester) async {
    Bc.apply(Brightness.light);
    await _capture(
      tester,
      '14-avatar-salon',
      RoomScreen(
        state: await _stateFrom(_snapshotWithPhoto()),
        roomId: 'room-1',
      ),
    );
  });

  testWidgets('15 avatar portee', (WidgetTester tester) async {
    Bc.apply(Brightness.light);
    final AppState state = await _stateFrom(_snapshotWithPhoto());
    // Appareil voisin déjà appairé : il montre la photo reçue.
    state.mesh.endpoints['ep-awa'] = MeshEndpoint(id: 'ep-awa', name: 'Awa')
      ..contactId = 'contact-1'
      ..contactName = 'Awa';
    state.mesh.endpoints['ep-kofi'] = MeshEndpoint(id: 'ep-kofi', name: 'Kofi');
    await _capture(tester, '15-avatar-portee', ContactsScreen(state: state));
  });

  testWidgets('16 repondre', (WidgetTester tester) async {
    Bc.apply(Brightness.light);
    await _capture(
      tester,
      '16-repondre',
      ChatScreen(
        state: await _stateFrom(_snapshotWithPhoto()),
        contactId: 'contact-1',
      ),
      after: (WidgetTester tester) async {
        await tester.longPress(
          find.text('Oui, je suis au marché. Le Bluetooth passe bien.').first,
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Répondre'));
        await tester.pumpAndSettle();
      },
    );
  });

  testWidgets('17 citation bulle', (WidgetTester tester) async {
    Bc.apply(Brightness.light);
    await _capture(
      tester,
      '17-citation-bulle',
      ChatScreen(
        state: await _stateFrom(_snapshotWithQuotes()),
        contactId: 'contact-1',
      ),
    );
  });

  testWidgets('18 citation salon', (WidgetTester tester) async {
    Bc.apply(Brightness.light);
    await _capture(
      tester,
      '18-citation-salon',
      RoomScreen(
        state: await _stateFrom(_snapshotWithQuotes()),
        roomId: 'room-1',
      ),
    );
  });

  testWidgets('19 recevoir ferme', (WidgetTester tester) async {
    Bc.apply(Brightness.light);
    final AppState state = AppState(
      MemoryStore()..snapshot = _snapshotWithPhoto(),
      transport: FakeTransport(),
      veilleController: VeilleController(platform: _WatchOn()),
    );
    await state.load();
    await _capture(
      tester,
      '19-recevoir-ferme',
      SettingsScreen(state: state),
      after: (WidgetTester tester) async {
        await tester.ensureVisible(find.text('Recevoir app fermée'));
        await tester.pumpAndSettle();
        // Remonte un peu : le titre de la section « Portée » reste visible.
        await tester.drag(find.byType(ListView).first, const Offset(0, 90));
        await tester.pumpAndSettle();
      },
    );
  });

  testWidgets('20 notification', (WidgetTester tester) async {
    Bc.apply(Brightness.light);
    await _capture(
      tester,
      '20-notification',
      const _NoticePreview(),
    );
  });

  testWidgets('21 version', (WidgetTester tester) async {
    Bc.apply(Brightness.light);
    await _capture(
      tester,
      '21-version',
      SettingsScreen(state: await _state()),
      after: (WidgetTester tester) async {
        await tester.scrollUntilVisible(
          find.text(appVersionLine),
          500,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.drag(
          find.byType(ListView).first,
          const Offset(0, -80),
        );
        await tester.pumpAndSettle();
      },
    );
  });

  Future<AppState> diagnosticState() async {
    final Map<String, dynamic> snapshot = _snapshotWithPhoto();
    // Clé fixe : le code du téléphone reste le même à chaque capture.
    snapshot['identity'] = <String, dynamic>{
      'seed': base64Encode(List<int>.generate(32, (int i) => i + 5)),
    };
    final AppState state = AppState(
      MemoryStore()..snapshot = snapshot,
      transport: FakeTransport(),
      veilleController: VeilleController(platform: _WatchOn()),
    );
    await state.load();
    state.mesh.permissions = const NearbyPermissions(
      granted: true,
      bluetooth: true,
    );
    state.mesh.endpoints['ep-awa'] = MeshEndpoint(id: 'ep-awa', name: 'Awa')
      ..contactId = 'contact-1'
      ..contactName = 'Awa'
      ..connected = true;
    state.mesh.endpoints['ep-kofi'] = MeshEndpoint(id: 'ep-kofi', name: 'Kofi')
      ..contactId = 'contact-2'
      ..contactName = 'Kofi';
    state.mesh.events.addAll(<String>[
      '10:32:20  Message reçu de « Awa »',
      '10:32:04  Connexion établie avec « Awa »',
      '10:32:02  Appareil trouvé : « Kofi »',
      '10:32:02  Appareil trouvé : « Awa »',
      '10:31:58  Recherche lancée',
    ]);
    return state;
  }

  testWidgets('22 diagnostic', (WidgetTester tester) async {
    Bc.apply(Brightness.light);
    await _capture(
      tester,
      '22-diagnostic',
      DiagnosticsScreen(state: await diagnosticState()),
      pixelRatio: 3,
    );
  });

  testWidgets('23 diagnostic rapport', (WidgetTester tester) async {
    Bc.apply(Brightness.light);
    await _capture(
      tester,
      '23-diagnostic-rapport',
      DiagnosticsScreen(state: await diagnosticState()),
      after: (WidgetTester tester) async {
        await tester.tap(find.text('Awa').first);
        await tester.pumpAndSettle();
      },
      pixelRatio: 3,
    );
  });

  testWidgets('24 clavier renard', (WidgetTester tester) async {
    Bc.apply(Brightness.light);
    await _capture(
      tester,
      '24-clavier-renard',
      ChatScreen(state: await _state(), contactId: 'contact-1'),
      after: (WidgetTester tester) async {
        await tester.tap(find.byTooltip('Plus d\'actions'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Autocollants'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Renard Gandxo').first);
        await tester.pumpAndSettle();
        // Les images du paquet se chargent avant la capture.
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
      },
      // Un vrai téléphone : 360 points de large, 1080 pixels à la capture.
      pixelRatio: 3,
    );
  });

  testWidgets('25 renard bulle', (WidgetTester tester) async {
    Bc.apply(Brightness.light);
    final String fox = File(
      'assets/stickers/renard/renard-ok.webp',
    ).absolute.path;
    final Map<String, dynamic> snapshot = _snapshot();
    final List<dynamic> messages = snapshot['messages'] as List<dynamic>;
    final int at = (messages[2] as Map<String, dynamic>)['at'] as int;
    messages.insertAll(3, <dynamic>[
      <String, dynamic>{
        'id': 'm8',
        'text': 'Voilà le renard.',
        'at': at + 60000,
        'out': false,
        'state': 'received',
        'contact': 'contact-1',
      },
      <String, dynamic>{
        'id': 'm9',
        'kind': 'sticker',
        'file': fox,
        'name': 'autocollant.webp',
        'size': File(fox).lengthSync(),
        'at': at + 120000,
        'out': true,
        'state': 'read',
        'contact': 'contact-1',
      },
    ]);
    await _capture(
      tester,
      '25-renard-bulle',
      ChatScreen(state: await _stateFrom(snapshot), contactId: 'contact-1'),
      after: (WidgetTester tester) async {
        // Le WebP se décode hors du temps simulé, puis se pose dans la bulle.
        for (int i = 0; i < 10; i++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 60)),
          );
          await tester.pump();
        }
      },
      pixelRatio: 3,
    );
  });

  testWidgets('26 discussions design', (WidgetTester tester) async {
    Bc.apply(Brightness.light);
    await _capture(
      tester,
      '26-design-discussions',
      ConversationsScreen(state: await _state()),
      pixelRatio: 3,
    );
  });

  testWidgets('27 conversation design', (WidgetTester tester) async {
    Bc.apply(Brightness.light);
    await _capture(
      tester,
      '27-design-conversation',
      ChatScreen(state: await _state(), contactId: 'contact-1'),
      pixelRatio: 3,
    );
  });

  testWidgets('28 reglages sombre design', (WidgetTester tester) async {
    Bc.apply(Brightness.dark);
    await _capture(
      tester,
      '28-design-reglages-sombre',
      SettingsScreen(state: await _state()),
      pixelRatio: 3,
      dark: true,
    );
  });

  testWidgets('29 entree design', (WidgetTester tester) async {
    Bc.apply(Brightness.light);
    await _capture(
      tester,
      '29-design-entree',
      OnboardingScreen(state: await _state(), onFinish: () {}),
      pixelRatio: 3,
      after: (WidgetTester tester) async {
        await tester.runAsync(
          () => precacheImage(
            const AssetImage('assets/entree/message-qui-voyage.png'),
            tester.element(find.byType(PageView)),
          ),
        );
        await tester.pumpAndSettle();
      },
    );
  });

  testWidgets('30 securite design', (WidgetTester tester) async {
    Bc.apply(Brightness.light);
    await _capture(
      tester,
      '30-design-securite',
      SecuritySettingsScreen(state: await _state()),
      pixelRatio: 3,
    );
  });

  testWidgets('31 paquets design', (WidgetTester tester) async {
    Bc.apply(Brightness.light);
    final AppState state = await _state();
    await state.stickers.load();
    await _capture(
      tester,
      '31-design-paquets',
      StickersSettingsScreen(state: state),
      pixelRatio: 3,
      after: (WidgetTester tester) async {
        await tester.runAsync(() async {
          for (final String path in <String>[
            'assets/stickers/renard/renard-ok.webp',
            'assets/stickers/bonjour.webp',
          ]) {
            await precacheImage(
              AssetImage(path),
              tester.element(find.byType(MaterialApp)),
            );
          }
        });
        await tester.pumpAndSettle();
      },
    );
  });

  testWidgets('32 telegram discussions', (WidgetTester tester) async {
    Bc.apply(Brightness.light);
    await _capture(
      tester,
      '32-telegram-discussions',
      ConversationsScreen(state: await _state()),
      pixelRatio: 3,
    );
  });

  testWidgets('33 telegram conversation', (WidgetTester tester) async {
    Bc.apply(Brightness.light);
    await _capture(
      tester,
      '33-telegram-conversation',
      ChatScreen(state: await _state(), contactId: 'contact-1'),
      pixelRatio: 3,
    );
  });

  testWidgets('34 telegram menus', (WidgetTester tester) async {
    Bc.apply(Brightness.light);
    await _capture(
      tester,
      '34-telegram-menus',
      ChatScreen(state: await _state(), contactId: 'contact-1'),
      pixelRatio: 3,
      after: (WidgetTester tester) async {
        await tester.longPress(find.text('Salut Awa, tu es à portée ?'));
        await tester.pumpAndSettle();
      },
    );
  });

  testWidgets('35 etats vides', (WidgetTester tester) async {
    Bc.apply(Brightness.light);
    final AppState empty = AppState(MemoryStore(), transport: FakeTransport());
    await empty.load();
    await _capture(
      tester,
      '35-etats-vides',
      ConversationsScreen(state: empty),
      pixelRatio: 3,
    );
  });

  testWidgets('36 recherche vide', (WidgetTester tester) async {
    Bc.apply(Brightness.light);
    await _capture(
      tester,
      '36-recherche-vide',
      SearchScreen(state: await _state()),
      pixelRatio: 3,
      after: (WidgetTester tester) async {
        await tester.enterText(find.byType(TextField), 'zzz');
        await tester.pumpAndSettle();
      },
    );
  });

  testWidgets('37 erreurs', (WidgetTester tester) async {
    Bc.apply(Brightness.light);
    final AppState state = AppState(MemoryStore(), transport: FakeTransport());
    await state.load();
    await _capture(
      tester,
      '37-erreurs',
      ContactsScreen(state: state),
      pixelRatio: 3,
      after: (WidgetTester tester) async {
        state.mesh.status = MeshStatus.bluetoothOff;
        state.mesh.notifyListeners();
        await tester.pump();
      },
    );
  });

  testWidgets('38 contacts bloques', (WidgetTester tester) async {
    Bc.apply(Brightness.light);
    final AppState state = await _state();
    await state.setBlocked(state.contacts.keys.first, true);
    await _capture(
      tester,
      '38-contacts-bloques',
      BlockedContactsScreen(state: state),
      pixelRatio: 3,
    );
  });

  testWidgets('39 menu discussion', (WidgetTester tester) async {
    Bc.apply(Brightness.light);
    await _capture(
      tester,
      '39-menu-discussion',
      ConversationsScreen(state: await _state()),
      pixelRatio: 3,
      after: (WidgetTester tester) async {
        await tester.longPress(find.text('Awa').first);
        await tester.pumpAndSettle();
      },
    );
  });

  testWidgets('40 reglages finitions', (WidgetTester tester) async {
    Bc.apply(Brightness.light);
    await _capture(
      tester,
      '40-reglages-finitions',
      SettingsScreen(state: await _state()),
      pixelRatio: 3,
      after: (WidgetTester tester) async {
        await tester.scrollUntilVisible(find.text('Vibrer'), 150);
        await tester.pumpAndSettle();
      },
    );
  });

  testWidgets('08 entree', (WidgetTester tester) async {



    Bc.apply(Brightness.light);
    await _capture(
      tester,
      '08-entree',
      OnboardingScreen(state: await _state(), onFinish: () {}),
      after: (WidgetTester tester) async {
        await tester.runAsync(
          () => precacheImage(
            const AssetImage('assets/entree/message-qui-voyage.png'),
            tester.element(find.byType(PageView)),
          ),
        );
      },
    );
  });
}
