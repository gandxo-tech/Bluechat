import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../state/app_state.dart';

void _paintGlyph(Canvas canvas, String char, double size, Offset at) {
  final TextPainter painter = TextPainter(
    text: TextSpan(
      text: char,
      style: TextStyle(fontSize: size, height: 1),
    ),
    textDirection: TextDirection.ltr,
  )..layout();
  painter.paint(canvas, at);
}

/// Dessine un autocollant avec deux émojis, sans service en ligne.
///
/// L'image est un PNG carré gardé dans le dossier privé de l'application,
/// puis envoyée comme une photo normale.
Future<String> renderEmojiSticker(
  AppState state,
  String first,
  String second,
) async {
  const double side = 512;
  final ui.PictureRecorder recorder = ui.PictureRecorder();
  final Canvas canvas = Canvas(recorder, const Rect.fromLTWH(0, 0, side, side));

  final RRect card = RRect.fromRectAndRadius(
    const Rect.fromLTWH(18, 18, side - 36, side - 36),
    const Radius.circular(104),
  );
  canvas.drawRRect(card, Paint()..color = const Color(0xFFF3F6FC));
  canvas.drawRRect(
    card,
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 10
      ..color = const Color(0xFF1D4ED8),
  );

  _paintGlyph(canvas, first, 300, const Offset(46, 62));
  _paintGlyph(canvas, second, 240, const Offset(226, 236));

  final ui.Image image = await recorder.endRecording().toImage(
    side.toInt(),
    side.toInt(),
  );
  final ByteData? data = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  if (data == null) {
    throw StateError('autocollant illisible');
  }
  final String dir = await state.store.attachmentsDir();
  final String path =
      '$dir/autocollant-${DateTime.now().microsecondsSinceEpoch}.png';
  final File file = File(path);
  await file.writeAsBytes(data.buffer.asUint8List(), flush: true);
  return path;
}
