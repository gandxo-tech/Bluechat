import 'dart:io';

import 'package:bluechat/data/emoji_sticker.dart';
import 'package:bluechat/data/emojis.dart';
import 'package:bluechat/data/models.dart';
import 'package:bluechat/screens/chat_screen.dart';
import 'package:bluechat/state/app_state.dart';
import 'package:bluechat/theme/bc_theme.dart';
import 'package:bluechat/widgets/emoji_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fakes.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('recherche en français et tons de peau', () {
    expect(searchEmojis('coeur').isNotEmpty, isTrue);
    expect(searchEmojis('salut').first.char, '👋');
    expect(searchEmojis('').isEmpty, isTrue);
    expect(skinTones.length, 6);

    final BcEmoji wave = emojiCatalog[BcEmojiCategory.people]!.firstWhere(
      (BcEmoji item) => item.char == '👋',
    );
    expect(wave.withSkin(0), '👋');
    expect(wave.withSkin(1).runes.length, 2);
    expect(wave.withSkin(5), isNot(wave.withSkin(1)));
  });

  test('insertion à la position du curseur et remplacement', () {
    const TextEditingValue middle = TextEditingValue(
      text: 'Bonjour ',
      selection: TextSelection.collapsed(offset: 5),
    );
    final TextEditingValue after = insertEmojiAtCursor(middle, '😀');
    expect(after.text, 'Bonjo😀ur ');
    expect(after.selection.baseOffset, 7);

    const TextEditingValue selected = TextEditingValue(
      text: 'salut toi',
      selection: TextSelection(baseOffset: 6, extentOffset: 9),
    );
    expect(insertEmojiAtCursor(selected, '👋').text, 'salut 👋');
  });

  test('l\'autocollant est dessiné localement et envoyé comme photo', () async {
    final MemoryStore store = MemoryStore();
    final AppState state = AppState(store, transport: FakeTransport());

    final String path = await renderEmojiSticker(state, '😀', '❤️');
    final File file = File(path);
    expect(file.existsSync(), isTrue);
    expect(file.lengthSync(), greaterThan(100));

    await state.sendAttachment(
      path: path,
      name: 'autocollant.png',
      size: file.lengthSync(),
      kind: MessageKind.photo,
      contactId: 'contact-1',
    );
    expect(state.messages.length, 1);
    expect(state.messages.first.kind, MessageKind.photo);
    expect(state.messages.first.filePath, path);
    expect(state.messages.first.outgoing, isTrue);
  });

  testWidgets('clavier : catégories, recherche et insertion', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1400, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    Bc.apply(Brightness.light);

    final List<String> picked = <String>[];
    final List<String> mixed = <String>[];
    await tester.pumpWidget(
      MaterialApp(
        theme: Bc.theme(Brightness.light),
        home: Scaffold(
          body: EmojiPicker(
            onEmoji: picked.add,
            onSticker: (String a, String b) async =>
                mixed.addAll(<String>[a, b]),
            onClose: () {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('😀').first);
    expect(picked, <String>['😀']);

    await tester.tap(find.byTooltip('Chercher'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'salut');
    await tester.pumpAndSettle();
    await tester.tap(find.text('👋').first);
    expect(picked.last, '👋');

    await tester.tap(find.byTooltip('Chercher'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Mix de deux émojis'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('😀').first);
    await tester.tap(find.text('😁').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Envoyer'));
    await tester.pumpAndSettle();
    expect(mixed, <String>['😀', '😁']);
  });

  testWidgets('clavier ouvert dans la conversation : insertion et fermeture', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 2280);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    Bc.apply(Brightness.light);

    final MemoryStore store = MemoryStore()
      ..snapshot = <String, dynamic>{
        'v': 5,
        'profile': <String, dynamic>{'pseudo': 'Exaucé', 'bio': ''},
        'contacts': <dynamic>[
          <String, dynamic>{
            'id': 'contact-1',
            'name': 'Awa',
            'pub': 'AAAA',
            'lastSeen': DateTime(2026, 12, 11).millisecondsSinceEpoch,
            'bio': '',
          },
        ],
        'messages': <dynamic>[],
      };
    final AppState state = AppState(store, transport: FakeTransport());
    await state.load();

    await tester.pumpWidget(
      MaterialApp(
        theme: Bc.theme(Brightness.light),
        home: ChatScreen(state: state, contactId: 'contact-1'),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Plus d\'actions'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Émojis'));
    await tester.pumpAndSettle();
    expect(find.byType(EmojiPicker), findsOneWidget);

    await tester.tap(find.text('😀').first);
    await tester.pumpAndSettle();
    expect(state.recentEmojis, contains('😀'));
    expect(find.text('😀'), findsWidgets);

    await tester.tap(find.byTooltip('Fermer les émojis'));
    await tester.pumpAndSettle();
    expect(find.byType(EmojiPicker), findsNothing);
  });
}
