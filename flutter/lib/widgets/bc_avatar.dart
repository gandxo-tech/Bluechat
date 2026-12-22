import 'dart:io';

import 'package:flutter/material.dart';

/// Avatar rond : photo si elle existe, sinon dégradé bleu et initiale.
class BcAvatar extends StatelessWidget {
  const BcAvatar({
    required this.pseudo,
    super.key,
    this.photoPath,
    this.size = 40,
  });

  final String pseudo;
  final String? photoPath;
  final double size;

  /// Quatre dégradés bleus, comme dans les maquettes.
  static const List<List<Color>> _gradients = <List<Color>>[
    <Color>[Color(0xFF3D7BFF), Color(0xFF1B4DE4)],
    <Color>[Color(0xFF2C5AD8), Color(0xFF132F8C)],
    <Color>[Color(0xFF5B8CFF), Color(0xFF2450C8)],
    <Color>[Color(0xFF4E6DD6), Color(0xFF1B3C9E)],
  ];

  /// Initiales : « Camille Laurent » donne « CL », « Awa » donne « A ».
  static String initialsFor(String pseudo) {
    final List<String> words = pseudo
        .trim()
        .split(RegExp(r'\s+'))
        .where((String word) => word.isNotEmpty)
        .toList();
    if (words.isEmpty) return '?';
    if (words.length == 1) {
      return words.first.characters.first.toUpperCase();
    }
    return (words.first.characters.first + words[1].characters.first)
        .toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final String? path = photoPath;
    final bool hasFile =
        path != null && path.isNotEmpty && File(path).existsSync();
    final int seed = pseudo.isEmpty
        ? 0
        : pseudo.codeUnits.fold<int>(0, (int sum, int unit) => sum + unit);
    final List<Color> colors = _gradients[seed % _gradients.length];

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: hasFile
            ? null
            : LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: colors,
              ),
        color: hasFile ? null : colors[1],
        image: hasFile
            ? DecorationImage(
                image: FileImage(File(path)),
                fit: BoxFit.cover,
              )
            : null,
      ),
      alignment: Alignment.center,
      child: hasFile
          ? null
          : Text(
              initialsFor(pseudo),
              style: TextStyle(
                fontSize: size * 0.40,
                fontWeight: FontWeight.w700,
                letterSpacing: 0,
                color: Colors.white,
              ),
            ),
    );
  }
}
