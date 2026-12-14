import 'dart:typed_data';

import 'package:image_picker/image_picker.dart';

import '../state/app_state.dart';
import 'avatar.dart';

/// Prend une photo (appareil ou galerie) et la garde dans le dossier privé.
/// Renvoie null si l'utilisateur annule.
Future<String?> pickAndKeepPhoto(AppState state, ImageSource source) async {
  final ImagePicker picker = ImagePicker();
  final XFile? file = await picker.pickImage(
    source: source,
    maxWidth: 1200,
    maxHeight: 1200,
    imageQuality: 85,
  );
  if (file == null) return null;
  final Uint8List raw = await file.readAsBytes();
  // Carré 512, JPEG sous 90 Ko : c'est cette version qui part aux autres.
  final Uint8List prepared = prepareAvatar(raw);
  return state.store.keepPhoto(prepared, 'jpg');
}
