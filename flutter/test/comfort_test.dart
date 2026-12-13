import 'dart:io';

import 'package:bluechat/data/models.dart';
import 'package:bluechat/screens/media_screen.dart';
import 'package:bluechat/state/app_state.dart';
import 'package:bluechat/theme/bc_theme.dart';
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

MemoryStore _seed({List<Map<String, dynamic>>? messages}) {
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
      'messages':
          messages ??
          <dynamic>[
            <String, dynamic>{
              'id': 'm1',
              'text': 'Bonjour',
              'at': now,
              'out': false,
              'state': 'delivered',
              'contact': 'c1',
              'kind': 'text',
            },
          ],
    };
}

void main() {
  test('un album garde les photos ensemble et une seule légende', () async {
    final Directory dir = Directory.systemTemp.createTempSync('bluechat-a');
    addTearDown(() => dir.deleteSync(recursive: true));
    final List<String> paths = <String>[];
    final List<int> sizes = <int>[];
    for (int i = 0; i < 3; i += 1) {
      final File file = File('${dir.path}/p$i.jpg')
        ..writeAsBytesSync(List<int>.filled(10, i));
      paths.add(file.path);
      sizes.add(10);
    }
    final AppState state = AppState(_seed(), transport: FakeTransport());
    await state.load();
    await state.sendAlbum(
      paths: paths,
      sizes: sizes,
      caption: 'Trois photos',
      contactId: 'c1',
    );
    final List<ChatMessage> album = state.messages
        .where((ChatMessage item) => item.albumId != null)
        .toList();
    expect(album, hasLength(3));
    expect(album.map((ChatMessage item) => item.albumId).toSet(), hasLength(1));
    expect(album.every((ChatMessage item) => item.albumCount == 3), isTrue);
    expect(
      album.where((ChatMessage item) => item.text == 'Trois photos'),
      hasLength(1),
    );
  });

  test('les messages disparaissent après le délai, et le minuteur se coupe', () async {
    final AppState state = AppState(_seed(), transport: FakeTransport());
    await state.load();
    await state.setDisappear(contactId: 'c1', seconds: 90);
    expect(state.prefsFor(contactId: 'c1').disappearSeconds, 90);

    await state.markConversationRead(contactId: 'c1');
    expect(state.messages.first.expiresAt, isNotNull);
    final DateTime after = DateTime.now().add(const Duration(seconds: 91));
    expect(await state.purgeExpired(after), 1);
    expect(state.messages, isEmpty);

    final AppState other = AppState(_seed(), transport: FakeTransport());
    await other.load();
    await other.setDisappear(contactId: 'c1', seconds: 0);
    await other.markConversationRead(contactId: 'c1');
    expect(other.messages.first.expiresAt, isNull);
  });

  test('la notification se coupe avec le réglage', () async {
    final AppState state = AppState(_seed(), transport: FakeTransport());
    await state.load();
    final ChatMessage message = state.messages.first;
    state.appInBackground = true;
    state.activeThread = null;
    expect(state.shouldNotify(message), isTrue);

    await state.setNotifications(false);
    expect(state.shouldNotify(message), isFalse);
    await state.setNotifications(true);
    await state.setNotifyPreview(false);
    expect(state.shouldNotify(message), isTrue);
    state.activeThread = 'direct:c1';
    expect(state.shouldNotify(message), isFalse);
  });

  testWidgets('la liste des médias montre photos, documents et liens', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 2280);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    Bc.apply(Brightness.light);

    final Directory dir = Directory.systemTemp.createTempSync('bluechat-m');
    addTearDown(() => dir.deleteSync(recursive: true));
    final File photo = File('${dir.path}/photo.jpg')
      ..writeAsBytesSync(List<int>.filled(20, 1));
    final int now = DateTime.now().millisecondsSinceEpoch;
    final AppState state = AppState(
      _seed(
        messages: <Map<String, dynamic>>[
          <String, dynamic>{
            'id': 'p1',
            'text': '',
            'at': now,
            'out': true,
            'state': 'sent',
            'contact': 'c1',
            'kind': 'photo',
            'file': photo.path,
            'name': 'photo.jpg',
            'size': 20,
          },
          <String, dynamic>{
            'id': 'd1',
            'text': '',
            'at': now - 1000,
            'out': false,
            'state': 'read',
            'contact': 'c1',
            'kind': 'file',
            'name': 'contrat.pdf',
            'size': 2048,
          },
          <String, dynamic>{
            'id': 'l1',
            'text': 'Voir https://example.com/aide',
            'at': now - 2000,
            'out': false,
            'state': 'read',
            'contact': 'c1',
            'kind': 'text',
          },
        ],
      ),
      transport: FakeTransport(),
    );
    await state.load();
    await tester.pumpWidget(
      MaterialApp(
        theme: Bc.theme(Brightness.light),
        home: MediaScreen(state: state, contactId: 'c1'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(Image), findsWidgets);

    await tester.tap(find.text('Documents'));
    await tester.pumpAndSettle();
    expect(find.text('contrat.pdf'), findsOneWidget);

    await tester.tap(find.text('Liens'));
    await tester.pumpAndSettle();
    expect(find.text('https://example.com/aide'), findsOneWidget);
  });
}
