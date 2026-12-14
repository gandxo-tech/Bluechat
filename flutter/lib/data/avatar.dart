import 'dart:typed_data';

import 'package:image/image.dart' as img;

/// Côté de l'avatar de profil, en pixels.
const int avatarSide = 512;

/// Poids maximal d'une photo de profil envoyée aux autres appareils.
const int avatarMaxBytes = 90 * 1024;

/// Réduit une photo de profil : carré centré de 512 pixels, en JPEG.
///
/// La qualité baisse par paliers jusqu'à passer sous [avatarMaxBytes], pour ne
/// pas gonfler l'échange Bluetooth.
Uint8List prepareAvatar(List<int> bytes) {
  final img.Image? source = img.decodeImage(Uint8List.fromList(bytes));
  if (source == null) {
    throw const FormatException('Photo illisible');
  }
  final int side = source.width < source.height ? source.width : source.height;
  final img.Image square = img.copyCrop(
    source,
    x: (source.width - side) ~/ 2,
    y: (source.height - side) ~/ 2,
    width: side,
    height: side,
  );
  img.Image avatar = img.copyResize(
    square,
    width: avatarSide,
    height: avatarSide,
    interpolation: img.Interpolation.average,
  );
  for (final int quality in <int>[82, 72, 62, 52, 42]) {
    final Uint8List encoded = img.encodeJpg(avatar, quality: quality);
    if (encoded.length <= avatarMaxBytes) return encoded;
  }
  // Dernier recours : une image plus petite, toujours sous la limite.
  avatar = img.copyResize(
    square,
    width: 320,
    height: 320,
    interpolation: img.Interpolation.average,
  );
  for (final int quality in <int>[52, 42, 32, 24]) {
    final Uint8List encoded = img.encodeJpg(avatar, quality: quality);
    if (encoded.length <= avatarMaxBytes) return encoded;
  }
  return img.encodeJpg(avatar, quality: 20);
}
