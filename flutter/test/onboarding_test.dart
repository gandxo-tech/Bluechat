import 'dart:io';

import 'package:bluechat/data/legal.dart';
import 'package:bluechat/state/app_state.dart';
import 'package:bluechat/theme/bc_widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fakes.dart';

void main() {
  test('l\'accord est enregistré puis relu au démarrage', () async {
    final MemoryStore store = MemoryStore();
    final AppState state = AppState(store, transport: FakeTransport());
    expect(state.termsAcceptedAt, isNull);

    await state.acceptTerms();
    expect(state.termsAcceptedAt, isNotNull);
    expect(store.snapshot?['termsAt'], isA<int>());
    expect(store.snapshot?['v'], 5);

    final AppState reloaded = AppState(store, transport: FakeTransport());
    await reloaded.load();
    expect(reloaded.termsAcceptedAt, isNotNull);
  });

  test(
    'les deux pages légales sont posées puis relues depuis le téléphone',
    () async {
      final Directory dir = Directory.systemTemp.createTempSync(
        'bluechat-legal',
      );
      addTearDown(() => dir.deleteSync(recursive: true));
      final LegalStore store = LegalStore(directory: () async => dir);

      await store.ensureSeeded();
      final File terms = File('${dir.path}/${LegalStore.termsFile}');
      final File privacy = File('${dir.path}/${LegalStore.privacyFile}');
      expect(await terms.exists(), isTrue);
      expect(await privacy.exists(), isTrue);

      await terms.writeAsString('Texte local de test');
      expect(await store.readTerms(), 'Texte local de test');
      expect(await store.readPrivacy(), contains('collecte'));
    },
  );

  test(
    'les conditions ont douze articles et la confidentialité neuf parties',
    () {
      expect(conditionsPage.sections.length, 13);
      expect(privacyPage.sections.length, 10);
      expect(conditionsPage.plainText, contains('Ce qu\'est Bluechat'));
      expect(conditionsPage.plainText, contains('Nous écrire'));
      expect(privacyPage.plainText, contains('Ce que l\'application n\'a pas'));
      expect(privacyPage.plainText, contains('Enfants'));
      expect(privacyPage.plainText, contains('Le filtre de sécurité'));
    },
  );

  test('aucun caractère émoji et aucune icône de police dans l\'interface', () {
    final RegExp emoji = RegExp(
      r'[\u{1F000}-\u{1FAFF}\u{2600}-\u{27BF}\u{2B00}-\u{2BFF}\u{FE0F}]',
      unicode: true,
    );
    // Une icône Material s'écrit `Icons.xxx`, jamais `HugeIcons.xxx`.
    final RegExp materialIcon = RegExp(r'(?<![A-Za-z])Icons\.');
    final List<String> problems = <String>[];
    for (final FileSystemEntity entity in Directory(
      'lib',
    ).listSync(recursive: true)) {
      if (entity is! File || !entity.path.endsWith('.dart')) continue;
      if (entity.path.endsWith('data/emojis.dart')) continue;
      final String text = entity.readAsStringSync();
      if (emoji.hasMatch(text)) problems.add('émoji dans ${entity.path}');
      if (materialIcon.hasMatch(text))
        problems.add('icône Material dans ${entity.path}');
      if (text.contains('Empreinte'))
        problems.add('mot Empreinte dans ${entity.path}');
    }
    expect(problems, isEmpty, reason: problems.join(', '));
  });

  test('les icônes viennent toutes de la famille Hugeicons', () {
    final String widgets = File(
      'lib/theme/bc_widgets.dart',
    ).readAsStringSync();
    expect(widgets.contains('package:hugeicons/hugeicons.dart'), isTrue);
    expect(widgets.contains('HugeIcon('), isTrue);
    expect(widgets.contains('_BcIconPainter'), isFalse);

    final Map<BcIconName, List<List<dynamic>>> icons = BcIcon.iconsForTest;
    expect(icons.length, BcIconName.values.length);
    for (final BcIconName name in BcIconName.values) {
      expect(icons[name], isNotNull, reason: 'icône manquante : $name');
    }
  });
}
