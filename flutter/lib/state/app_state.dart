import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart' as hashing;
import 'package:cryptography/cryptography.dart';
import 'package:flutter/foundation.dart';

import '../data/local_store.dart';
import '../data/models.dart';
import '../nearby/mesh.dart';
import '../nearby/nearby_transport.dart';

/// État de l'application et protocole de bout en bout.
///
/// À l'appairage, chaque appareil envoie sa clé publique X25519. La clé de
/// session est dérivée en local (ECDH + HKDF) et reste sur l'appareil : aucun
/// mot de passe, aucune clé qui circule en clair.
class AppState extends ChangeNotifier {
  AppState(this.store, {NearbyTransport? transport}) {
    mesh = MeshController(transport ?? AndroidNearbyTransport())..attach(this);
    mesh.addListener(_onMesh);
  }

  final LocalStore store;
  late final MeshController mesh;

  Profile? profile;
  BcVisibility visibility = BcVisibility.visible;
  List<ChatMessage> messages = <ChatMessage>[];
  Map<String, NearbyContact> contacts = <String, NearbyContact>{};
  List<BackupEntry> backups = <BackupEntry>[];
  bool busy = false;

  /// Dernier incident du protocole, affiché dans le diagnostic.
  String? wireNotice;

  String? _salt;
  String? _hash;

  Uint8List? _publicKey;
  SimpleKeyPair? _identity;
  final Map<String, String> _endpointContacts = <String, String>{};
  final Map<String, SecretKey> _sessionKeys = <String, SecretKey>{};

  bool get hasCode => _hash != null;
  bool get hasProfile => profile != null;

  /// Empreinte courte de mon identité, montrée au diagnostic.
  String? get myFingerprint {
    final Uint8List? pub = _publicKey;
    if (pub == null) return null;
    return _fingerprint(pub);
  }

  void _onMesh() => notifyListeners();

  Future<void> load() async {
    await store.init();
    final Map<String, dynamic>? snapshot = await store.readSnapshot();
    if (snapshot != null) {
      final Map<String, dynamic>? rawProfile = snapshot['profile'] as Map<String, dynamic>?;
      if (rawProfile != null) profile = Profile.fromJson(rawProfile);
      visibility = BcVisibility.fromId(snapshot['visibility'] as String?);
      final Map<String, dynamic>? lock = snapshot['lock'] as Map<String, dynamic>?;
      _salt = lock?['salt'] as String?;
      _hash = lock?['hash'] as String?;
      final List<dynamic> rows = (snapshot['messages'] as List<dynamic>?) ?? <dynamic>[];
      messages = rows
          .map((dynamic row) => ChatMessage.fromJson(row as Map<String, dynamic>))
          .toList();
      final List<dynamic> people = (snapshot['contacts'] as List<dynamic>?) ?? <dynamic>[];
      contacts = <String, NearbyContact>{
        for (final dynamic row in people)
          (row as Map<String, dynamic>)['id'] as String: NearbyContact.fromJson(row),
      };
      final Map<String, dynamic>? identity = snapshot['identity'] as Map<String, dynamic>?;
      if (identity?['seed'] is String) {
        await _restoreIdentity(base64Decode(identity!['seed'] as String));
      }
    }
    await refreshBackups();
    notifyListeners();
  }

  Map<String, dynamic> _snapshot() => <String, dynamic>{
    'v': 2,
    'profile': profile?.toJson(),
    'visibility': visibility.id,
    'lock': hasCode ? <String, dynamic>{'salt': _salt, 'hash': _hash} : null,
    'messages': messages.map((ChatMessage item) => item.toJson()).toList(),
    'contacts': contacts.values.map((NearbyContact item) => item.toJson()).toList(),
    'identity': _identity == null
        ? null
        : <String, dynamic>{
            'seed': base64Encode(_identitySeed!),
            'pub': base64Encode(_publicKey!),
          },
  };

  Uint8List? _identitySeed;

  Future<void> _persist() async {
    await store.writeSnapshot(_snapshot());
    notifyListeners();
  }

  // ---------------------------------------------------------------------------
  // Profil et code d'accès
  // ---------------------------------------------------------------------------

  Future<void> saveProfile(Profile next) async {
    profile = next;
    await _persist();
  }

  Future<void> setVisibility(BcVisibility value) async {
    visibility = value;
    await _persist();
  }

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
    await _ensureIdentity();
    await _persist();
  }

  String? _hashOf(String code) {
    final String? salt = _salt;
    if (salt == null) return null;
    return hashing.sha256.convert(utf8.encode('$salt:$code')).toString();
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

  // ---------------------------------------------------------------------------
  // Identité et clés
  // ---------------------------------------------------------------------------

  static String _fingerprint(List<int> bytes) =>
      hashing.sha256.convert(bytes).toString().substring(0, 12).toUpperCase();

  static String contactIdFor(List<int> publicKey) =>
      hashing.sha256.convert(publicKey).toString().substring(0, 16);

  Future<void> _ensureIdentity() async {
    if (_identity != null) return;
    final X25519 algorithm = X25519();
    final SimpleKeyPair pair = await algorithm.newKeyPair();
    final List<int> seed = await pair.extractPrivateKeyBytes();
    await _restoreIdentity(Uint8List.fromList(seed));
  }

  Future<void> _restoreIdentity(Uint8List seed) async {
    final SimpleKeyPair pair = await X25519().newKeyPairFromSeed(seed);
    final SimplePublicKey public = await pair.extractPublicKey();
    _identity = pair;
    _identitySeed = seed;
    _publicKey = Uint8List.fromList(public.bytes);
  }

  Future<SecretKey> _sessionKey(NearbyContact contact) async {
    final SecretKey? cached = _sessionKeys[contact.id];
    if (cached != null) return cached;
    await _ensureIdentity();
    final SimplePublicKey peer = SimplePublicKey(
      base64Decode(contact.publicKey),
      type: KeyPairType.x25519,
    );
    final SecretKey shared = await X25519().sharedSecretKey(
      keyPair: _identity!,
      remotePublicKey: peer,
    );
    final SecretKey derived = await Hkdf(hmac: Hmac.sha256(), outputLength: 32).deriveKey(
      secretKey: shared,
      nonce: const <int>[],
      info: utf8.encode('bluechat/v1/session'),
    );
    _sessionKeys[contact.id] = derived;
    return derived;
  }

  /// Donnée associée stable des deux côtés : les deux identifiants de contact,
  /// triés. Chaque appareil calcule le même texte.
  List<int> _aadFor(String contactId) {
    final List<String> ids = <String>[contactId, contactIdFor(_publicKey!)];
    ids.sort();
    return utf8.encode('bluechat/v1/${ids.join('-')}');
  }

  Future<String> _seal(String contactId, Map<String, dynamic> payload) async {
    final SecretKey key = await _sessionKey(contacts[contactId]!);
    final SecretBox box = await AesGcm.with256bits().encrypt(
      utf8.encode(jsonEncode(payload)),
      secretKey: key,
      aad: _aadFor(contactId),
    );
    return jsonEncode(<String, dynamic>{
      'v': 1,
      'n': base64Encode(box.nonce),
      'c': base64Encode(box.cipherText),
      'm': base64Encode(box.mac.bytes),
    });
  }

  Future<Map<String, dynamic>?> _open(String contactId, Map<String, dynamic> envelope) async {
    try {
      final NearbyContact? contact = contacts[contactId];
      if (contact == null) return null;
      final SecretKey key = await _sessionKey(contact);
      final SecretBox box = SecretBox(
        base64Decode(envelope['c'] as String),
        nonce: base64Decode(envelope['n'] as String),
        mac: Mac(base64Decode(envelope['m'] as String)),
      );
      final List<int> clear = await AesGcm.with256bits().decrypt(
        box,
        secretKey: key,
        aad: _aadFor(contactId),
      );
      return jsonDecode(utf8.decode(clear)) as Map<String, dynamic>;
    } on Object catch (error) {
      wireNotice = 'Message illisible : $error';
      notifyListeners();
      return null;
    }
  }

  // ---------------------------------------------------------------------------
  // Bluetooth : signaux de la couche de transport
  // ---------------------------------------------------------------------------

  Future<void> startNearby() async {
    await _ensureIdentity();
    await mesh.start();
  }

  Future<void> stopNearby() => mesh.stop();

  Future<void> onTransportConnected(String endpointId) async {
    await _sendHello(endpointId);
  }

  void onTransportDisconnected(String endpointId) {
    _endpointContacts.remove(endpointId);
    notifyListeners();
  }

  Future<void> _sendHello(String endpointId, {bool reply = false}) async {
    await _ensureIdentity();
    final String hello = jsonEncode(<String, dynamic>{
      'v': 1,
      'k': 'hello',
      'name': profile?.pseudo ?? 'Bluechat',
      'pub': base64Encode(_publicKey!),
      'reply': reply,
    });
    await mesh.sendTo(endpointId, Uint8List.fromList(utf8.encode(hello)));
  }

  Future<void> onTransportPayload(String endpointId, Uint8List bytes) async {
    Map<String, dynamic>? envelope;
    try {
      envelope = jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>;
    } on Object {
      wireNotice = 'Bloc reçu illisible.';
      notifyListeners();
      return;
    }

    if (envelope['k'] == 'hello') {
      await _handleHello(endpointId, envelope);
      return;
    }

    final String? contactId = _endpointContacts[endpointId];
    if (contactId == null) {
      wireNotice = 'Message reçu sans clé partagée : appairage incomplet.';
      notifyListeners();
      return;
    }

    final Map<String, dynamic>? inner = await _open(contactId, envelope);
    if (inner == null) return;

    switch (inner['t']) {
      case 'msg':
        await _handleIncomingText(endpointId, contactId, inner);
      case 'ack':
        await _handleAck(inner);
      default:
        wireNotice = 'Type de message inconnu : ${inner['t']}';
        notifyListeners();
    }
  }

  Future<void> _handleHello(String endpointId, Map<String, dynamic> hello) async {
    final String? pubB64 = hello['pub'] as String?;
    if (pubB64 == null) return;
    Uint8List publicKey;
    try {
      publicKey = base64Decode(pubB64);
    } on Object {
      return;
    }
    final String id = contactIdFor(publicKey);
    final String rawName = (hello['name'] as String?)?.trim() ?? '';
    final String name = rawName.isEmpty ? 'Appareil' : rawName;

    contacts[id] = NearbyContact(
      id: id,
      name: name,
      publicKey: pubB64,
      lastSeen: DateTime.now(),
    );
    _endpointContacts[endpointId] = id;
    await _sessionKey(contacts[id]!);

    final MeshEndpoint? endpoint = mesh.endpoints[endpointId];
    endpoint
      ?..connected = true
      ..connecting = false
      ..contactId = id
      ..contactName = name
      ..name = name;
    mesh.notice = 'Clé partagée avec « $name ».';
    mesh.events.insert(0, 'Clé de session prête avec « $name »');

    if (hello['reply'] != true) {
      await _sendHello(endpointId, reply: true);
    }

    await _persist();
    await flushQueue(endpointId);
    notifyListeners();
  }

  Future<void> _handleIncomingText(
    String endpointId,
    String contactId,
    Map<String, dynamic> inner,
  ) async {
    final String? id = inner['id'] as String?;
    final String? text = inner['text'] as String?;
    if (id == null || text == null || text.trim().isEmpty) return;

    final bool known = messages.any((ChatMessage item) => item.id == id);
    if (!known) {
      messages = <ChatMessage>[
        ...messages,
        ChatMessage(
          id: id,
          text: text,
          at: DateTime.fromMillisecondsSinceEpoch(
            (inner['at'] as int?) ?? DateTime.now().millisecondsSinceEpoch,
          ),
          outgoing: false,
          state: MessageState.delivered,
          contactId: contactId,
        ),
      ];
      await _persist();
    }
    await _sendAck(endpointId, contactId, id, MessageState.delivered);
  }

  Future<void> _handleAck(Map<String, dynamic> inner) async {
    final String? id = inner['id'] as String?;
    if (id == null) return;
    final MessageState next = MessageState.fromId(inner['s'] as String?);
    final int index = messages.indexWhere((ChatMessage item) => item.id == id);
    if (index < 0) return;
    if (!messages[index].outgoing) return;
    await _advanceState(id, next);
  }

  /// Fait avancer l'état d'un message sans jamais reculer (envoyé, remis, lu).
  Future<void> _advanceState(String messageId, MessageState next) async {
    final int index = messages.indexWhere((ChatMessage item) => item.id == messageId);
    if (index < 0) return;
    final ChatMessage message = messages[index];
    if (next.index <= message.state.index) return;
    messages = List<ChatMessage>.from(messages)..[index] = message.copyWith(state: next);
    await _persist();
  }

  Future<void> _sendAck(
    String endpointId,
    String contactId,
    String messageId,
    MessageState state,
  ) async {
    final String sealed = await _seal(contactId, <String, dynamic>{
      't': 'ack',
      'id': messageId,
      's': state.name,
    });
    await mesh.sendTo(endpointId, Uint8List.fromList(utf8.encode(sealed)));
  }

  // ---------------------------------------------------------------------------
  // Messages
  // ---------------------------------------------------------------------------

  Future<void> sendText(String text) async {
    final String clean = text.trim();
    if (clean.isEmpty) return;
    final ChatMessage message = ChatMessage(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      text: clean,
      at: DateTime.now(),
      outgoing: true,
    );
    messages = <ChatMessage>[...messages, message];
    await _persist();
    await _deliverPending();
  }

  /// Envoie la file d'attente au premier contact connecté.
  Future<void> _deliverPending() async {
    final MeshEndpoint? endpoint = mesh.connectedEndpoints.isEmpty
        ? null
        : mesh.connectedEndpoints.first;
    if (endpoint == null) return;
    final String? contactId = _endpointContacts[endpoint.id];
    if (contactId == null) return;
    await flushQueue(endpoint.id);
  }

  Future<void> flushQueue(String endpointId) async {
    final String? contactId = _endpointContacts[endpointId];
    if (contactId == null) return;
    final List<ChatMessage> queue = messages
        .where((ChatMessage item) => item.outgoing && item.state == MessageState.queued)
        .toList();
    for (final ChatMessage message in queue) {
      final String sealed = await _seal(contactId, <String, dynamic>{
        't': 'msg',
        'id': message.id,
        'text': message.text,
        'at': message.at.millisecondsSinceEpoch,
      });
      final bool sent = await mesh.sendTo(
        endpointId,
        Uint8List.fromList(utf8.encode(sealed)),
      );
      if (!sent) break;
      final int index = messages.indexWhere((ChatMessage item) => item.id == message.id);
      if (index < 0) continue;
      final ChatMessage current = messages[index];
      if (current.contactId != contactId) {
        messages = List<ChatMessage>.from(messages)
          ..[index] = current.copyWith(contactId: contactId);
        await _persist();
      }
      // Un accusé a pu arriver avant cette écriture : on ne recule jamais.
      await _advanceState(message.id, MessageState.sent);
    }
  }

  /// Marque les messages reçus comme lus et prévient l'expéditeur.
  Future<void> markConversationRead() async {
    final List<ChatMessage> unread = messages
        .where((ChatMessage item) => !item.outgoing && item.state != MessageState.read)
        .toList();
    if (unread.isEmpty) return;
    messages = messages
        .map(
          (ChatMessage item) => !item.outgoing && item.state != MessageState.read
              ? item.copyWith(state: MessageState.read)
              : item,
        )
        .toList();
    await _persist();
    for (final ChatMessage message in unread) {
      final String? contactId = message.contactId;
      if (contactId == null) continue;
      final MeshEndpoint? endpoint = mesh.endpointForContact(contactId);
      if (endpoint == null) continue;
      await _sendAck(endpoint.id, contactId, message.id, MessageState.read);
    }
  }

  // ---------------------------------------------------------------------------
  // Sauvegardes
  // ---------------------------------------------------------------------------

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
    await mesh.stop();
    await store.deleteAll();
    profile = null;
    visibility = BcVisibility.visible;
    messages = <ChatMessage>[];
    contacts = <String, NearbyContact>{};
    backups = <BackupEntry>[];
    _salt = null;
    _hash = null;
    _identity = null;
    _identitySeed = null;
    _publicKey = null;
    _endpointContacts.clear();
    _sessionKeys.clear();
    await store.init();
    notifyListeners();
  }

  @override
  void dispose() {
    mesh.removeListener(_onMesh);
    mesh.dispose();
    super.dispose();
  }
}
