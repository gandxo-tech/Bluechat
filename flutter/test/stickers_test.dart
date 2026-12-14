import 'dart:io';
import 'dart:typed_data';

import 'package:bluechat/data/models.dart';
import 'package:bluechat/data/stickers.dart';
import 'package:bluechat/state/app_state.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

import 'support/fakes.dart';

Uint8List _photo({int width = 300, int height = 200, bool alpha = true}) {
  final img.Image image = img.Image(
    width: width,
    height: height,
    numChannels: alpha ? 4 : 3,
  );
  img.fill(image, color: img.ColorRgba8(0, 0, 0, 0));
  img.fillRect(
    image,
    x1: 40,
    y1: 40,
    x2: width - 40,
    y2: height - 40,
    color: img.ColorRgba8(27, 59, 139, 255),
  );
  return Uint8List.fromList(img.encodePng(image));
}

void main() {
  test('une image devient un WebP 512 × 512 transparent', () {
    final Uint8List webp = stickerWebp(_photo());
    expect(isWebp512(webp), isTrue);
    final img.Image decoded = img.decodeImage(webp)!;
    expect(decoded.width, 512);
    expect(decoded.height, 512);
    // Les coins restent transparents : la transparence est gardée.
    expect(decoded.getPixel(0, 0).a, 0);
    expect(decoded.getPixel(256, 256).a, greaterThan(200));
  });

  test('un paquet se crée avec 3 images, pas avec 2', () async {
    final Directory dir = Directory.systemTemp.createTempSync('stickers-test');
    addTearDown(() => dir.deleteSync(recursive: true));
    final StickerStore store = StickerStore(root: dir);
    await store.load();

    final StickerPack pack = await store.createPack(
      name: 'Mes expressions',
      images: <Uint8List>[_photo(), _photo(), _photo()],
      coverIndex: 1,
    );
    expect(pack.items.length, 3);
    expect(pack.name, 'Mes expressions');
    expect(store.orderedPacks.any((StickerPack p) => p.id == pack.id), isTrue);
    for (final StickerItem item in pack.items) {
      expect(File(item.path).existsSync(), isTrue);
      expect(isWebp512(File(item.path).readAsBytesSync()), isTrue);
    }

    await expectLater(
      store.createPack(
        name: 'Trop court',
        images: <Uint8List>[_photo(), _photo()],
      ),
      throwsA(isA<StickerException>()),
    );

    await expectLater(
      store.createPack(
        name: 'Trop long',
        images: List<Uint8List>.generate(31, (int index) => _photo()),
      ),
      throwsA(isA<StickerException>()),
    );
  });

  test('un paquet s\'exporte et s\'installe en un fichier', () async {
    final Directory dir = Directory.systemTemp.createTempSync('stickers-test');
    addTearDown(() => dir.deleteSync(recursive: true));
    final StickerStore store = StickerStore(root: dir);
    await store.load();
    final StickerPack pack = await store.createPack(
      name: 'Partage',
      images: <Uint8List>[_photo(), _photo(width: 100, height: 400), _photo()],
    );
    final Uint8List file = await store.exportPack(pack.id);
    expect(file.length, greaterThan(100));

    final StickerPack installed = await store.importPack(file);
    expect(installed.name, 'Partage');
    expect(installed.items.length, 3);
    expect(installed.items.every((StickerItem item) => File(item.path).existsSync()), isTrue);
  });

  test('envoyer un autocollant crée un message autocollant', () async {
    final Directory dir = Directory.systemTemp.createTempSync('stickers-send');
    addTearDown(() => dir.deleteSync(recursive: true));
    final File file = File('${dir.path}/sticker.webp')
      ..writeAsBytesSync(stickerWebp(_photo()));
    final AppState state = AppState(MemoryStore());
    await state.load();
    await state.sendSticker(
      StickerItem(
        id: 'test',
        path: file.path,
        label: 'Test',
        asset: false,
        packId: 'perso',
      ),
    );
    expect(state.messages, hasLength(1));
    expect(state.messages.last.kind, MessageKind.sticker);
    expect(state.messages.last.fileName, 'autocollant.webp');
    expect(state.messages.last.outgoing, isTrue);
  });

  test('le transfert emporte les pièces jointes', () async {
    final Directory dir = Directory.systemTemp.createTempSync('stickers-bundle');
    addTearDown(() => dir.deleteSync(recursive: true));
    final File photo = File('${dir.path}/photo.png')
      ..writeAsBytesSync(_photo());
    final MemoryStore store = MemoryStore()
      ..snapshot = <String, dynamic>{
        'v': 5,
        'contacts': <dynamic>[
          <String, dynamic>{
            'id': 'c1',
            'name': 'Awa',
            'pub': 'AAAA',
            'lastSeen': 1,
            'bio': '',
          },
        ],
        'messages': <dynamic>[
          <String, dynamic>{
            'id': 'photo-1',
            'text': '',
            'at': 1,
            'out': true,
            'contact': 'c1',
            'kind': 'photo',
            'file': photo.path,
            'name': 'photo.png',
            'size': 10,
          },
        ],
      };
    final AppState sender = AppState(store);
    await sender.load();
    final Map<String, dynamic> bundle = await sender.buildBundle();
    expect((bundle['media'] as Map<String, dynamic>).containsKey('photo-1'), isTrue);

    final Map<String, dynamic> withoutMedia = await sender.buildBundle(
      withMedia: false,
    );
    expect((withoutMedia['messages'] as List<dynamic>), isEmpty);

    final AppState receiver = AppState(MemoryStore());
    await receiver.load();
    await receiver.applyBundle(bundle, replace: false);
    expect(receiver.messages, hasLength(1));
    final String? path = receiver.messages.single.filePath;
    expect(path, isNotNull);
    expect(File(path!).existsSync(), isTrue);
    expect(File(path).readAsBytesSync(), photo.readAsBytesSync());
  });
}
