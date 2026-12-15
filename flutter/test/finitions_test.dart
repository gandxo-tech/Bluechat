import 'package:bluechat/data/models.dart';
import 'package:bluechat/data/haptics.dart';
import 'package:bluechat/screens/blocked_contacts_screen.dart';
import 'package:bluechat/screens/chat_screen.dart';
import 'package:bluechat/screens/conversations_screen.dart';
import 'package:bluechat/screens/settings_screen.dart';
import 'package:bluechat/state/app_state.dart';
import 'package:bluechat/theme/bc_theme.dart';
import 'package:bluechat/theme/bc_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fakes.dart';

Map<String, dynamic> _snapshot({
  int unreadMessages = 2,
}) => <String, dynamic>{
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
    <String, dynamic>{
      'id': 'c2',
      'name': 'Kofi',
      'pub': 'BBBB',
      'lastSeen': DateTime.now().millisecondsSinceEpoch,
      'bio': '',
    },
  ],
  'messages': <dynamic>[
    for (int i = 0; i < unreadMessages; i++)
      <String, dynamic>{
        'id': 'm$i',
        'text': 'Message reçu $i',
        'at': DateTime.now().millisecondsSinceEpoch - (i + 1) * 60000,
        'out': false,
        'state': 'received',
        'contact': 'c1',
        'kind': 'text',
      },
  ],
};

Future<AppState> _state([Map<String, dynamic>? snapshot]) async {
  final AppState state = AppState(
    MemoryStore()..snapshot = snapshot ?? _snapshot(),
    transport: FakeTransport(),
  );
  await state.load();
  return state;
}

Widget _app(Widget home) {
  Bc.apply(Brightness.light);
  return MaterialApp(theme: Bc.theme(Brightness.light), home: home);
}

void main() {
  testWidgets('contacts bloqués : liste, débloquer, bloquer par recherche', (
    WidgetTester tester,
  ) async {
    final AppState state = await _state();
    await tester.pumpWidget(_app(BlockedContactsScreen(state: state)));
    await tester.pumpAndSettle();

    // État vide avec le bouton demandé.
    expect(find.text('Aucun contact bloqué'), findsOneWidget);
    expect(find.text('Voir les discussions'), findsOneWidget);

    // Bloquer depuis l'écran par une recherche.
    await tester.enterText(find.byType(TextField), 'Awa');
    await tester.pumpAndSettle();
    expect(find.text('Bloquer'), findsOneWidget);
    await tester.tap(find.text('Bloquer'));
    await tester.pumpAndSettle();
    expect(state.isBlocked('c1'), isTrue);
    expect(find.text('Débloquer'), findsOneWidget);
    expect(find.text('Aucun contact bloqué'), findsNothing);

    // Débloquer.
    await tester.tap(find.text('Débloquer'));
    await tester.pumpAndSettle();
    expect(state.isBlocked('c1'), isFalse);
    expect(find.text('Aucun contact bloqué'), findsOneWidget);
  });

  testWidgets('le compteur de non lus se remet à zéro en ouvrant la discussion', (
    WidgetTester tester,
  ) async {
    final AppState state = await _state(_snapshot(unreadMessages: 3));
    expect(state.conversations.first.unread, 3);
    await tester.pumpWidget(_app(ChatScreen(state: state, contactId: 'c1')));
    await tester.pumpAndSettle();
    expect(state.conversations.first.unread, 0);
    final Iterable<ChatMessage> incoming = state.messages.where(
      (ChatMessage m) => !m.outgoing && m.contactId == 'c1',
    );
    expect(
      incoming.every((ChatMessage m) => m.state == MessageState.read),
      isTrue,
    );
  });

  testWidgets('bouton retour : clavier, puis recherche, puis écran', (
    WidgetTester tester,
  ) async {
    final AppState state = await _state();
    await tester.pumpWidget(
      _app(
        Builder(
          builder: (BuildContext context) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (BuildContext context) =>
                        ChatScreen(state: state, contactId: 'c1'),
                  ),
                ),
                child: const Text('Ouvrir'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Ouvrir'));
    await tester.pumpAndSettle();

    final Finder searchField = find.byWidgetPredicate(
      (Widget w) =>
          w is TextField && w.decoration?.hintText == 'Chercher dans la conversation',
    );
    // Recherche ouverte, champ actif : premier retour = ferme le clavier.
    await tester.tap(find.byTooltip('Chercher dans la conversation'));
    await tester.pumpAndSettle();
    await tester.tap(searchField);
    await tester.enterText(searchField, 'reçu');
    await tester.pumpAndSettle();
    final NavigatorState nav = tester.state<NavigatorState>(
      find.byType(Navigator),
    );
    await nav.maybePop();
    await tester.pumpAndSettle();
    expect(find.byType(ChatScreen), findsOneWidget);
    expect(searchField, findsOneWidget);

    // Deuxième retour : ferme la recherche.
    await nav.maybePop();
    await tester.pumpAndSettle();
    expect(find.byType(ChatScreen), findsOneWidget);
    expect(searchField, findsNothing);

    // Troisième retour : ferme l'écran.
    await nav.maybePop();
    await tester.pumpAndSettle();
    expect(find.byType(ChatScreen), findsNothing);
  });

  testWidgets('menu court sur une discussion : 3 actions et confirmation', (
    WidgetTester tester,
  ) async {
    final AppState state = await _state();
    await tester.pumpWidget(_app(ConversationsScreen(state: state)));
    await tester.pumpAndSettle();
    await tester.longPress(find.text('Awa'));
    await tester.pumpAndSettle();
    expect(find.text('Épingler en haut'), findsOneWidget);
    expect(find.text('Marquer comme lu'), findsOneWidget);
    expect(find.text('Supprimer la discussion'), findsOneWidget);
    expect(find.text('Archiver'), findsNothing);

    await tester.tap(find.text('Supprimer la discussion'));
    await tester.pumpAndSettle();
    expect(find.text('Supprimer la discussion ?'), findsOneWidget);
    expect(find.text('Supprimer'), findsOneWidget);
  });

  testWidgets('réglage Vibrer, allumé par défaut, et pastille 48 minimum', (
    WidgetTester tester,
  ) async {
    final AppState state = await _state();
    expect(state.haptics, isTrue);
    expect(BcHaptics.enabled, isTrue);
    await tester.pumpWidget(_app(SettingsScreen(state: state)));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Vibrer'), 150);
    await tester.pumpAndSettle();
    expect(find.text('Vibrer'), findsOneWidget);
    final Finder toggle = find.ancestor(
      of: find.text('Vibrer'),
      matching: find.byType(SwitchListTile),
    );
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect(state.haptics, isFalse);
    expect(BcHaptics.enabled, isFalse);
    // Toutes les icônes de l'écran ont un libellé.
    for (final IconButton button in tester.widgetList<IconButton>(
      find.byType(IconButton),
    )) {
      expect(button.tooltip, isNotNull);
    }
    // L'en-tête a une cible de 48 et un libellé « Retour ».
    final Finder back = find.bySemanticsLabel('Retour');
    expect(back, findsWidgets);
    expect(tester.getSize(back.first).width, greaterThanOrEqualTo(48));
  });

  testWidgets('les pastilles d’en-tête font au moins 48 de haut', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      _app(
        Scaffold(
          body: BcHeader(
            title: 'Test',
            onBack: () {},
            actions: <BcHeaderAction>[
              BcHeaderAction('Action', onPressed: () {}, icon: BcIconName.search),
            ],
          ),
        ),
      ),
    );
    final Size size = tester.getSize(find.byType(TextButton).first);
    expect(size.height, greaterThanOrEqualTo(48));
    expect(size.width, greaterThanOrEqualTo(48));
  });
}
