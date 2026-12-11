import 'dart:io';

import 'package:flutter/material.dart';

import '../theme/bc_theme.dart';

class BcAvatar extends StatelessWidget {
  const BcAvatar({
    required this.pseudo,
    super.key,
    this.photoPath,
    this.size = 72,
  });

  final String pseudo;
  final String? photoPath;
  final double size;

  @override
  Widget build(BuildContext context) {
    final String? path = photoPath;
    final bool hasFile = path != null && path.isNotEmpty && File(path).existsSync();

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: Bc.surfaceSoft,
        border: Border.all(color: Bc.line, width: 1.2),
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
              pseudo.isEmpty ? '?' : pseudo.characters.first.toUpperCase(),
              style: TextStyle(
                fontSize: size * 0.36,
                fontWeight: FontWeight.w800,
                color: Bc.blueSoft,
              ),
            ),
    );
  }
}
