import 'package:image_picker/image_picker.dart';

import '../state/app_state.dart';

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
  final List<int> bytes = await file.readAsBytes();
  final String name = file.name;
  final int dot = name.lastIndexOf('.');
  final String extension = dot >= 0 && dot < name.length - 1
      ? name.substring(dot + 1).toLowerCase()
      : 'jpg';
  return state.store.keepPhoto(bytes, extension);
}
