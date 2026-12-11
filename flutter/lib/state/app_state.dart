import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';

import '../data/local_store.dart';
import '../data/models.dart';

class AppState extends ChangeNotifier {
  AppState(this.store);

  final LocalStore store;

  Profile? profile;
  BcVisibility visibility = BcVisibility.visible;
  List<ChatMessage> messages = <ChatMessage>[];
  List<BackupEntry> backups = <BackupEntry>[];
  bool busy = false;

  String? _salt;
  String? _hash;

  bool get hasCode => _hash != null;
  bool get hasProfile => profile != null;

  Future<void> load() async {
    await store.init();
    final Map<String, dynamic>? snapshot = await store.readSnapshot();
    if (snapshot != null) {
      final Map<String, dynamic>? rawProfile =
          snapshot['profile'] as Map<String, dynamic>?;
      if (rawProfile != null) profile = Profile.fromJson(rawProfile);
      visibility = BcVisibility.fromId(snapshot['visibility'] as String?);
      final Map<String, dynamic>? lock = snapshot['lock'] as Map<String, dynamic>?;
      _salt = lock?['salt'] as String?;
      _hash = lock?['hash'] as String?;
      final List<dynamic> rows =
          (snapshot['messages'] as List<dynamic>?) ?? <dynamic>[];
      messages = rows
          .map((dynamic row) => ChatMessage.fromJson(row as Map<String, dynamic>))
          .toList();
    }
    await refreshBackups();
    notifyListeners();
  }

  Map<String, dynamic> _snapshot() => <String, dynamic>{
    'v': 1,
    'profile': profile?.toJson(),
    'visibility': visibility.id,
    'lock': hasCode ? <String, dynamic>{'salt': _salt, 'hash': _hash} : null,
    'messages': messages.map((ChatMessage item) => item.toJson()).toList(),
  };

  Future<void> _persist() async {
    await store.writeSnapshot(_snapshot());
    notifyListeners();
  }

  Future<void> saveProfile(Profile next) async {
    profile = next;
    await _persist();
  }

  Future<void> setVisibility(BcVisibility value) async {
    visibility = value;
    await _persist();
  }

  /// Enregistre le profil et le code d'accès en une fois (fin d'inscription).
  Future<void> createProfile({
    required String pseudo,
    required String bio,
    String? photoPath,
  }) async {
    profile = Profile(
      pseudo: pseudo.trim(),
      bio: bio.trim(),
      photoPath: photoPath,
      createdAt: DateTime.now(),
    );
    await _persist();
  }

  String? _hashOf(String code) {
    final String? salt = _salt;
    if (salt == null) return null;
    return sha256.convert(utf8.encode('$salt:$code')).toString();
  }

  Future<void> setCode(String code) async {
    final Random random = Random.secure();
    _salt = List<int>.generate(16, (_) => random.nextInt(256))
        .map((int byte) => byte.toRadixString(16).padLeft(2, '0'))
        .join();
    _hash = _hashOf(code);
    await _persist();
  }

  Future<void> removeCode() async {
    _salt = null;
    _hash = null;
    await _persist();
  }

  bool checkCode(String code) {
    final String? expected = _hash;
    if (expected == null) return true;
    return _hashOf(code) == expected;
  }

  Future<void> addMessage(String text) async {
    final String clean = text.trim();
    if (clean.isEmpty) return;
    messages = <ChatMessage>[
      ...messages,
      ChatMessage(
        id: DateTime.now().microsecondsSinceEpoch.toString(),
        text: clean,
        at: DateTime.now(),
        outgoing: true,
        status: 'waiting',
      ),
    ];
    await _persist();
  }

  Future<void> refreshBackups() async {
    backups = await store.listBackups();
    notifyListeners();
  }

  Future<BackupEntry> createBackup() async {
    final BackupEntry entry = await store.createBackup();
    await refreshBackups();
    return entry;
  }

  Future<void> restoreBackup(BackupEntry entry) async {
    await store.restoreBackup(entry.path);
    final Map<String, dynamic>? snapshot = await store.readSnapshot();
    if (snapshot == null) {
      throw const FormatException('Sauvegarde illisible');
    }
    await load();
  }

  Future<void> wipe() async {
    await store.deleteAll();
    profile = null;
    visibility = BcVisibility.visible;
    messages = <ChatMessage>[];
    backups = <BackupEntry>[];
    _salt = null;
    _hash = null;
    await store.init();
    notifyListeners();
  }
}
