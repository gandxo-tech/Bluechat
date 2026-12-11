import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:image_picker/image_picker.dart';

import '../state/app_state.dart';
import 'models.dart';

class AttachmentTooLarge implements Exception {
  const AttachmentTooLarge(this.size);
  final int size;
}

class PickedAttachment {
  const PickedAttachment({
    required this.path,
    required this.name,
    required this.size,
    required this.kind,
  });

  final String path;
  final String name;
  final int size;
  final MessageKind kind;
}

/// Taille maximale d'une pièce jointe : le Bluetooth n'est pas un disque dur.
const int maxAttachmentBytes = 4 * 1024 * 1024;

String _stamp() => DateTime.now().millisecondsSinceEpoch.toString();

Future<PickedAttachment> _keepIsh(AppState state, String source, String name, MessageKind kind) async {
  final File file = File(source);
  final int size = await file.length();
  if (size > maxAttachmentBytes) throw AttachmentTooLarge(size);
  final String dir = await state.store.attachmentsDir();
  final String safe = name.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
  final String target = '$dir/${_stamp()}-$safe';
  await file.copy(target);
  return PickedAttachment(path: target, name: safe, size: size, kind: kind);
}

Future<PickedAttachment?> pickPhotoAttachment(AppState state, ImageSource source) async {
  final XFile? file = await ImagePicker().pickImage(
    source: source,
    maxWidth: 1600,
    maxHeight: 1600,
    imageQuality: 80,
  );
  if (file == null) return null;
  final String name = file.name.contains('.') ? file.name : 'photo-${_stamp()}.jpg';
  return _keepIsh(state, file.path, name, MessageKind.photo);
}

Future<PickedAttachment?> pickFileAttachment(AppState state) async {
  final List<PlatformFile> files = await FilePicker.pickFiles(type: FileType.any);
  final PlatformFile? file = files.firstOrNull;
  if (file == null || file.path == null) return null;
  return _keepIsh(state, file.path!, file.name, MessageKind.file);
}
