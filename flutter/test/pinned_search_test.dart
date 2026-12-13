import 'package:bluechat/data/models.dart';
import 'package:bluechat/screens/search_screen.dart';
import 'package:bluechat/state/app_state.dart';
import 'package:bluechat/theme/bc_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fakes.dart';

MemoryStore _seed() {
  final int now = DateTime.now().millisecondsSinceEpoch;
  return MemoryStore()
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
      'messages': <dynamic>[
        <String, dynamic>{
          'id': 'm1',
          'text': 'Le rendez-vous est demain',
          'at': now - 60000,
          'out': false,
          'state': 'read',
          'contact': 'c1',
          'kind': 'text',
        },
        <String, dynamic>{
          'id': 'm2',
          'text': 'Réunion atelier à 18 h',
          'at': now,
          'out': true,
          'state': 'sent',
          'room': 'r1',
          'kind': 'text',
        },
      ],
    };
}

Finder richContaining(String text) => find.byWidgetPredicate(
  (Widget widget) =>
      widget is RichText && widget.text.toPlainText().contains(text),
);

void main() {
  test('épingler, détacher et garder après réouverture', () async {
    final MemoryStore store = _seed();
    final AppState state = AppState(store, transport: FakeTransport());
    await state.load();

    await state.togglePinMessage('m1');
    await state.togglePinMessage('m2');
    expect(state.pinnedFor(contactId: 'c1').length, 1);
    expect(state.pinnedFor(roomId: 'r1').length, 1);

    final AppState reloaded = AppState(store, transport: FakeTransport());
    await reloaded.load();
    expect(reloaded.pinnedFor(contactId: 'c1').single.id, 'm1');
    expect(reloaded.pinnedFor(roomId: 'r1').single.id, 'm2');

    await reloaded.togglePinMessage('m1');
    expect(reloaded.pinnedFor(contactId: 'c1'), isEmpty);
  });

  test('un épinglé supprimé sort de la liste', () async {
    final MemoryStore store = _seed();
    final AppState state = AppState(store, transport: FakeTransport());
    await state.load();
    await state.togglePinMessage('m2');
    expect(state.pinnedFor(roomId: 'r1'), hasLength(1));

    await state.deleteForAll('m2');
    expect(state.pinnedFor(roomId: 'r1'), isEmpty);
  });

  test('« tout détacher » vide la conversation', () async {
    final MemoryStore store = _seed();
    final AppState state = AppState(store, transport: FakeTransport());
    await state.load();
    await state.togglePinMessage('m1');
    await state.togglePinMessage('m2');
    await state.unpinAll(contactId: 'c1');
    expect(state.pinnedFor(contactId: 'c1'), isEmpty);
    expect(state.pinnedFor(roomId: 'r1'), hasLength(1));
  });

  testWidgets('recherche : trouve le message, ignore un mot absent, filtre', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 2280);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    Bc.apply(Brightness.light);

    final AppState state = AppState(_seed(), transport: FakeTransport());
    await state.load();
    await tester.pumpWidget(
      MaterialApp(
        theme: Bc.theme(Brightness.light),
        home: SearchScreen(state: state),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Cherche un mot dans tes messages'), findsOneWidget);

    await tester.enterText(find.byType(TextField).first, 'rendez');
    await tester.pumpAndSettle();
    expect(find.text('Awa'), findsWidgets);
    expect(richContaining('demain'), findsWidgets);

    await tester.tap(find.text('Salons'));
    await tester.pumpAndSettle();
    expect(find.text('Rien trouvé pour “rendez”'), findsOneWidget);

    await tester.tap(find.text('Messages'));
    await tester.pumpAndSettle();
    expect(richContaining('demain'), findsWidgets);

    await tester.enterText(find.byType(TextField).first, 'atelier');
    await tester.pumpAndSettle();
    expect(find.text('Rien trouvé pour “atelier”'), findsOneWidget);

    await tester.tap(find.text('Salons'));
    await tester.pumpAndSettle();
    expect(find.text('Atelier'), findsWidgets);
    expect(richContaining('18 h'), findsWidgets);
  });

  testWidgets('aucun résultat : la requête est rappelée', (
    WidgetTester tester,
  ) async {
    final AppState state = AppState(_seed(), transport: FakeTransport());
    await state.load();
    await tester.pumpWidget(
      MaterialApp(home: SearchScreen(state: state)),
    );
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'zzz');
    await tester.pumpAndSettle();
    expect(find.text('Rien trouvé pour “zzz”'), findsOneWidget);
  });
}
