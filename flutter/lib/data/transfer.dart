import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';

import 'bundle.dart';

/// Ce qu'on envoie : tout, ou seulement les discussions.
enum TransferScope {
  all(
    'Tout, avec les photos et les notes vocales',
    'Profil, contacts, salons, messages et pièces jointes.',
  ),
  discussions(
    'Discussions seulement',
    'Les messages texte, contacts et salons. Sans les pièces jointes.',
  );

  const TransferScope(this.label, this.description);

  final String label;
  final String description;
}

/// Code à 6 chiffres affiché par le téléphone qui reçoit.
class TransferCode {
  const TransferCode._();

  static String generate([Random? random]) {
    final Random source = random ?? Random.secure();
    return List<int>.generate(6, (_) => source.nextInt(10)).join();
  }

  static String normalize(String input) {
    final String digits = input.replaceAll(RegExp(r'[^0-9]'), '');
    return digits.length > 6 ? digits.substring(0, 6) : digits;
  }

  static bool isValid(String value) => RegExp(r'^[0-9]{6}$').hasMatch(value);

  static String advertisingName(String code) => 'Bluechat-$code';

  /// Retrouve le code dans un nom d'appareil, sans accepter autre chose.
  static String? codeFromName(String name) {
    final RegExpMatch? match = RegExp(r'([0-9]{6})$').firstMatch(name.trim());
    return match?.group(1);
  }
}

/// Première étape du transfert : chacun envoie sa clé publique éphémère.
class TransferHandshake {
  TransferHandshake._(this._pair, this.publicKeyBase64);

  final SimpleKeyPair _pair;
  final String publicKeyBase64;

  static Future<TransferHandshake> create() async {
    final SimpleKeyPair pair = await X25519().newKeyPair();
    final SimplePublicKey public = await pair.extractPublicKey();
    return TransferHandshake._(pair, base64Encode(public.bytes));
  }

  /// Dérive la même clé des deux côtés, quel que soit l'ordre des clés.
  Future<TransferCipher> finish(String peerPublicKey) async {
    final SimplePublicKey peer = SimplePublicKey(
      base64Decode(peerPublicKey),
      type: KeyPairType.x25519,
    );
    final SecretKey shared = await X25519().sharedSecretKey(
      keyPair: _pair,
      remotePublicKey: peer,
    );
    final List<String> names = <String>[publicKeyBase64, peerPublicKey]..sort();
    final SecretKey key = await Hkdf(hmac: Hmac.sha256(), outputLength: 32)
        .deriveKey(
          secretKey: shared,
          nonce: utf8.encode(names.join('|')),
          info: utf8.encode('bluechat/v1/transfer'),
        );
    return TransferCipher._(key);
  }
}

/// Clé de session du transfert : jamais envoyée telle quelle.
class TransferCipher {
  TransferCipher._(this._key);

  final SecretKey _key;

  static const List<int> _aad = <int>[
    98, 108, 117, 101, 99, 104, 97, 116, 47, 118, 49, 47, 116, 114, 97, 110,
    115, 102, 101, 114,
  ];

  Future<Map<String, dynamic>> open(String frame) async {
    try {
      final Map<String, dynamic> envelope =
          jsonDecode(frame) as Map<String, dynamic>;
      final SecretBox box = SecretBox(
        base64Decode(envelope['c'] as String),
        nonce: base64Decode(envelope['n'] as String),
        mac: Mac(base64Decode(envelope['m'] as String)),
      );
      final List<int> clear = await AesGcm.with256bits().decrypt(
        box,
        secretKey: _key,
        aad: _aad,
      );
      return jsonDecode(utf8.decode(clear)) as Map<String, dynamic>;
    } on Object {
      throw const FormatException('Bloc de transfert illisible');
    }
  }

  Future<String> seal(Map<String, dynamic> payload) async {
    final SecretBox box = await AesGcm.with256bits().encrypt(
      utf8.encode(jsonEncode(payload)),
      secretKey: _key,
      aad: _aad,
    );
    return jsonEncode(<String, dynamic>{
      'n': base64Encode(box.nonce),
      'c': base64Encode(box.cipherText),
      'm': base64Encode(box.mac.bytes),
    });
  }
}

/// Reçoit les discussions une par une, en mémoire seulement.
///
/// Tant que le total n'est pas atteint, rien n'est écrit : un transfert coupé
/// ne laisse jamais le téléphone à moitié rempli.
class TransferInbox {
  Map<String, dynamic>? meta;
  final Map<int, Map<String, dynamic>> _parts = <int, Map<String, dynamic>>{};
  final Map<String, String> _partial = <String, String>{};

  int get received => _parts.length;

  void begin(Map<String, dynamic> header) {
    meta = <String, dynamic>{
      'profile': header['profile'],
      'visibility': header['visibility'],
      'contacts': header['contacts'],
      'rooms': header['rooms'],
      'prefs': header['prefs'],
      'createdAt': header['createdAt'],
    };
  }

  /// Reçoit un morceau. Renvoie vrai quand la discussion [index] est complète.
  bool addChunk(int index, int seq, bool last, String data) {
    if (last) {
      _partial['$index:$seq'] = data;
      final BytesBuilder buffer = BytesBuilder();
      int cursor = 0;
      while (_partial.containsKey('$index:$cursor')) {
        buffer.add(base64Decode(_partial.remove('$index:$cursor')!));
        cursor += 1;
      }
      if (cursor != seq + 1) {
        // Il manque un morceau : on garde et on attend la reprise.
        return false;
      }
      final dynamic decoded = jsonDecode(utf8.decode(buffer.takeBytes()));
      if (decoded is! Map<String, dynamic>) return false;
      _parts[index] = decoded;
      return true;
    }
    _partial['$index:$seq'] = data;
    return false;
  }

  /// Le paquet complet, ou null si des discussions manquent.
  Map<String, dynamic>? finish(int total) {
    if (meta == null || _parts.length != total) return null;
    final List<Map<String, dynamic>> conversations = <Map<String, dynamic>>[
      for (int i = 0; i < total; i++)
        if (_parts[i] != null) _parts[i]!,
    ];
    return assembleBundle(meta!, conversations, total: total);
  }
}

/// Réception en cours : ne rend les données qu'au dernier morceau.
class TransferSessionState {
  TransferSessionState({required this.total, required this.scope});

  final int total;
  final TransferScope scope;
  int done = 0;
  bool finished = false;

  double get progress => total == 0 ? 0 : (done / total).clamp(0, 1);
  int get remaining => (total - done).clamp(0, total);
}

/// Construit le nom du fichier et l'aperçu d'un paquet.
BundleSummary summaryOf(Map<String, dynamic> bundle) => BundleSummary.of(bundle);
