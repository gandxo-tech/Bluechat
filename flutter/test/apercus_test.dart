import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:bluechat/screens/chat_screen.dart';
import 'package:bluechat/screens/conversations_screen.dart';
import 'package:bluechat/screens/onboarding_screen.dart';
import 'package:bluechat/screens/room_screen.dart';
import 'package:bluechat/screens/search_screen.dart';
import 'package:bluechat/screens/settings_screen.dart';
import 'package:bluechat/state/app_state.dart';
import 'package:bluechat/theme/bc_theme.dart';
import 'package:bluechat/theme/bc_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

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
      },
      <String, dynamic>{
        'id': 'm2',
        'text': 'Oui, je suis au marché. Le Bluetooth passe bien.',
        'at': at(2),
        'out': false,
        'state': 'received',
        'contact': 'contact-1',
      },
      <String, dynamic>{
        'id': 'm3',
        'text': 'Parfait. On reste sans internet.',
        'at': at(4),
        'out': true,
        'state': 'sent',
        'contact': 'contact-1',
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
}) async {
  tester.view.physicalSize = const Size(1080, 2100);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  final ThemeData theme = Bc.theme(Brightness.light);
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
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          (MethodCall call) async => Directory.systemTemp.path,
        );
    final FontLoader loader = FontLoader('Roboto');
    loader.addFont(
      Future<ByteData>.value(
        ByteData.sublistView(
          File('test/fonts/Roboto.ttf').readAsBytesSync(),
        ),
      ),
    );
    await loader.load();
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

  testWidgets('03 salons', (WidgetTester tester) async {
    Bc.apply(Brightness.light);
    await _capture(
      tester,
      '03-salons',
      ConversationsScreen(state: await _state()),
      after: (WidgetTester tester) async {
        await tester.tap(
          find.descendant(
            of: find.byType(BcNavBar),
            matching: find.text('Salons'),
          ),
        );
      },
    );
  });

  testWidgets('04 salon', (WidgetTester tester) async {
    Bc.apply(Brightness.light);
    await _capture(
      tester,
      '04-salon',
      RoomScreen(state: await _state(), roomId: 'room-1'),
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
    );
  });

  testWidgets('06 reglages', (WidgetTester tester) async {
    Bc.apply(Brightness.light);
    await _capture(
      tester,
      '06-reglages',
      SettingsScreen(state: await _state()),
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
        await tester.tap(find.text('Modifier'));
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
        await tester.tap(find.text('Effacer pour tout le monde'));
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
