import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:image/image.dart' as img;
import 'package:path_provider/path_provider.dart';

/// Un autocollant : une image locale ou livrée avec l'app.
class StickerItem {
  const StickerItem({
    required this.id,
    required this.path,
    required this.label,
    required this.asset,
    required this.packId,
  });

  final String id;
  final String path;
  final String label;
  final bool asset;
  final String packId;
}

/// Un paquet d'autocollants.
class StickerPack {
  StickerPack({
    required this.id,
    required this.name,
    required this.items,
    required this.builtIn,
    this.cover,
    this.author,
  });

  final String id;
  String name;
  List<StickerItem> items;
  final bool builtIn;
  StickerItem? cover;

  /// Qui a dessiné le paquet, quand c'est connu.
  final String? author;
}

class StickerException implements Exception {
  const StickerException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Images des 12 autocollants livrés avec l'app.
const List<StickerItem> builtInStickers = <StickerItem>[
  StickerItem(id: 'bonjour', path: 'assets/stickers/bonjour.webp', label: 'Bonjour', asset: true, packId: 'bluechat'),
  StickerItem(id: 'merci', path: 'assets/stickers/merci.webp', label: 'Merci', asset: true, packId: 'bluechat'),
  StickerItem(id: 'rire', path: 'assets/stickers/rire.webp', label: 'Rire', asset: true, packId: 'bluechat'),
  StickerItem(id: 'bravo', path: 'assets/stickers/bravo.webp', label: 'Bravo', asset: true, packId: 'bluechat'),
  StickerItem(id: 'ok', path: 'assets/stickers/ok.webp', label: 'D\'accord', asset: true, packId: 'bluechat'),
  StickerItem(id: 'coeur', path: 'assets/stickers/coeur.webp', label: 'Cœur', asset: true, packId: 'bluechat'),
  StickerItem(id: 'triste', path: 'assets/stickers/triste.webp', label: 'Triste', asset: true, packId: 'bluechat'),
  StickerItem(id: 'colere', path: 'assets/stickers/colere.webp', label: 'Colère', asset: true, packId: 'bluechat'),
  StickerItem(id: 'surprise', path: 'assets/stickers/surprise.webp', label: 'Surprise', asset: true, packId: 'bluechat'),
  StickerItem(id: 'dormir', path: 'assets/stickers/dormir.webp', label: 'Dormir', asset: true, packId: 'bluechat'),
  StickerItem(id: 'aplus', path: 'assets/stickers/aplus.webp', label: 'À plus', asset: true, packId: 'bluechat'),
  StickerItem(id: 'bisou', path: 'assets/stickers/bisou.webp', label: 'Bisou', asset: true, packId: 'bluechat'),
];

/// Le paquet du renard Gandxo, livré avec l'app.
const List<StickerItem> renardStickers = <StickerItem>[
  StickerItem(id: 'code', path: 'assets/stickers/renard/renard-code.webp', label: 'Code', asset: true, packId: 'renard'),
  StickerItem(id: 'cool', path: 'assets/stickers/renard/renard-cool.webp', label: 'Cool', asset: true, packId: 'renard'),
  StickerItem(id: 'abonne', path: 'assets/stickers/renard/renard-abonne.webp', label: 'Abonne-toi', asset: true, packId: 'renard'),
  StickerItem(id: 'relax', path: 'assets/stickers/renard/renard-relax.webp', label: 'Relax', asset: true, packId: 'renard'),
  StickerItem(id: 'oui', path: 'assets/stickers/renard/renard-oui.webp', label: 'Oui', asset: true, packId: 'renard'),
  StickerItem(id: 'ok', path: 'assets/stickers/renard/renard-ok.webp', label: 'Ok', asset: true, packId: 'renard'),
  StickerItem(id: 'hein', path: 'assets/stickers/renard/renard-hein.webp', label: 'Hein ?', asset: true, packId: 'renard'),
];

/// Les paquets livrés avec l'app, dans l'ordre d'affichage.
List<StickerPack> builtInPacks() => <StickerPack>[
  StickerPack(
    id: 'renard',
    name: 'Renard Gandxo',
    author: 'Gandxo',
    items: renardStickers,
    builtIn: true,
    cover: renardStickers[5],
  ),
  StickerPack(
    id: 'bluechat',
    name: 'Bluechat',
    author: 'Bluechat',
    items: builtInStickers,
    builtIn: true,
    cover: builtInStickers.first,
  ),
];

/// Réduit une image à 512 × 512, fond transparent, puis l'encode en WebP.
Uint8List stickerWebp(Uint8List bytes) {
  final img.Image? decoded = img.decodeImage(bytes);
  if (decoded == null) {
    throw const StickerException('Cette image ne peut pas être lue.');
  }
  final double scale = 512 / (decoded.width > decoded.height ? decoded.width : decoded.height);
  final int width = (decoded.width * scale).round().clamp(1, 512);
  final int height = (decoded.height * scale).round().clamp(1, 512);
  final img.Image resized = img.copyResize(
    decoded,
    width: width,
    height: height,
    interpolation: img.Interpolation.cubic,
  );
  final img.Image canvas = img.Image(width: 512, height: 512, numChannels: 4);
  img.fill(canvas, color: img.ColorRgba8(0, 0, 0, 0));
  img.compositeImage(canvas, resized, dstX: (512 - width) ~/ 2, dstY: (512 - height) ~/ 2);
  return Uint8List.fromList(
    img.encodeWebP(canvas, quality: 90, alphaQuality: 100, lossless: false),
  );
}

/// Lit les dimensions et le format d'une image WebP.
bool isWebp512(Uint8List bytes) {
  final img.Image? decoded = img.decodeImage(bytes);
  if (decoded == null) return false;
  final bool riff = bytes.length > 12 &&
      String.fromCharCodes(bytes.sublist(0, 4)) == 'RIFF' &&
      String.fromCharCodes(bytes.sublist(8, 12)) == 'WEBP';
  return riff && decoded.width == 512 && decoded.height == 512;
}

String _normalize(String value) => value
    .toLowerCase()
    .replaceAll('é', 'e')
    .replaceAll('è', 'e')
    .replaceAll('ê', 'e')
    .replaceAll('à', 'a')
    .replaceAll('î', 'i')
    .replaceAll('ô', 'o')
    .replaceAll('û', 'u')
    .replaceAll('ç', 'c');

/// Stockage local des paquets. Aucun réseau.
class StickerStore extends ChangeNotifier {
  StickerStore({Directory? root}) : _givenRoot = root;

  final Directory? _givenRoot;

  final Map<String, StickerPack> packs = <String, StickerPack>{};
  List<String> order = <String>['renard', 'bluechat'];
  List<String> recents = <String>[];
  Directory? _root;
  bool _ready = false;

  List<StickerPack> get orderedPacks => <StickerPack>[
    for (final String id in order)
      if (packs[id] != null) packs[id]!,
  ];

  StickerPack? packById(String id) => packs[id];

  StickerItem? itemById(String packId, String id) {
    for (final StickerItem item in packs[packId]?.items ?? <StickerItem>[]) {
      if (item.id == id) return item;
    }
    return null;
  }

  List<StickerItem> search(String query) {
    final String q = _normalize(query.trim());
    if (q.isEmpty) return <StickerItem>[];
    final List<StickerItem> found = <StickerItem>[];
    for (final StickerPack pack in orderedPacks) {
      for (final StickerItem item in pack.items) {
        if (_normalize(item.label).contains(q) || _normalize(pack.name).contains(q)) {
          found.add(item);
        }
      }
    }
    return found;
  }

  List<StickerItem> get recentItems => <StickerItem>[
    for (final String key in recents)
      if (itemById(key.split('/').first, key.split('/').last) != null)
        itemById(key.split('/').first, key.split('/').last)!,
  ];

  Future<void> load() async {
    if (_ready) return;
    final bool inTest = Platform.environment['FLUTTER_TEST'] == 'true';
    if (inTest && _givenRoot == null) {
      for (final StickerPack pack in builtInPacks()) {
        packs[pack.id] = pack;
      }
      _ready = true;
      notifyListeners();
      return;
    }
    if (_givenRoot != null) {
      _root = _givenRoot;
    } else {
      final Directory docs = await getApplicationDocumentsDirectory();
      _root = Directory('${docs.path}/stickers');
    }
    await _root!.create(recursive: true);
    for (final StickerPack pack in builtInPacks()) {
      packs[pack.id] = pack;
    }
    final File index = File('${_root!.path}/packs.json');
    if (await index.exists()) {
      try {
        final Map<String, dynamic> data =
            jsonDecode(await index.readAsString()) as Map<String, dynamic>;
        final Set<String> fixed = <String>{
          for (final StickerPack pack in builtInPacks()) pack.id,
        };
        order = <String>[
          'renard',
          'bluechat',
          for (final dynamic id in (data['order'] as List<dynamic>?) ?? <dynamic>[])
            if (!fixed.contains(id.toString())) id.toString(),
        ];
        recents = ((data['recents'] as List<dynamic>?) ?? <dynamic>[])
            .map((dynamic item) => item.toString())
            .toList();
        for (final dynamic row in (data['packs'] as List<dynamic>?) ?? <dynamic>[]) {
          final Map<String, dynamic> map = row as Map<String, dynamic>;
          final String id = (map['id'] as String?) ?? '';
          final String name = (map['name'] as String?) ?? 'Paquet';
          if (id.isEmpty || id == 'renard' || id == 'bluechat') continue;
          final List<StickerItem> items = <StickerItem>[];
          for (final dynamic raw in (map['items'] as List<dynamic>?) ?? <dynamic>[]) {
            final Map<String, dynamic> item = raw as Map<String, dynamic>;
            final String path = (item['path'] as String?) ?? '';
            if (path.isEmpty || !File(path).existsSync()) continue;
            items.add(
              StickerItem(
                id: (item['id'] as String?) ?? path.hashCode.toString(),
                path: path,
                label: (item['label'] as String?) ?? name,
                asset: false,
                packId: id,
              ),
            );
          }
          if (items.isEmpty) continue;
          packs[id] = StickerPack(
            id: id,
            name: name,
            items: items,
            builtIn: false,
            cover: items.first,
          );
          if (!order.contains(id)) order.add(id);
        }
      } on Object {
        // Un index abîmé ne bloque pas les autocollants livrés avec l'app.
      }
    }
    _ready = true;
    notifyListeners();
  }

  Future<void> _save() async {
    final File index = File('${_root!.path}/packs.json');
    await index.writeAsString(
      jsonEncode(<String, dynamic>{
        'order': order,
        'recents': recents,
        'packs': <Map<String, dynamic>>[
          for (final String id in order)
            if (packs[id] != null && !packs[id]!.builtIn)
              <String, dynamic>{
                'id': id,
                'name': packs[id]!.name,
                'items': <Map<String, dynamic>>[
                  for (final StickerItem item in packs[id]!.items)
                    <String, dynamic>{
                      'id': item.id,
                      'path': item.path,
                      'label': item.label,
                    },
                ],
              },
        ],
      }),
      flush: true,
    );
  }

  Future<StickerItem> addMix(Uint8List imageBytes) async {
    await load();
    final Uint8List webp = stickerWebp(imageBytes);
    final String id = 'mix';
    StickerPack? pack = packs[id];
    if (pack == null) {
      pack = StickerPack(
        id: id,
        name: 'Mes mix',
        items: <StickerItem>[],
        builtIn: false,
      );
      packs[id] = pack;
      if (!order.contains(id)) order.add(id);
    }
    final String stamp = DateTime.now().microsecondsSinceEpoch.toString();
    final Directory dir = Directory('${_root!.path}/$id');
    await dir.create(recursive: true);
    final File file = File('${dir.path}/$stamp.webp');
    await file.writeAsBytes(webp, flush: true);
    final StickerItem item = StickerItem(
      id: stamp,
      path: file.path,
      label: 'Mix',
      asset: false,
      packId: id,
    );
    pack.items = <StickerItem>[...pack.items, item];
    pack.cover ??= item;
    await _save();
    notifyListeners();
    return item;
  }

  /// Crée un paquet à partir de photos. Entre 3 et 30 images.
  Future<StickerPack> createPack({
    required String name,
    required List<Uint8List> images,
    int coverIndex = 0,
  }) async {
    await load();
    if (images.length < 3) {
      throw const StickerException('Il faut au moins 3 images.');
    }
    if (images.length > 30) {
      throw const StickerException('30 images au maximum.');
    }
    final String clean = name.trim().isEmpty ? 'Mon paquet' : name.trim();
    final String id = 'pack-${DateTime.now().microsecondsSinceEpoch}';
    final Directory dir = Directory('${_root!.path}/$id');
    await dir.create(recursive: true);
    final List<StickerItem> items = <StickerItem>[];
    for (int i = 0; i < images.length; i++) {
      final Uint8List webp = stickerWebp(images[i]);
      final String stickerId = '$i';
      final File file = File('${dir.path}/$stickerId.webp');
      await file.writeAsBytes(webp, flush: true);
      items.add(
        StickerItem(
          id: stickerId,
          path: file.path,
          label: clean,
          asset: false,
          packId: id,
        ),
      );
    }
    final StickerPack pack = StickerPack(
      id: id,
      name: clean,
      items: items,
      builtIn: false,
      cover: items[coverIndex.clamp(0, items.length - 1)],
    );
    packs[id] = pack;
    order.add(id);
    await _save();
    notifyListeners();
    return pack;
  }

  Future<void> deletePack(String id) async {
    final StickerPack? pack = packs[id];
    if (pack == null || pack.builtIn) return;
    for (final StickerItem item in pack.items) {
      if (!item.asset) {
        final File file = File(item.path);
        if (await file.exists()) await file.delete();
      }
    }
    final Directory dir = Directory('${_root!.path}/$id');
    if (await dir.exists()) await dir.delete(recursive: true);
    packs.remove(id);
    order.remove(id);
    recents.removeWhere((String key) => key.startsWith('$id/'));
    await _save();
    notifyListeners();
  }

  Future<void> movePack(int from, int to) async {
    if (from < 0 || from >= order.length) return;
    final int target = to.clamp(0, order.length - 1);
    final String id = order.removeAt(from);
    order.insert(target, id);
    await _save();
    notifyListeners();
  }

  Future<void> touchRecent(StickerItem item) async {
    if (_root == null) return;
    final String key = '${item.packId}/${item.id}';
    recents = <String>[key, ...recents.where((String value) => value != key)]
        .take(28)
        .toList();
    await _save();
    notifyListeners();
  }

  /// Fichier `.bluechatstickers` : un paquet prêt à envoyer.
  Future<Uint8List> exportPack(String id) async {
    final StickerPack? pack = packs[id];
    if (pack == null) throw const StickerException('Paquet introuvable.');
    final List<Map<String, dynamic>> items = <Map<String, dynamic>>[];
    for (final StickerItem item in pack.items) {
      final Uint8List bytes = item.asset
          ? (await rootBundle.load(item.path)).buffer.asUint8List()
          : await File(item.path).readAsBytes();
      items.add(<String, dynamic>{
        'id': item.id,
        'label': item.label,
        'data': base64Encode(bytes),
      });
    }
    final int cover = pack.cover == null ? 0 : pack.items.indexOf(pack.cover!);
    return Uint8List.fromList(
      utf8.encode(
        jsonEncode(<String, dynamic>{
          'format': 'bluechat-stickers',
          'v': 1,
          'name': pack.name,
          'cover': cover.clamp(0, items.length - 1),
          'items': items,
        }),
      ),
    );
  }

  /// Installe un paquet reçu. Un seul geste, aucun réseau.
  Future<StickerPack> importPack(Uint8List bytes) async {
    await load();
    Map<String, dynamic> data;
    try {
      data = jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>;
    } on Object {
      throw const StickerException('Ce fichier n\'est pas un paquet Bluechat.');
    }
    if (data['format'] != 'bluechat-stickers' || data['items'] is! List<dynamic>) {
      throw const StickerException('Ce fichier n\'est pas un paquet Bluechat.');
    }
    final String name = (data['name'] as String?)?.trim() ?? 'Paquet reçu';
    final String id = 'pack-${DateTime.now().microsecondsSinceEpoch}';
    final Directory dir = Directory('${_root!.path}/$id');
    await dir.create(recursive: true);
    final List<StickerItem> items = <StickerItem>[];
    for (final dynamic raw in data['items'] as List<dynamic>) {
      final Map<String, dynamic> row = raw as Map<String, dynamic>;
      Uint8List stickerBytes;
      try {
        stickerBytes = base64Decode((row['data'] as String?) ?? '');
      } on Object {
        continue;
      }
      if (stickerBytes.isEmpty) continue;
      if (!isWebp512(stickerBytes)) stickerBytes = stickerWebp(stickerBytes);
      final String stickerId = '${items.length}';
      final File file = File('${dir.path}/$stickerId.webp');
      await file.writeAsBytes(stickerBytes, flush: true);
      items.add(
        StickerItem(
          id: stickerId,
          path: file.path,
          label: (row['label'] as String?) ?? name,
          asset: false,
          packId: id,
        ),
      );
    }
    if (items.isEmpty) throw const StickerException('Le paquet est vide.');
    final int cover = (data['cover'] as num?)?.toInt() ?? 0;
    final StickerPack pack = StickerPack(
      id: id,
      name: name,
      items: items,
      builtIn: false,
      cover: items[cover.clamp(0, items.length - 1)],
    );
    packs[id] = pack;
    order.add(id);
    await _save();
    notifyListeners();
    return pack;
  }
}
