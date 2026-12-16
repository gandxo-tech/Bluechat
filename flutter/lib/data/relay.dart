import 'dart:convert';

import 'package:crypto/crypto.dart' as hashing;
import 'package:cryptography/cryptography.dart';

/// Enveloppe de relais : chiffrée pour le destinataire seul.
///
/// Un téléphone qui relaie ne voit que l'identifiant du destinataire, le
/// nombre de sauts restants et la liste des appareils déjà traversés.
class RelayEnvelope {
  const RelayEnvelope({
    required this.id,
    required this.to,
    required this.from,
    required this.fromPub,
    required this.fromName,
    required this.epk,
    required this.hops,
    required this.path,
    required this.at,
    required this.box,
  });

  static const int maxHops = 5;

  final String id;
  final String to;
  final String from;
  final String fromPub;
  final String fromName;
  final String epk;
  final int hops;
  final List<String> path;
  final int at;
  final SecretBox box;

  RelayEnvelope next(RelayEnvelope current, String phoneId) {
    return RelayEnvelope(
      id: current.id,
      to: current.to,
      from: current.from,
      fromPub: current.fromPub,
      fromName: current.fromName,
      epk: current.epk,
      hops: current.hops - 1,
      path: <String>[...current.path, phoneId],
      at: current.at,
      box: current.box,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'k': 'relay',
    'v': 1,
    'id': id,
    'to': to,
    'from': from,
    'fromPub': fromPub,
    'fromName': fromName,
    'epk': epk,
    'hops': hops,
    'path': path,
    'at': at,
    'n': base64Encode(box.nonce),
    'c': base64Encode(box.cipherText),
    'm': base64Encode(box.mac.bytes),
  };

  static RelayEnvelope? fromJson(Map<String, dynamic> json) {
    try {
      return RelayEnvelope(
        id: json['id'] as String,
        to: json['to'] as String,
        from: json['from'] as String,
        fromPub: json['fromPub'] as String,
        fromName: (json['fromName'] as String?) ?? 'Contact Bluechat',
        epk: json['epk'] as String,
        hops: (json['hops'] as num).toInt(),
        path: (json['path'] as List<dynamic>)
            .map((dynamic item) => item as String)
            .toList(),
        at: (json['at'] as num).toInt(),
        box: SecretBox(
          base64Decode(json['c'] as String),
          nonce: base64Decode(json['n'] as String),
          mac: Mac(base64Decode(json['m'] as String)),
        ),
      );
    } on Object {
      return null;
    }
  }
}

List<int> relayAad(RelayEnvelope envelope) => utf8.encode(
  'bluechat/v1/relay/${envelope.from}/${envelope.to}/${envelope.id}',
);

Future<String> _ephemeralPublicBase64(SimpleKeyPair pair) async {
  final SimplePublicKey pub = await pair.extractPublicKey();
  return base64Encode(pub.bytes);
}

Future<SecretKey> _relayKey({
  required SimpleKeyPair mine,
  required String peerPublicBase64,
  required String from,
  required String to,
}) async {
  final SecretKey shared = await X25519().sharedSecretKey(
    keyPair: mine,
    remotePublicKey: SimplePublicKey(
      base64Decode(peerPublicBase64),
      type: KeyPairType.x25519,
    ),
  );
  return Hkdf(hmac: Hmac.sha256(), outputLength: 32).deriveKey(
    secretKey: shared,
    nonce: const <int>[],
    info: utf8.encode('bluechat/v1/relay/$from/$to'),
  );
}

/// Scelle le contenu pour le destinataire. La clé de relais est dérivée par
/// ECDH entre la clé privée d'identité de l'expéditeur et la clé publique du
/// destinataire : le destinataire recalcule avec sa privée et fromPub et
/// authentifie ainsi from et fromPub.
Future<RelayEnvelope> buildRelayEnvelope({
  required SimpleKeyPair senderIdentity,
  required List<int> senderPublic,
  required String senderName,
  required String from,
  required String to,
  required String recipientPublicBase64,
  required String messageId,
  required Map<String, dynamic> payload,
  int hops = RelayEnvelope.maxHops,
  List<String> path = const <String>[],
  int? at,
}) async {
  final SecretKey key = await _relayKey(
    mine: senderIdentity,
    peerPublicBase64: recipientPublicBase64,
    from: from,
    to: to,
  );
  final int stamp = at ?? DateTime.now().millisecondsSinceEpoch;
  final RelayEnvelope skeleton = RelayEnvelope(
    id: messageId,
    to: to,
    from: from,
    fromPub: base64Encode(senderPublic),
    fromName: senderName,
    epk: base64Encode(senderPublic),
    hops: hops,
    path: path.isEmpty ? <String>[from] : path,
    at: stamp,
    box: SecretBox(const <int>[], nonce: const <int>[], mac: Mac(const <int>[])),
  );
  final SecretBox box = await AesGcm.with256bits().encrypt(
    utf8.encode(jsonEncode(payload)),
    secretKey: key,
    aad: relayAad(skeleton),
  );
  return RelayEnvelope(
    id: skeleton.id,
    to: skeleton.to,
    from: skeleton.from,
    fromPub: skeleton.fromPub,
    fromName: skeleton.fromName,
    epk: skeleton.epk,
    hops: skeleton.hops,
    path: skeleton.path,
    at: skeleton.at,
    box: box,
  );
}

/// Ouvre une enveloppe avec la clé privée du destinataire.
/// Renvoie null si l'enveloppe n'est pas pour ce téléphone ou est illisible.
String _contactIdForRelay(List<int> publicKey) =>
    hashing.sha256.convert(publicKey).toString().substring(0, 16);

Future<Map<String, dynamic>?> openRelayEnvelope({
  required SimpleKeyPair identity,
  required RelayEnvelope envelope,
  required String myContactId,
}) async {
  if (envelope.to != myContactId) return null;
  // Vérifie que fromPub correspond bien à from : empêche l'usurpation.
  try {
    if (_contactIdForRelay(base64Decode(envelope.fromPub)) != envelope.from) {
      return null;
    }
  } on Object {
    return null;
  }
  try {
    final SecretKey key = await _relayKey(
      mine: identity,
      peerPublicBase64: envelope.epk,
      from: envelope.from,
      to: envelope.to,
    );
    final List<int> clear = await AesGcm.with256bits().decrypt(
      envelope.box,
      secretKey: key,
      aad: relayAad(envelope),
    );
    return jsonDecode(utf8.decode(clear)) as Map<String, dynamic>;
  } on Object {
    return null;
  }
}

/// Une enveloppe peut-elle encore avancer ?
bool canForwardRelay(RelayEnvelope envelope, String myContactId) {
  if (envelope.to == myContactId) return false;
  if (envelope.hops <= 0) return false;
  return !envelope.path.contains(myContactId);
}

bool relayAlreadySeen(
  RelayEnvelope envelope,
  Set<String> seenIds,
  String myContactId,
) {
  return seenIds.contains(envelope.id) || envelope.path.contains(myContactId);
}

/// Retire les enveloppes plus vieilles que [days] jours.
int purgeRelayQueue(Map<String, Map<String, dynamic>> queue, {int days = 7}) {
  final DateTime limit = DateTime.now().subtract(Duration(days: days));
  final List<String> old = <String>[];
  for (final MapEntry<String, Map<String, dynamic>> entry in queue.entries) {
    final Map<String, dynamic>? env = entry.value['env'] as Map<String, dynamic>?;
    final RelayEnvelope? parsed = env == null ? null : RelayEnvelope.fromJson(env);
    final DateTime at = parsed == null
        ? DateTime.fromMillisecondsSinceEpoch(0)
        : DateTime.fromMillisecondsSinceEpoch(parsed.at);
    if (at.isBefore(limit)) old.add(entry.key);
  }
  for (final String id in old) {
    queue.remove(id);
  }
  return old.length;
}
