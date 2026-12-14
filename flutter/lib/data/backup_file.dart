import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';

import 'bundle.dart';

/// Un fichier de sauvegarde illisible, abîmé, ou un mauvais mot de passe.
class BackupException implements Exception {
  const BackupException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Aperçu montré avant toute restauration.
class BackupPreview {
  const BackupPreview({
    required this.summary,
    required this.createdAt,
  });

  final BundleSummary summary;
  final DateTime? createdAt;
}

/// Fichier de sauvegarde chiffré par un mot de passe.
///
/// Le mot de passe passe par PBKDF2-HMAC-SHA256 (210 000 tours). Le contenu
/// est chiffré en AES-256-GCM. Sans le mot de passe, rien n'est lisible.
class BcBackupFile {
  const BcBackupFile._();

  static const String magic = 'bluechat-backup';
  static const int version = 1;
  static const int iterations = 210000;
  static const List<int> aad = <int>[
    98, 108, 117, 101, 99, 104, 97, 116, 47, 118, 49, 47, 98, 97, 99, 107,
    117, 112,
  ];

  static String fileName(DateTime now) =>
      'bluechat-${now.year}-${_two(now.month)}-${_two(now.day)}.bluechat';

  static String _two(int value) => value.toString().padLeft(2, '0');

  static Future<Uint8List> encrypt(
    Map<String, dynamic> bundle,
    String password,
  ) async {
    final List<int> salt = _randomBytes(16);
    final SecretKey key = await _derive(password, salt);
    final SecretBox box = await AesGcm.with256bits().encrypt(
      utf8.encode(jsonEncode(bundle)),
      secretKey: key,
      aad: aad,
    );
    final Map<String, dynamic> envelope = <String, dynamic>{
      'magic': magic,
      'v': version,
      'kdf': 'pbkdf2-sha256',
      'iter': iterations,
      'salt': base64Encode(salt),
      'n': base64Encode(box.nonce),
      'c': base64Encode(box.cipherText),
      'm': base64Encode(box.mac.bytes),
    };
    return Uint8List.fromList(utf8.encode(jsonEncode(envelope)));
  }

  /// Vérifie le mot de passe et renvoie le contenu. Ne touche à rien d'autre.
  static Future<Map<String, dynamic>> decrypt(
    Uint8List bytes,
    String password,
  ) async {
    final Map<String, dynamic> envelope = _readEnvelope(bytes);
    final int rounds = (envelope['iter'] as num?)?.toInt() ?? iterations;
    final SecretKey key = await _derive(
      password,
      base64Decode(envelope['salt'] as String),
      iterations: rounds,
    );
    try {
      final SecretBox box = SecretBox(
        base64Decode(envelope['c'] as String),
        nonce: base64Decode(envelope['n'] as String),
        mac: Mac(base64Decode(envelope['m'] as String)),
      );
      final List<int> clear = await AesGcm.with256bits().decrypt(
        box,
        secretKey: key,
        aad: aad,
      );
      final dynamic decoded = jsonDecode(utf8.decode(clear));
      if (decoded is! Map<String, dynamic>) {
        throw const BackupException('Fichier abîmé : contenu inattendu.');
      }
      return decoded;
    } on BackupException {
      rethrow;
    } on Object {
      throw const BackupException(
        'Mot de passe incorrect. Aucune donnée n\'a été touchée.',
      );
    }
  }

  static Future<BackupPreview> inspect(
    Uint8List bytes,
    String password,
  ) async {
    final Map<String, dynamic> bundle = await decrypt(bytes, password);
    final BundleSummary summary = BundleSummary.of(bundle);
    return BackupPreview(summary: summary, createdAt: summary.createdAt);
  }

  static Map<String, dynamic> _readEnvelope(Uint8List bytes) {
    if (bytes.isEmpty) {
      throw const BackupException('Fichier vide ou incomplet.');
    }
    dynamic decoded;
    try {
      decoded = jsonDecode(utf8.decode(bytes));
    } on Object {
      throw const BackupException(
        'Fichier abîmé : ce n\'est pas une sauvegarde Bluechat.',
      );
    }
    if (decoded is! Map<String, dynamic> || decoded['magic'] != magic) {
      throw const BackupException(
        'Fichier abîmé : ce n\'est pas une sauvegarde Bluechat.',
      );
    }
    if ((decoded['v'] as num?)?.toInt() != version) {
      throw const BackupException(
        'Sauvegarde trop récente pour cette version de Bluechat.',
      );
    }
    for (final String field in <String>['salt', 'n', 'c', 'm']) {
      if (decoded[field] is! String || (decoded[field] as String).isEmpty) {
        throw const BackupException('Fichier abîmé : il manque une partie.');
      }
    }
    return decoded;
  }

  static Future<SecretKey> _derive(
    String password,
    List<int> salt, {
    int iterations = iterations,
  }) {
    return Pbkdf2(
      macAlgorithm: Hmac.sha256(),
      iterations: iterations,
      bits: 256,
    ).deriveKey(
      secretKey: SecretKey(utf8.encode(password)),
      nonce: salt,
    );
  }

  static List<int> _randomBytes(int length) {
    final Random random = Random.secure();
    return List<int>.generate(length, (_) => random.nextInt(256));
  }

  /// Solidité du mot de passe, de 0 (vide) à 4 (fort).
  static int strength(String password) {
    if (password.isEmpty) return 0;
    int score = 0;
    if (password.length >= 8) score += 1;
    if (password.length >= 12) score += 1;
    if (RegExp(r'[A-Z]').hasMatch(password) &&
        RegExp(r'[a-z]').hasMatch(password)) {
      score += 1;
    }
    if (RegExp(r'[0-9]').hasMatch(password) ||
        RegExp(r'[^A-Za-z0-9]').hasMatch(password)) {
      score += 1;
    }
    if (password.length < 6) score = score.clamp(0, 1);
    return score.clamp(0, 4);
  }

  static String strengthLabel(int score) => switch (score) {
    0 => 'Trop court',
    1 => 'Faible',
    2 => 'Moyen',
    3 => 'Solide',
    _ => 'Fort',
  };
}
