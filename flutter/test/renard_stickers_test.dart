import 'package:bluechat/data/stickers.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('le paquet « Renard Gandxo » a 7 autocollants et arrive en premier', () async {
    final StickerStore store = StickerStore();
    await store.load();
    final StickerPack first = store.orderedPacks.first;
    expect(first.name, 'Renard Gandxo');
    expect(first.author, 'Gandxo');
    expect(first.builtIn, isTrue);
    expect(first.items.length, 7);
    expect(
      first.items.map((StickerItem item) => item.id).toList(),
      <String>['code', 'cool', 'abonne', 'relax', 'oui', 'ok', 'hein'],
    );
    // La vignette de couverture est le pouce levé.
    expect(first.cover?.id, 'ok');
    expect(first.items.every((StickerItem item) => item.asset), isTrue);
    expect(
      first.items.map((StickerItem item) => item.label).toList(),
      <String>['Code', 'Cool', 'Abonne-toi', 'Relax', 'Oui', 'Ok', 'Hein ?'],
    );
    // Les 12 au trait restent, juste après.
    expect(store.orderedPacks[1].id, 'bluechat');
    expect(store.orderedPacks[1].items.length, 12);
  });

  test('le paquet livré ne peut pas être supprimé', () async {
    final StickerStore store = StickerStore();
    await store.load();
    await store.deletePack('renard');
    expect(store.packById('renard'), isNotNull);
    expect(store.orderedPacks.first.id, 'renard');
  });

  test('la recherche trouve « hein » et « abonne »', () async {
    final StickerStore store = StickerStore();
    await store.load();
    expect(
      store.search('hein').map((StickerItem item) => item.id),
      contains('hein'),
    );
    expect(
      store.search('abonne').map((StickerItem item) => item.id),
      contains('abonne'),
    );
  });
}
