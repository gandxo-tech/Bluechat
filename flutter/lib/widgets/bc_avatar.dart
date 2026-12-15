import 'dart:io';

import 'package:flutter/material.dart';

import '../theme/bc_theme.dart';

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

  /// Deux lettres au plus : « Camille Laurent » donne « CL ».
  static String initialsFor(String pseudo) {
    final List<String> words = pseudo
        .trim()
        .split(RegExp(r'\s+'))
        .where((String word) => word.isNotEmpty)
        .toList();
    if (words.isEmpty) return '?';
    if (words.length == 1) {
      return words.first.characters.take(2).toString().toUpperCase();
    }
    return (words.first.characters.first + words[1].characters.first)
        .toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final String? path = photoPath;
    final bool hasFile =
        path != null && path.isNotEmpty && File(path).existsSync();

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: Bc.avatarBg,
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
                fontSize: size * 0.34,
                fontWeight: FontWeight.w600,
                letterSpacing: 0.2,
                color: Bc.avatarInk,
              ),
            ),
    );
  }
}
