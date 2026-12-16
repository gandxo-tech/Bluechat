import 'dart:io';
import 'dart:typed_data';

import 'package:bluechat/data/models.dart';
import 'package:bluechat/screens/chat_screen.dart';
import 'package:bluechat/state/app_state.dart';
import 'package:bluechat/theme/bc_theme.dart';
import 'package:bluechat/widgets/reply_bar.dart';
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
  Pair(this.a, this.b, this.tA, this.tB);

  final AppState a;
  final AppState b;
  final FakeTransport tA;
  final FakeTransport tB;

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
    return Pair(a, b, tA, tB);
  }
}

void main() {
  test('la citation garde l\'auteur et l\'extrait', () async {
    final Pair pair = await Pair.create();
    await pair.a.sendText('Le plan du salon');
    await waitUntil(
      () => pair.b.messages.isNotEmpty,
      reason: 'message reçu',
    );
    final ChatMessage original = pair.b.messages.first;

    await pair.b.sendText('Je réponds', replyToId: original.id);
    await waitUntil(
      () => pair.a.messages.any(
        (ChatMessage item) => item.text == 'Je réponds',
      ),
      reason: 'réponse reçue',
    );
    final ChatMessage reply = pair.a.messages.firstWhere(
      (ChatMessage item) => item.text == 'Je réponds',
    );
    expect(reply.replyToId, original.id);
    expect(reply.replyName, 'Exaucé');
    expect(reply.replyText, 'Le plan du salon');
  });

  test('une citation de photo affiche « Photo »', () async {
    final Pair pair = await Pair.create();
    final Directory dir = Directory.systemTemp.createTempSync('bluechat-reply');
    addTearDown(() => dir.deleteSync(recursive: true));
    final File photo = File('${dir.path}/photo.jpg')
      ..writeAsBytesSync(Uint8List.fromList(List<int>.filled(120, 9)));

    await pair.a.sendAttachment(
      path: photo.path,
      name: 'photo.jpg',
      size: 120,
      kind: MessageKind.photo,
      contactId: pair.a.contacts.values.first.id,
    );
    await waitUntil(
      () => pair.b.messages.isNotEmpty,
      reason: 'photo reçue',
    );
    await pair.b.sendText('Belle photo', replyToId: pair.b.messages.first.id);
    await waitUntil(
      () => pair.a.messages.any(
        (ChatMessage item) => item.text == 'Belle photo',
      ),
      reason: 'réponse reçue',
    );
    final ChatMessage reply = pair.a.messages.firstWhere(
      (ChatMessage item) => item.text == 'Belle photo',
    );
    expect(reply.replyText, 'Photo');
    expect(reply.replyText, isNot(contains('?')));
  });

  Map<String, dynamic> snapshotWith({required bool deleted}) {
    return <String, dynamic>{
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
        <String, dynamic>{
          'id': 'm1',
          'text': 'Le plan du salon',
          'at': DateTime.now().millisecondsSinceEpoch - 60000,
          'out': false,
          'state': 'received',
          'contact': 'c1',
          'kind': 'text',
          'deleted': deleted,
        },
        <String, dynamic>{
          'id': 'm2',
          'text': 'Bien reçu',
          'at': DateTime.now().millisecondsSinceEpoch,
          'out': true,
          'state': 'sent',
          'contact': 'c1',
          'kind': 'text',
          'reply': 'm1',
          'replyText': 'Le plan du salon',
          'replyName': 'Awa',
        },
      ],
    };
  }

  testWidgets('une citation d\'un message effacé affiche « Message supprimé »', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 2280);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    Bc.apply(Brightness.light);

    final AppState state = AppState(
      MemoryStore()..snapshot = snapshotWith(deleted: true),
      transport: FakeTransport(),
    );
    await state.load();
    await tester.pumpWidget(
      MaterialApp(
        theme: Bc.theme(Brightness.light),
        home: ChatScreen(state: state, contactId: 'c1'),
      ),
    );
    await tester.pumpAndSettle();

    // Le message d'origine effacé et la citation le disent tous les deux.
    expect(find.text('Message supprimé'), findsNWidgets(2));
    // Le saut ne fait rien : l'appui sur la citation ne montre aucun avis.
    await tester.tap(find.text('Message supprimé').last);
    await tester.pumpAndSettle();
    expect(find.text('Ce message n\'est plus là'), findsNothing);
  });

  testWidgets('annuler la réponse enlève la barre et rend le champ normal', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 2280);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    Bc.apply(Brightness.light);

    final AppState state = AppState(
      MemoryStore()..snapshot = snapshotWith(deleted: false),
      transport: FakeTransport(),
    );
    await state.load();
    await tester.pumpWidget(
      MaterialApp(
        theme: Bc.theme(Brightness.light),
        home: ChatScreen(state: state, contactId: 'c1'),
      ),
    );
    await tester.pumpAndSettle();

    await tester.longPress(find.text('Le plan du salon').first);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Répondre'));
    await tester.pumpAndSettle();

    expect(find.byType(BcReplyBar), findsOneWidget);
    expect(
      find.descendant(of: find.byType(BcReplyBar), matching: find.text('Awa')),
      findsOneWidget,
    );

    await tester.tap(find.byTooltip('Annuler la réponse'));
    await tester.pumpAndSettle();
    expect(find.byType(BcReplyBar), findsNothing);
    expect(find.text('Message chiffré'), findsOneWidget);
  });
}
