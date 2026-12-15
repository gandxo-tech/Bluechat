import 'package:bluechat/screens/chat_screen.dart';
import 'package:bluechat/screens/conversations_screen.dart';
import 'package:bluechat/screens/onboarding_screen.dart';
import 'package:bluechat/state/app_state.dart';
import 'package:bluechat/theme/bc_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fakes.dart';

Map<String, dynamic> _snapshotWithContact() => <String, dynamic>{
  'v': 2,
  'profile': <String, dynamic>{'pseudo': 'Exaucé', 'bio': 'Je code'},
  'visibility': 'visible',
  'messages': <dynamic>[],
  'contacts': <dynamic>[
    <String, dynamic>{
      'id': 'contact-1',
      'name': 'Awa',
      'pub': 'AAAA',
      'lastSeen': DateTime(2026, 12, 11).millisecondsSinceEpoch,
      'bio': 'Cotonou',
    },
  ],
};

void main() {
  testWidgets('entree : sept ecrans, accord obligatoire puis profil', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 2280);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    Bc.apply(Brightness.dark);

    final AppState state = AppState(MemoryStore(), transport: FakeTransport());
    bool finished = false;
    await tester.pumpWidget(
      MaterialApp(
        theme: Bc.theme(Brightness.dark),
        home: OnboardingScreen(state: state, onFinish: () => finished = true),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      find.textContaining('Envoie un message sans internet'),
      findsWidgets,
    );
    expect(find.text('Suivant'), findsOneWidget);
    expect(find.text('Passer'), findsOneWidget);

    await tester.tap(find.text('Suivant'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Aucun compte, aucun serveur'), findsWidgets);

    await tester.tap(find.text('Suivant'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Personne ne peut lire'), findsWidgets);

    await tester.tap(find.text('Suivant'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Un code à 4 chiffres'), findsWidgets);

    await tester.tap(find.text('Suivant'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Bluechat veille'), findsWidgets);

    await tester.tap(find.text('Suivant'));
    await tester.pumpAndSettle();
    expect(find.textContaining('regarde ce qui arrive'), findsWidgets);

    await tester.tap(find.text('Suivant'));
    await tester.pumpAndSettle();
    expect(find.text('Avant de commencer.'), findsWidgets);
    expect(find.text('Créer mon profil'), findsOneWidget);

    TextButton start = tester.widget<TextButton>(
      find.ancestor(
        of: find.text('Créer mon profil'),
        matching: find.byType(TextButton),
      ),
    );
    expect(start.onPressed, isNull);

    await tester.tap(find.byType(Checkbox).first);
    await tester.pumpAndSettle();
    start = tester.widget<TextButton>(
      find.ancestor(
        of: find.text('Créer mon profil'),
        matching: find.byType(TextButton),
      ),
    );
    expect(start.onPressed, isNull);

    await tester.tap(find.byType(Checkbox).last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Créer mon profil'));
    await tester.pumpAndSettle();

    expect(finished, isTrue);
    expect(state.termsAcceptedAt, isNotNull);
  });

  testWidgets(
    'conversation : sans contact à portée, le message reste en attente',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 2280);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      Bc.apply(Brightness.light);

      final MemoryStore store = MemoryStore()
        ..snapshot = _snapshotWithContact();
      final AppState state = AppState(store, transport: FakeTransport());
      await state.load();

      await tester.pumpWidget(
        MaterialApp(
          theme: Bc.theme(Brightness.light),
          home: ChatScreen(state: state, contactId: 'contact-1'),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Aucun message'), findsOneWidget);

      await tester.enterText(
        find.byType(TextField).first,
        'Salut, tu me reçois ?',
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.byIcon(Icons.send).hitTestable().evaluate().isEmpty
            ? find.byType(TextButton).last
            : find.byIcon(Icons.send),
      );
      await tester.pumpAndSettle();

      expect(find.text('Salut, tu me reçois ?'), findsOneWidget);
      expect(find.text('en attente d\'un contact'), findsOneWidget);
      expect(state.messages.length, 1);
      expect(state.messages.first.state.name, 'queued');
      expect(state.messages.first.contactId, 'contact-1');
      expect(store.writes.isNotEmpty, isTrue);
    },
  );

  testWidgets('liste des discussions : titre, aperçu et recherche', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 2280);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    Bc.apply(Brightness.light);

    final MemoryStore store = MemoryStore()..snapshot = _snapshotWithContact();
    final AppState state = AppState(store, transport: FakeTransport());
    await state.load();

    await tester.pumpWidget(
      MaterialApp(
        theme: Bc.theme(Brightness.light),
        home: ConversationsScreen(state: state),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Discussions'), findsWidgets);
    expect(find.text('Awa'), findsOneWidget);
    expect(find.text('Aucun message'), findsOneWidget);

    await tester.tap(find.byTooltip('Chercher dans les messages'));
    await tester.pumpAndSettle();
    expect(find.text('Cherche un mot dans tes messages'), findsOneWidget);
    await tester.enterText(find.byType(TextField).first, 'Awa');
    await tester.pumpAndSettle();
    expect(find.text('Aucun résultat pour « Awa »'), findsOneWidget);

    await tester.enterText(find.byType(TextField).first, 'zzz');
    await tester.pumpAndSettle();
    expect(find.text('Aucun résultat pour « zzz »'), findsOneWidget);
  });
}
