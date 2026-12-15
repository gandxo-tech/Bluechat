import 'package:bluechat/nearby/mesh.dart';
import 'package:bluechat/screens/chat_screen.dart';
import 'package:bluechat/screens/contacts_screen.dart';
import 'package:bluechat/screens/conversations_screen.dart';
import 'package:bluechat/screens/search_screen.dart';
import 'package:bluechat/screens/rooms_screen.dart';
import 'package:bluechat/state/app_state.dart';
import 'package:bluechat/theme/bc_theme.dart';
import 'package:bluechat/theme/bc_widgets.dart';
import 'package:bluechat/widgets/bc_states.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fakes.dart';

Future<AppState> _fresh([Map<String, dynamic>? snapshot]) async {
  final AppState state = AppState(
    MemoryStore()..snapshot = snapshot,
    transport: FakeTransport(),
  );
  await state.load();
  return state;
}

Map<String, dynamic> _oneThread({int messages = 1}) => <String, dynamic>{
  'v': 5,
  'profile': <String, dynamic>{'pseudo': 'Exaucé', 'bio': ''},
  'contacts': <dynamic>[
    <String, dynamic>{
      'id': 'c1',
      'name': 'Awa',
      'pub': 'AAAA',
      'lastSeen': DateTime.now().millisecondsSinceEpoch,
      'bio': '',
    },
  ],
  'messages': <dynamic>[
    for (int i = 0; i < messages; i++)
      <String, dynamic>{
        'id': 'm$i',
        'text': 'Message $i',
        'at': DateTime.now().millisecondsSinceEpoch - (messages - i) * 60000,
        'out': false,
        'state': 'received',
        'contact': 'c1',
        'kind': 'text',
      },
  ],
};

Widget _app(Widget home, {bool reduceMotion = false}) {
  Bc.apply(Brightness.light);
  return MaterialApp(
    theme: Bc.theme(Brightness.light),
    home: MediaQuery(
      data: MediaQueryData(disableAnimations: reduceMotion),
      child: home,
    ),
  );
}

void main() {
  testWidgets('état vide : dessin, phrase, bouton qui agit', (
    WidgetTester tester,
  ) async {
    int taps = 0;
    await tester.pumpWidget(
      _app(
        Scaffold(
          body: BcEmptyState(
            icon: BcIconName.send,
            title: 'Aucune discussion',
            message: 'Approche un téléphone.',
            actionLabel: 'Voir à portée',
            onAction: () => taps++,
          ),
        ),
      ),
    );
    expect(find.text('Aucune discussion'), findsOneWidget);
    expect(find.text('Approche un téléphone.'), findsOneWidget);
    await tester.tap(find.text('Voir à portée'));
    expect(taps, 1);
  });

  testWidgets('aucune discussion, aucun salon', (WidgetTester tester) async {
    final AppState state = await _fresh();
    await tester.pumpWidget(_app(ConversationsScreen(state: state)));
    await tester.pumpAndSettle();
    expect(find.text('Aucune discussion'), findsOneWidget);
    expect(find.text('Voir à portée'), findsOneWidget);

    await tester.pumpWidget(_app(RoomsScreen(state: state)));
    await tester.pumpAndSettle();
    expect(find.text('Aucun salon'), findsOneWidget);
    expect(find.text('Créer un salon'), findsOneWidget);
  });

  testWidgets('personne à portée : état vide et bandeau Bluetooth éteint', (
    WidgetTester tester,
  ) async {
    final AppState state = await _fresh();
    await tester.pumpWidget(_app(ContactsScreen(state: state)));
    await tester.pumpAndSettle();
    expect(find.text('Personne à portée'), findsOneWidget);
    expect(find.text('Relancer la recherche'), findsOneWidget);

    state.mesh.status = MeshStatus.bluetoothOff;
    state.mesh.notifyListeners();
    await tester.pumpAndSettle();
    expect(find.text('Allumer le Bluetooth'), findsOneWidget);
    // La croix ferme le bandeau, sans boîte de dialogue.
    await tester.tap(find.byTooltip('Fermer le bandeau'));
    await tester.pumpAndSettle();
    expect(find.text('Allumer le Bluetooth'), findsNothing);
  });

  testWidgets('bandeau : permission manquante et échec à réessayer', (
    WidgetTester tester,
  ) async {
    final MeshController mesh = MeshController(FakeTransport());
    await tester.pumpWidget(_app(Scaffold(body: BcMeshBanner(mesh: mesh))));

    mesh.status = MeshStatus.permissionDenied;
    mesh.notifyListeners();
    await tester.pump();
    expect(find.text('Ouvrir les réglages'), findsOneWidget);

    mesh.status = MeshStatus.error;
    mesh.notifyListeners();
    await tester.pump();
    expect(find.text('Réessayer'), findsOneWidget);
    expect(find.byType(AlertDialog), findsNothing);
  });

  testWidgets('recherche vide : phrase avec le mot et bouton effacer', (
    WidgetTester tester,
  ) async {
    final AppState state = await _fresh(_oneThread());
    await tester.pumpWidget(_app(SearchScreen(state: state)));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'zzz');
    await tester.pumpAndSettle();
    expect(find.text('Aucun résultat pour « zzz »'), findsOneWidget);
    expect(find.text('Effacer la recherche'), findsOneWidget);
    await tester.tap(find.text('Effacer la recherche'));
    await tester.pumpAndSettle();
    expect(find.text('Aucun résultat pour « zzz »'), findsNothing);
  });

  testWidgets('aucun message : état vide dans la conversation', (
    WidgetTester tester,
  ) async {
    final AppState state = await _fresh();
    await tester.pumpWidget(
      _app(ChatScreen(state: state, contactId: 'c1')),
    );
    await tester.pumpAndSettle();
    expect(find.text('Aucun message'), findsOneWidget);
    expect(find.text('Voir le contact'), findsOneWidget);
  });

  testWidgets('conversation : ligne « pas à portée » qui part au retour', (
    WidgetTester tester,
  ) async {
    final AppState state = await _fresh(_oneThread());
    await tester.pumpWidget(_app(ChatScreen(state: state, contactId: 'c1')));
    await tester.pumpAndSettle();
    expect(find.text(BcOfflineLine.text), findsOneWidget);

    state.mesh.endpoints['ep-1'] = MeshEndpoint(id: 'ep-1', name: 'Awa')
      ..connected = true
      ..contactId = 'c1';
    state.mesh.notifyListeners();
    await tester.pump();
    expect(find.text(BcOfflineLine.text), findsNothing);
  });

  testWidgets('chargement : barre fine, puis « La recherche continue » après 3 s', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      _app(const Scaffold(body: BcProgressLine(active: true))),
    );
    await tester.pump();
    expect(find.byType(LinearProgressIndicator), findsOneWidget);
    expect(find.text('La recherche continue'), findsNothing);
    await tester.pump(const Duration(seconds: 3));
    expect(find.text('La recherche continue'), findsOneWidget);
    expect(find.byType(AlertDialog), findsNothing);
  });

  testWidgets('animations : 120 à 180 ms, et zéro si le téléphone les coupe', (
    WidgetTester tester,
  ) async {
    late Duration normal;
    late Duration reduced;
    await tester.pumpWidget(
      _app(
        Builder(
          builder: (BuildContext context) {
            normal = BcMotion.of(context);
            return const SizedBox();
          },
        ),
      ),
    );
    expect(normal.inMilliseconds, inInclusiveRange(120, 180));
    await tester.pumpWidget(
      _app(
        Builder(
          builder: (BuildContext context) {
            reduced = BcMotion.of(context, BcMotion.normal);
            return const SizedBox();
          },
        ),
        reduceMotion: true,
      ),
    );
    expect(reduced, Duration.zero);
  });

  testWidgets('fluidité : 50 discussions et 500 messages', (
    WidgetTester tester,
  ) async {
    final Map<String, dynamic> big = <String, dynamic>{
      'v': 5,
      'profile': <String, dynamic>{'pseudo': 'Exaucé', 'bio': ''},
      'contacts': <dynamic>[
        for (int c = 0; c < 50; c++)
          <String, dynamic>{
            'id': 'c$c',
            'name': 'Contact $c',
            'pub': 'AAAA',
            'lastSeen': DateTime.now().millisecondsSinceEpoch,
            'bio': '',
          },
      ],
      'messages': <dynamic>[
        for (int i = 0; i < 500; i++)
          <String, dynamic>{
            'id': 'm$i',
            'text': 'Message $i dans la discussion',
            'at': DateTime.now().millisecondsSinceEpoch - (500 - i) * 1000,
            'out': i.isEven,
            'state': 'read',
            'contact': 'c${i % 50}',
            'kind': 'text',
          },
      ],
    };
    final AppState state = await _fresh(big);
    expect(state.conversations.length, 50);

    final Stopwatch watch = Stopwatch()..start();
    await tester.pumpWidget(_app(ConversationsScreen(state: state)));
    await tester.pumpAndSettle();
    watch.stop();
    // ignore: avoid_print
    print('PERF liste 50 discussions / 500 messages : ${watch.elapsedMilliseconds} ms');
    expect(find.textContaining('Contact '), findsWidgets);
    expect(watch.elapsedMilliseconds, lessThan(5000));
  });
}
