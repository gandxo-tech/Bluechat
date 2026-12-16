import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:cryptography/cryptography.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:path_provider/path_provider.dart';

import 'models.dart';

/// Tout reste sur l'appareil.
///
/// La clé maître (32 octets) est générée ici et gardée dans le magasin sécurisé
/// d'Android (Keystore). Le fichier de données est chiffré en AES-256-GCM :
/// aucun texte lisible ne touche le disque.
class LocalStore {
  LocalStore({FlutterSecureStorage? secureStorage})
    : _secure = secureStorage ??
          const FlutterSecureStorage(
            aOptions: AndroidOptions(),
          );

  static const String _keyName = 'bluechat.master.key.v1';
  static const String _dataFile = 'bluechat.bin';
  static const String _backupDir = 'backups';

  final FlutterSecureStorage _secure;
  final AesGcm _aead = AesGcm.with256bits();
  final Random _random = Random.secure();

  SecretKey? _key;
  Directory? _root;
  bool _ready = false;

  /// File d'écriture : les snapshots s'enchaînent, jamais en parallèle.
  Future<void> _queue = Future.value();

  bool get isReady => _ready;

  Directory get _documents {
    final Directory dir = _root ?? (throw StateError('stockage non initialisé'));
    return dir;
  }

  File get _dataPath => File('${_documents.path}/$_dataFile');
  File get _backupPath => File('${_documents.path}/$_dataFile.bak');
  File get _tempPath => File('${_documents.path}/$_dataFile.tmp');

  Directory get _backupsPath => Directory('${_documents.path}/$_backupDir');

  Future<void> init() async {
    if (_ready) return;
    _root = await getApplicationDocumentsDirectory();
    String? stored;
    try {
      stored = await _secure.read(key: _keyName);
    } on Object {
      stored = null;
    }
    if (stored == null) {
      final List<int> fresh = List<int>.generate(32, (_) => _random.nextInt(256));
      stored = base64Encode(fresh);
      try {
        await _secure.write(key: _keyName, value: stored);
      } on Object {
        // Keystore indisponible : on continue avec la clé en mémoire.
      }
    }
    try {
      _key = SecretKey(base64Decode(stored));
    } on Object {
      // Clé corrompue ou perdue : on régénère.
      final List<int> fresh = List<int>.generate(32, (_) => _random.nextInt(256));
      stored = base64Encode(fresh);
      try {
        await _secure.write(key: _keyName, value: stored);
      } on Object {
        // ignore
      }
      _key = SecretKey(base64Decode(stored));
    }
    _ready = true;
  }

  Future<Map<String, dynamic>?> readSnapshot() async {
    await init();
    final File file = _dataPath;
    if (!await file.exists()) return null;
    try {
      return await _readFile(file);
    } on Object {
      // Fichier principal illisible : on tente la sauvegarde .bak.
      if (await _backupPath.exists()) {
        try {
          final Map<String, dynamic>? data = await _readFile(_backupPath);
          if (data != null) {
            // Restaure la sauvegarde comme fichier principal.
            try {
              await _backupPath.copy(_dataPath.path);
            } on Object {
              // ignore
            }
            return data;
          }
        } on Object {
          // ignore
        }
      }
      throw StateError('Données illisibles : fichier corrompu');
    }
  }

  Future<Map<String, dynamic>> _readFile(File file) async {
    final Map<String, dynamic> envelope =
        jsonDecode(await file.readAsString()) as Map<String, dynamic>;
    final SecretBox box = SecretBox(
      base64Decode(envelope['c'] as String),
      nonce: base64Decode(envelope['n'] as String),
      mac: Mac(base64Decode(envelope['m'] as String)),
    );
    final List<int> clear = await _aead.decrypt(box, secretKey: _key!);
    return jsonDecode(utf8.decode(clear)) as Map<String, dynamic>;
  }

  Future<void> writeSnapshot(Map<String, dynamic> snapshot) async {
    final Future<void> previous = _queue;
    final Completer<void> completer = Completer<void>();
    _queue = completer.future;
    await previous;
    try {
      await init();
      final List<int> clear = utf8.encode(jsonEncode(snapshot));
      final SecretBox box = await _aead.encrypt(clear, secretKey: _key!);
      final Map<String, dynamic> envelope = <String, dynamic>{
        'v': 1,
        'n': base64Encode(box.nonce),
        'c': base64Encode(box.cipherText),
        'm': base64Encode(box.mac.bytes),
      };
      final File file = _dataPath;
      await file.parent.create(recursive: true);
      // Écriture atomique : on écrit dans un fichier temporaire, on garde
      // l'ancien fichier comme .bak, puis on remplace. Le .bak s'écrit dans
      // cette même section, jamais en parallèle.
      await _tempPath.writeAsString(jsonEncode(envelope), flush: true);
      if (await file.exists()) {
        try {
          await file.copy(_backupPath.path);
        } on Object {
          // ignore
        }
      }
      await _tempPath.rename(file.path);
      completer.complete();
    } catch (error) {
      completer.completeError(error);
      rethrow;
    }
  }

  /// Copie locale chiffrée (le contenu reste le même fichier scellé).
  Future<BackupEntry> createBackup() async {
    await init();
    final File source = _dataPath;
    if (!await source.exists()) {
      throw const FileSystemException('Aucune donnée à sauvegarder');
    }
    await _backupsPath.create(recursive: true);
    final DateTime now = DateTime.now();
    final String stamp = now
        .toIso8601String()
        .replaceAll(':', '-')
        .replaceAll('.', '-')
        .substring(0, 19);
    final File target = File('${_backupsPath.path}/bluechat-$stamp.bin');
    await source.copy(target.path);
    final int size = await target.length();
    return BackupEntry(path: target.path, createdAt: now, size: size);
  }

  Future<List<BackupEntry>> listBackups() async {
    await init();
    if (!await _backupsPath.exists()) return <BackupEntry>[];
    final List<BackupEntry> entries = <BackupEntry>[];
    await for (final FileSystemEntity entity in _backupsPath.list()) {
      if (entity is! File) continue;
      final FileStat stat = await entity.stat();
      entries.add(
        BackupEntry(
          path: entity.path,
          createdAt: stat.modified,
          size: stat.size,
        ),
      );
    }
    entries.sort((BackupEntry a, BackupEntry b) => b.createdAt.compareTo(a.createdAt));
    return entries;
  }

  Future<void> restoreBackup(String path) async {
    await init();
    final File source = File(path);
    if (!await source.exists()) {
      throw const FileSystemException('Sauvegarde introuvable');
    }
    await source.copy(_dataPath.path);
  }

  Future<void> deleteAll() async {
    await init();
    if (await _dataPath.exists()) await _dataPath.delete();
    if (await _backupsPath.exists()) await _backupsPath.delete(recursive: true);
    final Directory photos = Directory('${_documents.path}/photos');
    if (await photos.exists()) await photos.delete(recursive: true);
    await _secure.delete(key: _keyName);
    _key = null;
    _ready = false;
  }

  /// Dossier des pièces jointes (photos, fichiers, notes vocales).
  Future<String> attachmentsDir() async {
    await init();
    final Directory dir = Directory('${_documents.path}/files');
    await dir.create(recursive: true);
    return dir.path;
  }

  /// Garde la photo reçue d'un contact. Un seul fichier par contact : une
  /// nouvelle photo remplace l'ancienne, sans historique.
  Future<String> keepContactPhoto(String contactId, List<int> bytes) async {
    await init();
    final Directory photos = Directory('${_documents.path}/photos');
    await photos.create(recursive: true);
    final String safe = contactId.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_');
    final String name = 'contact-$safe.jpg';
    final File file = File('${photos.path}/$name');
    await file.writeAsBytes(bytes, flush: true);
    // Supprime les anciennes versions éventuelles de ce contact.
    await for (final FileSystemEntity entity in photos.list()) {
      if (entity is! File) continue;
      final String base = entity.uri.pathSegments.last;
      if (base == name) continue;
      if (base.startsWith('contact-$safe.')) await entity.delete();
    }
    return file.path;
  }

  /// Efface la photo gardée pour un contact.
  Future<void> forgetContactPhoto(String contactId) async {
    await init();
    final Directory photos = Directory('${_documents.path}/photos');
    if (!await photos.exists()) return;
    final String safe = contactId.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_');
    await for (final FileSystemEntity entity in photos.list()) {
      if (entity is! File) continue;
      final String base = entity.uri.pathSegments.last;
      if (base.startsWith('contact-$safe.')) await entity.delete();
    }
  }

  /// Copie la photo choisie dans le dossier privé de l'app et renvoie son chemin.
  Future<String> keepPhoto(List<int> bytes, String extension) async {
    await init();
    final Directory photos = Directory('${_documents.path}/photos');
    await photos.create(recursive: true);
    final String name = 'profil-${DateTime.now().millisecondsSinceEpoch}.$extension';
    final File file = File('${photos.path}/$name');
    await file.writeAsBytes(bytes, flush: true);
    return file.path;
  }
}
