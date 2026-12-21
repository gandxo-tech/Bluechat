import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart' as hashing;
import 'package:cryptography/cryptography.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../data/bundle.dart';
import '../data/format.dart';
import '../data/stickers.dart';
import '../data/local_store.dart';
import '../data/comfort.dart';
import '../data/haptics.dart';
import '../data/avatar.dart';
import '../data/models.dart';
import '../data/safety.dart';
import '../data/veille.dart';
import '../data/relay.dart';
import '../nearby/mesh.dart';
import '../nearby/nearby_transport.dart';
import 'veille_controller.dart';

class _IncomingTransfer {
  _IncomingTransfer({
    required this.id,
    required this.partPath,
    required this.total,
    required this.name,
    required this.kind,
    required this.size,
    required this.durationMs,
    required this.roomId,
    required this.msgId,
    required this.contactId,
    required this.endpointId,
    this.caption = '',
  });

  final String id;
  final String partPath;
  final int total;
  final String name;
  final   MessageKind kind;
  final int size;
  final int durationMs;

  /// Résultat du filtre, appliqué quand le fichier est complet.
  SafetyLevel safetyLevel = SafetyLevel.off;
  SafetyCategory? safetyCategory;
  String? safetyRule;
  String? safetyWhy;
  bool blocked = false;
  final String? roomId;
  final String msgId;
  final String contactId;
  final String endpointId;
  final String caption;
  int received = 0;
}

/// État de l'application et protocole de bout en bout.
///
/// À l'appairage, chaque appareil envoie sa clé publique X25519. La clé de
/// session est dérivée en local (ECDH + HKDF) et reste sur l'appareil : aucun
/// mot de passe, aucune clé qui circule en clair.
class AppState extends ChangeNotifier {
  AppState(
    this.store, {
    NearbyTransport? transport,
    VeilleController? veilleController,
  }) {
    veille = veilleController ?? VeilleController();
    veille.addListener(notifyListeners);
    mesh = MeshController(transport ?? AndroidNearbyTransport())..attach(this);
    mesh.addListener(_onMesh);
  }

  static const int chunkSize = 24 * 1024;

  final LocalStore store;
  late final MeshController mesh;
  late final VeilleController veille;
  final StickerStore stickers = StickerStore();

  Profile? profile;
  BcVisibility visibility = BcVisibility.visible;
  List<ChatMessage> messages = <ChatMessage>[];
  Map<String, NearbyContact> contacts = <String, NearbyContact>{};
  List<Room> rooms = <Room>[];
  List<BackupEntry> backups = <BackupEntry>[];
  bool busy = false;

  /// Vrai pendant le déchiffrement des données au démarrage.
  bool loading = false;

  /// Mode clair par défaut : bleu et blanc, sobre.
  BcThemeMode themeMode = BcThemeMode.light;
  BcTextSize textSize = BcTextSize.normal;
  bool notifications = true;
  bool notifyPreview = true;

  /// Réglage « Vibrer », allumé par défaut.
  bool haptics = true;

  /// Relais des messages des autres téléphones (actif par défaut).
  bool relayEnabled = true;

  /// Statistiques du relais, en local.
  int relayedMessages = 0;
  int relayedBytes = 0;

  /// File des enveloppes en attente, chiffrées et persistées.
  final Map<String, Map<String, dynamic>> relayQueue =
      <String, Map<String, dynamic>>{};
  final Set<String> relaySeen = <String>{};

  /// Accusés de relais en attente d'envoi (expéditeur non connecté).
  final Set<String> pendingRelayAcks = <String>{};
  final Map<String, String> pendingRelayAckSenders = <String, String>{};

  /// Demande d'écriture coalescée.
  Timer? _persistTimer;
  bool _persistRequested = false;
  Future<void>? _persistInFlight;

  /// Renvoi des messages sans accusé et de la file d'attente.
  /// Délais courts au début : 1 s, 2 s, 4 s, 8 s, puis 10 s.
  static const List<Duration> retryDelays = <Duration>[
    Duration(seconds: 1),
    Duration(seconds: 2),
    Duration(seconds: 4),
    Duration(seconds: 8),
    Duration(seconds: 10),
  ];
  Timer? _retryTimer;
  int _retryStep = 0;
  bool _retrying = false;
  bool _disposed = false;

  /// Phrase affichée quand la file a été nettoyée.
  String? relayNotice;

  /// Discussion visible à l'écran : elle ne produit pas de notification.
  String? activeThread;
  bool appInBackground = false;
  DateTime? termsAcceptedAt;
  List<String> recentEmojis = <String>[];
  Map<String, ChatPrefs> prefs = <String, ChatPrefs>{};

  /// Journal local des salons : qui a retiré qui, et quand. Jamais le contenu
  /// des messages.
  List<Map<String, dynamic>> roomLog = <Map<String, dynamic>>[];

  /// Contrôles en attente (réactions, modifications) quand le contact est
  /// hors de portée. Ils partent dès que la clé est partagée.
  List<Map<String, dynamic>> outbox = <Map<String, dynamic>>[];

  /// Transferts en attente quand le destinataire est hors de portée.
  List<Map<String, dynamic>> transfers = <Map<String, dynamic>>[];

  /// Filtre local des messages reçus. Jamais les messages envoyés.
  SafetySettings safety = const SafetySettings();
  List<SafetyLogEntry> safetyLog = <SafetyLogEntry>[];
  Map<String, DateTime> autoBlocked = <String, DateTime>{};
  final Map<String, List<DateTime>> _recentIncoming =
      <String, List<DateTime>>{};
  final Map<String, List<(String, DateTime)>> _sameText =
      <String, List<(String, DateTime)>>{};

  /// Dernier incident du protocole, affiché dans le diagnostic.
  String? wireNotice;

  String? _salt;
  String? _hash;
  int _failedCodeAttempts = 0;
  DateTime? _codeLockedUntil;

  Uint8List? _publicKey;
  SimpleKeyPair? _identity;
  Uint8List? _identitySeed;

  final Map<String, String> _endpointContacts = <String, String>{};
  final Map<String, SecretKey> _sessionKeys = <String, SecretKey>{};
  final Map<String, _IncomingTransfer> _incoming =
      <String, _IncomingTransfer>{};
  final Map<String, Completer<bool>> _chunkWaiters =
      <String, Completer<bool>>{};
  final Set<String> _activeTransfers = <String>{};

  bool get hasCode => _hash != null;
  bool get hasProfile => profile != null;

  /// Nom diffusé en Bluetooth : le nom visible suivi du début du code du
  /// téléphone. Il permet à un contact connu de se reconnecter seul, sans
  /// appairage manuel. Le pont natif coupe à 24 caractères.
  String get advertisingName {
    final String? fp = myFingerprint;
    if (fp == null) return displayName;
    final String tag = fp.substring(0, 8);
    final String base = displayName.length > 15
        ? displayName.substring(0, 15)
        : displayName;
    return '$base $tag';
  }

  /// Contact connu dont le code du téléphone finit un nom diffusé.
  String? contactIdForAdvertisingName(String name) {
    final String trimmed = name.trim();
    if (trimmed.length < 8) return null;
    final String tag = trimmed.substring(trimmed.length - 8).toUpperCase();
    if (!RegExp(r'^[0-9A-F]{8}$').hasMatch(tag)) return null;
    for (final NearbyContact contact in contacts.values) {
      if (contact.fingerprint.startsWith(tag)) return contact.id;
    }
    return null;
  }

  /// Nom montré aux autres appareils, selon la visibilité choisie.
  String get displayName {
    switch (visibility) {
      case BcVisibility.visible:
        final String pseudo = profile?.pseudo.trim() ?? '';
        return pseudo.isEmpty ? 'Bluechat' : pseudo;
      case BcVisibility.invisible:
        return 'Contact Bluechat';
      case BcVisibility.anonymous:
        final String? tag = myFingerprint;
        return 'Anonyme ${tag == null ? '0000' : tag.substring(0, 4)}';
    }
  }

  /// Nom propre utilisé dans la liste des membres.
  String get selfMemberName => displayName;

  String? get myFingerprint {
    final Uint8List? pub = _publicKey;
    if (pub == null) return null;
    return _fingerprint(pub);
  }

  void _onMesh() => notifyListeners();

  Future<void> load() async {
    loading = true;
    notifyListeners();
    await store.init();
    final Map<String, dynamic>? snapshot = await store.readSnapshot();
    if (snapshot != null) {
      final Map<String, dynamic>? rawProfile =
          snapshot['profile'] as Map<String, dynamic>?;
      if (rawProfile != null) profile = Profile.fromJson(rawProfile);
      visibility = BcVisibility.fromId(snapshot['visibility'] as String?);
      final Map<String, dynamic>? lock =
          snapshot['lock'] as Map<String, dynamic>?;
      _salt = lock?['salt'] as String?;
      _hash = lock?['hash'] as String?;
      final List<dynamic> rows =
          (snapshot['messages'] as List<dynamic>?) ?? <dynamic>[];
      messages = rows
          .map(
            (dynamic row) => ChatMessage.fromJson(row as Map<String, dynamic>),
          )
          .where(
            (ChatMessage item) =>
                item.expiresAt == null || item.expiresAt!.isAfter(DateTime.now()),
          )
          .toList();
      final List<dynamic> people =
          (snapshot['contacts'] as List<dynamic>?) ?? <dynamic>[];
      contacts = <String, NearbyContact>{
        for (final dynamic row in people)
          (row as Map<String, dynamic>)['id'] as String: NearbyContact.fromJson(
            row,
          ),
      };
      final List<dynamic> salons =
          (snapshot['rooms'] as List<dynamic>?) ?? <dynamic>[];
      rooms = salons
          .map((dynamic row) => Room.fromJson(row as Map<String, dynamic>))
          .toList();
      themeMode = BcThemeMode.fromId(snapshot['appearance'] as String?);
      textSize = BcTextSize.fromId(snapshot['textSize'] as String?);
      notifications = snapshot['notifications'] != false;
      notifyPreview = snapshot['notifyPreview'] != false;
      haptics = snapshot['haptics'] != false;
      BcHaptics.enabled = haptics;
      relayEnabled = snapshot['relayEnabled'] != false;
      relayedMessages = (snapshot['relayedMessages'] as num?)?.toInt() ?? 0;
      relayedBytes = (snapshot['relayedBytes'] as num?)?.toInt() ?? 0;
      final List<dynamic> queued =
          (snapshot['relayQueue'] as List<dynamic>?) ?? <dynamic>[];
      for (final dynamic row in queued) {
        final Map<String, dynamic> entry = row as Map<String, dynamic>;
        final String? id = entry['id'] as String?;
        if (id != null) relayQueue[id] = entry;
      }
      final List<dynamic> seen =
          (snapshot['relaySeen'] as List<dynamic>?) ?? <dynamic>[];
      relaySeen.addAll(seen.whereType<String>());
      final int cleaned = purgeRelayQueue(relayQueue);
      if (cleaned > 0) {
        relayNotice =
            'Les messages en attente depuis plus de 7 jours ont été supprimés.';
      }
      final int? accepted = snapshot['termsAt'] as int?;
      if (accepted != null) {
        termsAcceptedAt = DateTime.fromMillisecondsSinceEpoch(accepted);
      }
      recentEmojis =
          ((snapshot['recentEmojis'] as List<dynamic>?) ?? <dynamic>[])
              .map((dynamic item) => item.toString())
              .where((String item) => item.isNotEmpty)
              .toList();
      final Map<String, dynamic>? rawPrefs =
          snapshot['prefs'] as Map<String, dynamic>?;
      if (rawPrefs != null) {
        prefs = rawPrefs.map(
          (String key, dynamic value) => MapEntry<String, ChatPrefs>(
            key,
            ChatPrefs.fromJson(value as Map<String, dynamic>),
          ),
        );
      }
      transfers = ((snapshot['transfers'] as List<dynamic>?) ?? <dynamic>[])
          .map((dynamic row) => Map<String, dynamic>.from(row as Map))
          .toList();
      outbox = ((snapshot['outbox'] as List<dynamic>?) ?? <dynamic>[])
          .map((dynamic row) => Map<String, dynamic>.from(row as Map))
          .toList();
      roomLog = ((snapshot['roomLog'] as List<dynamic>?) ?? <dynamic>[])
          .map((dynamic row) => Map<String, dynamic>.from(row as Map))
          .toList();
      safety = SafetySettings.fromJson(
        snapshot['safety'] as Map<String, dynamic>?,
      );
      safetyLog = ((snapshot['safetyLog'] as List<dynamic>?) ?? <dynamic>[])
          .map(
            (dynamic row) =>
                SafetyLogEntry.fromJson(row as Map<String, dynamic>),
          )
          .toList();
      autoBlocked = <String, DateTime>{
        for (final MapEntry<String, dynamic> entry
            in ((snapshot['autoBlocked'] as Map<String, dynamic>?) ??
                    <String, dynamic>{})
                .entries)
          entry.key: DateTime.fromMillisecondsSinceEpoch(
            (entry.value as num).toInt(),
          ),
      };
      final Map<String, dynamic>? identity =
          snapshot['identity'] as Map<String, dynamic>?;
      if (identity?['seed'] is String) {
        await _restoreIdentity(base64Decode(identity!['seed'] as String));
      }
    }
    await refreshBackups();
    await stickers.load();
    notifyListeners();
    loading = false;
    notifyListeners();
  }

  Map<String, dynamic> _snapshot() => <String, dynamic>{
    'v': 5,
    'profile': profile?.toJson(),
    'visibility': visibility.id,
    'lock': hasCode ? <String, dynamic>{'salt': _salt, 'hash': _hash} : null,
    'messages': messages.map((ChatMessage item) => item.toJson()).toList(),
    'contacts': contacts.values
        .map((NearbyContact item) => item.toJson())
        .toList(),
    'rooms': rooms.map((Room item) => item.toJson()).toList(),
    'appearance': themeMode.name,
    'textSize': textSize.name,
    'notifications': notifications,
    'notifyPreview': notifyPreview,
    'haptics': haptics,
    'relayEnabled': relayEnabled,
    'relayedMessages': relayedMessages,
    'relayedBytes': relayedBytes,
    'relayQueue': relayQueue.values.toList(),
    'relaySeen': relaySeen.take(200).toList(),
    'termsAt': termsAcceptedAt?.millisecondsSinceEpoch,
    'recentEmojis': recentEmojis,
    'prefs': prefs.map(
      (String key, ChatPrefs value) =>
          MapEntry<String, dynamic>(key, value.toJson()),
    ),
    'roomLog': roomLog,
    'outbox': outbox,
    'transfers': transfers,
    'safety': safety.toJson(),
    'safetyLog': safetyLog
        .map((SafetyLogEntry entry) => entry.toJson())
        .toList(),
    'autoBlocked': autoBlocked.map(
      (String key, DateTime until) =>
          MapEntry<String, dynamic>(key, until.millisecondsSinceEpoch),
    ),
    'identity': _identity == null
        ? null
        : <String, dynamic>{
            'seed': base64Encode(_identitySeed!),
            'pub': base64Encode(_publicKey!),
          },
  };

  Future<void> _persist() async {
    await store.writeSnapshot(_snapshot());
    notifyListeners();
  }

  /// Une seule écriture à la fois, demandes coalescées par un seul timer.
  void _schedulePersist() {
    if (_persistTimer != null) return;
    _persistTimer = Timer(Duration.zero, () {
      _persistTimer = null;
      _flushPersist();
    });
  }

  Future<void> _flushPersist() async {
    if (_persistInFlight != null) {
      _persistRequested = true;
      return;
    }
    _persistInFlight = _persist();
    await _persistInFlight;
    _persistInFlight = null;
    if (_persistRequested) {
      _persistRequested = false;
      _schedulePersist();
    }
  }

  // ---------------------------------------------------------------------------
  // Profil, visibilité et code d'accès
  // ---------------------------------------------------------------------------

  Future<void> saveProfile(Profile next) async {
    final String? before = profile?.photoPath;
    profile = next;
    await _persist();
    if (before != next.photoPath) await _broadcastProfile();
  }

  /// Renvoie le profil (nom, bio, photo) aux appareils déjà connectés.
  Future<void> _broadcastProfile() async {
    for (final MeshEndpoint endpoint in mesh.connectedEndpoints) {
      if (endpoint.contactId == null) continue;
      await _sendHello(endpoint.id);
    }
  }

  /// Photo de profil d'un contact, ou null s'il n'en a pas encore.
  String? contactPhotoFor(String? contactId) {
    if (contactId == null) return null;
    return contacts[contactId]?.photoPath;
  }

  Future<void> setThemeMode(BcThemeMode value) async {
    themeMode = value;
    await _persist();
  }

  Future<void> setTextSize(BcTextSize value) async {
    textSize = value;
    await _persist();
  }

  Future<void> setNotifications(bool value) async {
    notifications = value;
    await _persist();
  }

  Future<void> setHaptics(bool value) async {
    haptics = value;
    BcHaptics.enabled = value;
    await _persist();
    notifyListeners();
  }

  Future<void> setNotifyPreview(bool value) async {
    notifyPreview = value;
    await _persist();
  }

  // ---------------------------------------------------------------------------
  // Portée et relais
  // ---------------------------------------------------------------------------

  String? get myContactId {
    final Uint8List? pub = _publicKey;
    return pub == null ? null : contactIdFor(pub);
  }

  /// Code court d'un contact (8 caractères), le même des deux côtés.
  String? shortCodeFor(String? contactId) {
    final String? pub = contactId == null ? null : contacts[contactId]?.publicKey;
    if (pub != null) {
      try {
        return contactIdFor(base64Decode(pub)).substring(0, 8).toUpperCase();
      } on Object {
        // Clé illisible : on retombe sur l'identifiant.
      }
    }
    if (contactId != null && contactId.length >= 8) {
      return contactId.substring(0, 8).toUpperCase();
    }
    return null;
  }

  /// Le relais s'arrête sous 15 % : même veille de batterie que la veille.
  bool get relayBatteryOk => !veille.lowBattery && veille.battery > 15;

  bool get relayActive => relayEnabled && relayBatteryOk;

  int get relayActiveCount => relayQueue.length;

  /// Messages qui attendent de partir : relais et contrôles hors portée.
  int get pendingSends => relayQueue.length + outbox.length;

  /// Message de test : vrai message chiffré vers un appareil connu.
  /// La discussion s'appelle « Test », créée seulement la première fois.
  Future<bool> sendTestMessage(String contactId) async {
    if (!contacts.containsKey(contactId)) return false;
    final bool known =
        messages.any((ChatMessage item) => item.contactId == contactId) ||
        prefsForKey('direct:$contactId').alias != null;
    if (!known) await renameContact(contactId, 'Test');
    final DateTime now = DateTime.now();
    String two(int value) => value.toString().padLeft(2, '0');
    final String stamp = '${two(now.hour)}:${two(now.minute)}';
    await sendText('Test Bluechat — $stamp', contactId: contactId);
    return true;
  }

  String get relayStateLabel {
    if (!relayBatteryOk) return 'Relais arrêté : batterie sous 15 %.';
    if (!relayEnabled) return 'Relais coupé dans les réglages.';
    return 'Relais actif.';
  }

  Future<void> setRelayEnabled(bool value) async {
    relayEnabled = value;
    await _persist();
    if (value) await flushRelay();
  }

  /// Phrase d'état sous l'en-tête d'une conversation.
  String relayStatusFor(String contactId) {
    if (mesh.endpointForContact(contactId) != null) return 'À portée';
    final bool waiting = relayQueue.values.any((Map<String, dynamic> entry) {
      final Map<String, dynamic>? env = entry['env'] as Map<String, dynamic>?;
      return env != null && env['to'] == contactId;
    });
    if (waiting) return 'En attente — personne à portée';
    final Iterable<ChatMessage> outgoing = messages.where(
      (ChatMessage item) =>
          item.contactId == contactId &&
          item.outgoing &&
          !item.deleted,
    );
    if (outgoing.isNotEmpty && outgoing.last.relayVia > 0) {
      return 'En route (par ${outgoing.last.relayVia} relais)';
    }
    return 'En attente — personne à portée';
  }

  Future<void> _queueRelay(ChatMessage message, String contactId) async {
    final NearbyContact? contact = contacts[contactId];
    final String? me = myContactId;
    if (contact == null || me == null || _identity == null) return;
    try {
      if (base64Decode(contact.publicKey).length != 32) return;
    } on Object {
      return;
    }
    final Map<String, dynamic> payload = message.kind == MessageKind.location
        ? <String, dynamic>{
            't': 'loc',
            'id': message.id,
            'lat': double.tryParse(message.text.split(',').first),
            'lng': double.tryParse(message.text.split(',').last),
            'at': message.at.millisecondsSinceEpoch,
          }
        : <String, dynamic>{
            't': 'msg',
            'id': message.id,
            'text': message.text,
            'at': message.at.millisecondsSinceEpoch,
            'reply': message.replyToId,
            'replyText': message.replyText,
            'replyName': message.replyName,
          };
    final RelayEnvelope envelope = await buildRelayEnvelope(
      senderIdentity: _identity!,
      senderPublic: _publicKey!,
      senderName: displayName,
      from: me,
      to: contactId,
      recipientPublicBase64: contact.publicKey,
      messageId: message.id,
      payload: payload,
    );
    relayQueue[message.id] = <String, dynamic>{
      'id': message.id,
      'env': envelope.toJson(),
      'at': DateTime.now().millisecondsSinceEpoch,
    };
    await _persist();
    await flushRelay();
    _scheduleRetry();
  }

  /// Envoie les enveloppes en attente dès qu'un téléphone est à portée.
  Future<int> flushRelay() async {
    if (relayQueue.isEmpty) return 0;
    if (mesh.anyConnected) _scheduleRetry();
    final int cleaned = purgeRelayQueue(relayQueue);
    if (cleaned > 0) {
      relayNotice =
          'Les messages en attente depuis plus de 7 jours ont été supprimés.';
      await _persist();
    }
    if (!relayActive) return 0;
    final String? me = myContactId;
    if (me == null) return 0;
    int sentCount = 0;
    for (final Map<String, dynamic> entry
        in relayQueue.values.toList(growable: false)) {
      final Map<String, dynamic>? raw = entry['env'] as Map<String, dynamic>?;
      final RelayEnvelope? envelope = raw == null
          ? null
          : RelayEnvelope.fromJson(raw);
      if (envelope == null) continue;
      final MeshEndpoint? target = mesh.endpointForContact(envelope.to);
      final List<MeshEndpoint> neighbours = mesh.connectedEndpoints
          .where(
            (MeshEndpoint endpoint) =>
                endpoint.contactId != null &&
                !envelope.path.contains(endpoint.contactId) &&
                endpoint.contactId != envelope.to,
          )
          .take(2)
          .toList();
      final List<MeshEndpoint> targets = target != null
          ? <MeshEndpoint>[target]
          : neighbours;
      if (targets.isEmpty) continue;
      final Uint8List bytes = Uint8List.fromList(
        utf8.encode(jsonEncode(envelope.toJson())),
      );
      bool sent = false;
      for (final MeshEndpoint endpoint in targets) {
        if (await mesh.sendTo(endpoint.id, bytes)) sent = true;
      }
      if (!sent) continue;
      sentCount += 1;
      final int hops = target != null
          ? 0
          : (envelope.path.length - 1) + 1;
      await _updateMessage(
        envelope.id,
        (ChatMessage item) => item.copyWith(
          state: item.state.index < MessageState.sent.index
              ? MessageState.sent
              : item.state,
          relayVia: hops,
        ),
      );
      _scheduleRetry();
    }
    if (sentCount > 0) await _persist();
    return sentCount;
  }

  /// Envoie les accusés de relais gardés en file.
  Future<void> _flushPendingRelayAcks() async {
    if (pendingRelayAcks.isEmpty) return;
    final List<String> ready = pendingRelayAcks.toList(growable: false);
    bool changed = false;
    for (final String id in ready) {
      final String? sender = pendingRelayAckSenders[id];
      if (sender == null) continue;
      final MeshEndpoint? endpoint = mesh.endpointForContact(sender);
      if (endpoint == null) continue;
      final String ack = jsonEncode(<String, dynamic>{
        'k': 'relayAck',
        'id': id,
      });
      await mesh.sendTo(
        endpoint.id,
        Uint8List.fromList(utf8.encode(ack)),
      );
      pendingRelayAcks.remove(id);
      pendingRelayAckSenders.remove(id);
      changed = true;
    }
    if (changed) await _persist();
  }

  Future<void> _handleRelay(
    String endpointId,
    Map<String, dynamic> wire,
  ) async {
    final RelayEnvelope? envelope = RelayEnvelope.fromJson(wire);
    final String? me = myContactId;
    if (envelope == null || me == null) return;

    if (envelope.to == me) {
      if (relaySeen.contains(envelope.id)) return;
      final Map<String, dynamic>? inner = await openRelayEnvelope(
        identity: _identity!,
        envelope: envelope,
        myContactId: me,
      );
      if (inner == null) {
        wireNotice = 'Message relayé illisible.';
        notifyListeners();
        return;
      }
      // On marque comme vu seulement après déchiffrement réussi.
      relaySeen.add(envelope.id);
      // N'ajoute pas de contact automatiquement : il faut un appairage réel.
      switch (inner['t']) {
        case 'msg':
          await _handleIncomingText('', envelope.from, inner);
        case 'loc':
          await _handleIncomingLocation(envelope.from, inner);
      }
      // Accusé de réception pour que l'expéditeur retire l'enveloppe.
      final MeshEndpoint? senderEp = mesh.endpointForContact(envelope.from);
      if (senderEp != null) {
        final String ack = jsonEncode(<String, dynamic>{
          'k': 'relayAck',
          'id': envelope.id,
        });
        await mesh.sendTo(
          senderEp.id,
          Uint8List.fromList(utf8.encode(ack)),
        );
      } else {
        // L'expéditeur n'est pas connecté : on garde l'accusé en file.
        pendingRelayAcks.add(envelope.id);
        pendingRelayAckSenders[envelope.id] = envelope.from;
      }
      await _persist();
      return;
    }

    if (relayAlreadySeen(envelope, relaySeen, me)) return;
    relaySeen.add(envelope.id);
    if (!canForwardRelay(envelope, me)) return;

    final Uint8List bytes = Uint8List.fromList(
      utf8.encode(jsonEncode(envelope.toJson())),
    );
    if (!relayActive) {
      relayNotice = relayBatteryOk
          ? 'Relais coupé : ce message attend.'
          : 'Relais arrêté : batterie sous 15 %.';
      relayQueue[envelope.id] = <String, dynamic>{
        'id': envelope.id,
        'env': envelope.toJson(),
        'at': DateTime.now().millisecondsSinceEpoch,
      };
      await _persist();
      return;
    }

    final RelayEnvelope next = envelope.next(envelope, me);
    final MeshEndpoint? target = mesh.endpointForContact(envelope.to);
    final List<MeshEndpoint> neighbours = mesh.connectedEndpoints
        .where(
          (MeshEndpoint endpoint) =>
              endpoint.id != endpointId &&
              endpoint.contactId != null &&
              !next.path.contains(endpoint.contactId) &&
              endpoint.contactId != envelope.to,
        )
        .take(2)
        .toList();
    final List<MeshEndpoint> targets = target != null
        ? <MeshEndpoint>[target]
        : neighbours;
    final Uint8List forwardBytes = Uint8List.fromList(
      utf8.encode(jsonEncode(next.toJson())),
    );
    bool sent = false;
    for (final MeshEndpoint endpoint in targets) {
      if (await mesh.sendTo(endpoint.id, forwardBytes)) sent = true;
    }
    if (sent) {
      relayedMessages += 1;
      relayedBytes += bytes.length;
    } else {
      relayQueue[next.id] = <String, dynamic>{
        'id': next.id,
        'env': next.toJson(),
        'at': DateTime.now().millisecondsSinceEpoch,
      };
    }
    await _persist();
  }

  Future<void> setDisappear({
    String? contactId,
    String? roomId,
    required int seconds,
  }) async {
    final String key = conversationKey(contactId: contactId, roomId: roomId);
    await updatePrefs(
      key,
      (ChatPrefs item) => item.copyWith(disappearSeconds: seconds),
    );
  }

  /// Supprime localement les messages arrivés à échéance.
  Future<int> purgeExpired([DateTime? at]) async {
    final DateTime now = at ?? DateTime.now();
    final List<ChatMessage> expired = messages
        .where(
          (ChatMessage item) =>
              item.expiresAt != null && !item.expiresAt!.isAfter(now),
        )
        .toList();
    if (expired.isEmpty) return 0;
    for (final ChatMessage message in expired) {
      final String? path = message.filePath;
      if (path != null) {
        try {
          final File file = File(path);
          if (file.existsSync()) file.deleteSync();
        } on Object {
          // Fichier déjà absent.
        }
      }
    }
    final Set<String> ids = expired.map((ChatMessage item) => item.id).toSet();
    messages = messages
        .where((ChatMessage item) => !ids.contains(item.id))
        .toList();
    await _persist();
    return expired.length;
  }

  /// Vrai si une notification doit s'afficher pour ce message.
  bool shouldNotify(ChatMessage message) {
    if (!notifications || !appInBackground) return false;
    if (message.deleted) return false;
    if (prefsFor(contactId: message.contactId, roomId: message.roomId).muted) {
      return false;
    }
    return activeThread !=
        conversationKey(contactId: message.contactId, roomId: message.roomId);
  }

  Future<void> _notifyFor(ChatMessage message) async {
    if (!shouldNotify(message)) return;
    final String title = message.roomId != null
        ? (roomById(message.roomId!)?.name ?? 'Salon')
        : (contactName(message.contactId) ?? 'Bluechat');
    final String text = switch (message.kind) {
      MessageKind.photo => 'Photo',
      MessageKind.file => 'Fichier',
      MessageKind.audio => 'Message vocal',
      MessageKind.location => 'Position',
      MessageKind.sticker => 'Autocollant',
      MessageKind.text || MessageKind.system => message.text,
    };
    final MessageNotice notice = MessageNotice.build(
      sender: title,
      text: text,
      showPreview: notifyPreview,
    );
    await Comfort.notify(notice.title, notice.body);
  }

  /// Les deux cases de l'entrée sont obligatoires : l'accord est gardé ici.
  Future<void> acceptTerms() async {
    termsAcceptedAt = DateTime.now();
    await _persist();
  }

  Future<void> rememberEmoji(String char) async {
    if (char.trim().isEmpty) return;
    recentEmojis = <String>[
      char,
      ...recentEmojis.where((String item) => item != char),
    ].take(24).toList();
    await _persist();
  }

  Future<void> setVisibility(BcVisibility value) async {
    visibility = value;
    await _persist();
    if (mesh.advertising) await mesh.start();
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
    // Dérivation lente, plusieurs milliers de tours.
    List<int> bytes = utf8.encode('$salt:$code');
    for (int i = 0; i < 10000; i++) {
      bytes = hashing.sha256.convert(bytes).bytes;
    }
    return hashing.sha256.convert(bytes).toString();
  }

  Future<void> setCode(String code) async {
    _failedCodeAttempts = 0;
    _codeLockedUntil = null;
    final Random random = Random.secure();
    _salt = List<int>.generate(
      16,
      (_) => random.nextInt(256),
    ).map((int byte) => byte.toRadixString(16).padLeft(2, '0')).join();
    _hash = _hashOf(code);
    await _persist();
  }

  Future<void> removeCode() async {
    _salt = null;
    _hash = null;
    _failedCodeAttempts = 0;
    _codeLockedUntil = null;
    await _persist();
  }

  bool checkCode(String code) {
    final DateTime now = DateTime.now();
    if (_codeLockedUntil != null && now.isBefore(_codeLockedUntil!)) {
      return false;
    }
    final String? expected = _hash;
    if (expected == null) return true;
    final bool ok = _hashOf(code) == expected;
    if (ok) {
      _failedCodeAttempts = 0;
      _codeLockedUntil = null;
      return true;
    }
    _failedCodeAttempts += 1;
    if (_failedCodeAttempts >= 5) {
      _codeLockedUntil = now.add(const Duration(seconds: 30));
    }
    return false;
  }

  // ---------------------------------------------------------------------------
  // Identité et clés
  // ---------------------------------------------------------------------------

  static String _fingerprint(List<int> bytes) =>
      hashing.sha256.convert(bytes).toString().substring(0, 12).toUpperCase();

  static String contactIdFor(List<int> publicKey) =>
      hashing.sha256.convert(publicKey).toString().substring(0, 16);

  /// Crée la clé de cet appareil sans lancer la recherche.
  Future<void> prepareIdentity() => _ensureIdentity();

  Future<void> _ensureIdentity() async {
    if (_identity != null) return;
    final SimpleKeyPair pair = await X25519().newKeyPair();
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
    final SecretKey derived = await Hkdf(hmac: Hmac.sha256(), outputLength: 32)
        .deriveKey(
          secretKey: shared,
          nonce: const <int>[],
          info: utf8.encode('bluechat/v1/session'),
        );
    _sessionKeys[contact.id] = derived;
    return derived;
  }

  /// Donnée associée stable des deux côtés : les deux identifiants triés.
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
      'from': contactIdFor(_publicKey!),
      'n': base64Encode(box.nonce),
      'c': base64Encode(box.cipherText),
      'm': base64Encode(box.mac.bytes),
    });
  }

  Future<Map<String, dynamic>?> _open(
    String contactId,
    Map<String, dynamic> envelope,
  ) async {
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
    await veille.configure(name: advertisingName, hello: await _helloJson());
    await mesh.start();
  }

  /// Retour au premier plan ou déverrouillage : on garde le lien existant,
  /// on draine la veille et on relance la file d'attente.
  Future<void> onAppResumed() async {
    appInBackground = false;
    await _ensureIdentity();
    await veille.configure(name: advertisingName, hello: await _helloJson());
    if (!mesh.anyConnected) await mesh.refresh();
    await drainVeille();
    await purgeExpired();
    await flushRelay();
    await _flushOutbox();
    _scheduleRetry(immediate: true);
    notifyListeners();
  }

  Future<String> _helloJson() async {
    await _ensureIdentity();
    return jsonEncode(<String, dynamic>{
      'v': 1,
      'k': 'hello',
      'name': displayName,
      'pub': base64Encode(_publicKey!),
      'bio': profile?.bio ?? '',
      'photo': await _myPhotoBase64(),
      'fp': myFingerprint ?? '',
      'reply': false,
    });
  }

  /// Photo de ce téléphone, prête pour l'échange chiffré. Vide s'il n'y en a pas.
  Future<String> _myPhotoBase64() async {
    final String? path = profile?.photoPath;
    if (path == null || path.isEmpty) return '';
    try {
      final File file = File(path);
      if (!await file.exists()) return '';
      return base64Encode(await file.readAsBytes());
    } on Object {
      return '';
    }
  }

  /// Messages reçus par la veille pendant que l'app était fermée.
  Future<int> drainVeille() async {
    final List<Map<String, String>> rows = await veille.drain();
    for (final Map<String, String> row in rows) {
      final String data = row['data'] ?? '';
      if (data.isEmpty) continue;
      try {
        String? sender;
        try {
          final Map<String, dynamic> raw =
              jsonDecode(utf8.decode(base64Decode(data))) as Map<String, dynamic>;
          sender = raw['from'] as String?;
        } on Object {
          sender = null;
        }
        final bool real = await onTransportPayload(
          row['id'] ?? 'veille',
          base64Decode(data),
        );
        if (real) {
          final String endpointId = row['id'] ?? 'veille';
          final String? contactId =
              _endpointContacts[endpointId] ?? sender;
          if (contactId != null &&
              contacts.containsKey(contactId) &&
              !(prefsFor(contactId: contactId).muted)) {
            final String title = contactName(contactId) ?? 'Bluechat';
            final ChatMessage? last = messages
                .where(
                  (ChatMessage item) =>
                      !item.outgoing && item.contactId == contactId,
                )
                .lastOrNull;
            final String text = last == null
                ? ''
                : (last.text.isEmpty ? BcFormat.preview(last) : last.text);
            final MessageNotice notice = MessageNotice.build(
              sender: title,
              text: text,
              showPreview: notifyPreview,
            );
            await Comfort.notify(notice.title, notice.body);
          }
        }
      } on Object {
        // Un bloc illisible ne doit pas bloquer les suivants.
      }
    }
    if (rows.isNotEmpty) notifyListeners();
    return rows.length;
  }

  Future<void> stopNearby() => mesh.stop();

  Future<void> onTransportConnected(String endpointId) async {
    await _sendHello(endpointId);
    await flushRelay();
  }

  void onTransportDisconnected(String endpointId) {
    _endpointContacts.remove(endpointId);
    if (!mesh.anyConnected) _cancelRetry();
    notifyListeners();
  }

  // ---------------------------------------------------------------------------
  // Renvoi automatique : messages sans accusé et files d'attente
  // ---------------------------------------------------------------------------

  Iterable<ChatMessage> get _unackedOutgoing => messages.where(
    (ChatMessage item) =>
        item.outgoing &&
        !item.deleted &&
        item.state == MessageState.sent &&
        (item.kind == MessageKind.text || item.kind == MessageKind.location),
  );

  bool get _hasRetryWork {
    if (_unackedOutgoing.isNotEmpty && mesh.anyConnected) return true;
    if (relayQueue.isNotEmpty && mesh.anyConnected) return true;
    if (outbox.isNotEmpty && mesh.anyConnected) return true;
    if (transfers.isNotEmpty && mesh.anyConnected) return true;
    return false;
  }

  void _cancelRetry() {
    _retryTimer?.cancel();
    _retryTimer = null;
    _retryStep = 0;
  }

  void _scheduleRetry({bool immediate = false}) {
    if (_disposed) return;
    if (!_hasRetryWork) {
      _cancelRetry();
      return;
    }
    if (_retryTimer != null && !immediate) return;
    _retryTimer?.cancel();
    final Duration delay = immediate
        ? const Duration(milliseconds: 20)
        : retryDelays[_retryStep.clamp(0, retryDelays.length - 1)];
    _retryTimer = Timer(delay, _retryTick);
  }

  Future<void> _retryTick() async {
    _retryTimer = null;
    if (_disposed || _retrying) return;
    _retrying = true;
    try {
      if (mesh.anyConnected) {
        for (final MeshEndpoint endpoint in mesh.connectedEndpoints) {
          final String? contactId = endpoint.contactId;
          if (contactId == null) continue;
          final List<ChatMessage> pending = _unackedOutgoing
              .where((ChatMessage item) => item.contactId == contactId)
              .toList(growable: false);
          for (final ChatMessage message in pending) {
            await _deliver(message, endpoint.id, contactId);
          }
        }
        await flushRelay();
        await _flushOutbox();
      }
    } on Object {
      // Un incident réseau ne bloque pas la boucle de renvoi.
    } finally {
      _retrying = false;
      if (_hasRetryWork) {
        _retryStep = (_retryStep + 1).clamp(0, retryDelays.length - 1);
        _scheduleRetry();
      } else {
        _cancelRetry();
      }
    }
  }

  Future<void> _sendHello(String endpointId, {bool reply = false}) async {
    await _ensureIdentity();
    final String hello = jsonEncode(<String, dynamic>{
      'v': 1,
      'k': 'hello',
      'name': displayName,
      'pub': base64Encode(_publicKey!),
      'bio': profile?.bio ?? '',
      'photo': await _myPhotoBase64(),
      'fp': myFingerprint ?? '',
      'reply': reply,
    });
    await mesh.sendTo(endpointId, Uint8List.fromList(utf8.encode(hello)));
  }

  Future<bool> onTransportPayload(String endpointId, Uint8List bytes) async {
    Map<String, dynamic>? envelope;
    try {
      envelope = jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>;
    } on Object {
      wireNotice = 'Bloc reçu illisible.';
      notifyListeners();
      return false;
    }

    if (envelope['k'] == 'hello') {
      await _handleHello(endpointId, envelope);
      await flushRelay();
      return false;
    }

    if (envelope['k'] == 'relay') {
      await _handleRelay(endpointId, envelope);
      return false;
    }

    if (envelope['k'] == 'relayAck') {
      final String? id = envelope['id'] as String?;
      final Map<String, dynamic>? entry =
          id == null ? null : relayQueue[id];
      final Map<String, dynamic>? env =
          entry?['env'] as Map<String, dynamic>?;
      final String? recipient = env?['to'] as String?;
      // Accusé authentifié : l'expéditeur doit être le destinataire de
      // l'enveloppe, et l'id doit correspondre.
      if (id != null &&
          entry != null &&
          recipient != null &&
          _endpointContacts[endpointId] == recipient) {
        relayQueue.remove(id);
        await _persist();
      }
      return false;
    }

    String? contactId = _endpointContacts[endpointId];
    // Message sorti de la veille ou après redémarrage : l'expéditeur est dans
    // l'enveloppe claire et doit être un contact connu. Le chiffrement et la
    // donnée associée (AAD) vérifient ensuite que c'est bien lui.
    if (contactId == null) {
      final String? from = envelope['from'] as String?;
      if (from != null && contacts.containsKey(from)) contactId = from;
    }
    if (contactId == null) {
      wireNotice = 'Message reçu sans clé partagée : appairage incomplet.';
      notifyListeners();
      return false;
    }
    if (_endpointContacts[endpointId] == null) {
      _endpointContacts[endpointId] = contactId;
    }

    final Map<String, dynamic>? inner = await _open(contactId, envelope);
    if (inner == null) return false;

    bool realMessage = false;
    switch (inner['t']) {
      case 'msg':
        realMessage = true;
        await _handleIncomingText(endpointId, contactId, inner);
      case 'ack':
        await _handleAck(inner);
      case 'delete':
        await _handleDelete(inner);
      case 'roomInvite':
        await _handleRoomInvite(contactId, inner);
      case 'roomRequest':
        await _handleRoomRequest(contactId, inner);
      case 'roomState':
        await _handleRoomState(inner);
      case 'roomDenied':
        await _handleRoomDenied(inner);
      case 'fileStart':
        await _handleFileStart(endpointId, contactId, inner);
      case 'fileChunk':
        await _handleFileChunk(contactId, inner);
      case 'fileAck':
        _completeChunkWaiter(inner);
      case 'roomRemove':
        await _handleRoomRemoved(contactId, inner);
      case 'react':
        await _handleReaction(contactId, inner);
      case 'edit':
        await _handleEdit(contactId, inner);
      case 'loc':
        realMessage = true;
        await _handleIncomingLocation(contactId, inner);
      case 'fileDone':
        await _handleFileDone(inner);
      default:
        wireNotice = 'Type de message inconnu : ${inner['t']}';
        notifyListeners();
    }
    return realMessage;
  }

  Future<void> _handleHello(
    String endpointId,
    Map<String, dynamic> hello,
  ) async {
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

    final String? photoPath = await _adoptPhoto(hello, id);
    contacts[id] = NearbyContact(
      id: id,
      name: name,
      publicKey: pubB64,
      lastSeen: DateTime.now(),
      bio: (hello['bio'] as String?)?.trim() ?? '',
      photoPath: photoPath,
      photoFingerprint: photoPath == null
          ? null
          : (hello['fp'] as String?) ?? '',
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

    await _flushPendingRelayAcks();
    await _persist();
    await flushQueue(endpointId);
    await _flushOutbox();
    // Messages déjà partis mais sans accusé : on les renvoie tout de suite
    // (connexion retrouvée ou premier accusé perdu).
    final List<ChatMessage> unacked = _unackedOutgoing
        .where((ChatMessage item) => item.contactId == id)
        .toList(growable: false);
    for (final ChatMessage message in unacked) {
      await _deliver(message, endpointId, id);
    }
    _scheduleRetry(immediate: true);
    notifyListeners();
  }

  /// Garde la photo de profil reçue dans le message de contact.
  ///
  /// La photo doit venir de l'empreinte annoncée, et peser moins de 90 Ko.
  /// Sinon elle est ignorée et l'ancienne version reste en place.
  Future<String?> _adoptPhoto(
    Map<String, dynamic> hello,
    String contactId,
  ) async {
    final String? encoded = hello['photo'] as String?;
    final String? previous = contacts[contactId]?.photoPath;
    // Appareil d'une version plus ancienne : aucune information de photo.
    if (encoded == null) return previous;
    if (encoded.isEmpty) {
      await store.forgetContactPhoto(contactId);
      return null;
    }
    final String? pubB64 = hello['pub'] as String?;
    if (pubB64 == null) return previous;
    String expected;
    try {
      expected = _fingerprint(base64Decode(pubB64));
    } on Object {
      return previous;
    }
    final String claimed = (hello['fp'] as String?) ?? '';
    if (claimed.isEmpty || claimed != expected) return previous;

    try {
      final Uint8List bytes = base64Decode(encoded);
      if (bytes.isEmpty || bytes.length > avatarMaxBytes) return previous;
      return await store.keepContactPhoto(contactId, bytes);
    } on Object {
      return previous;
    }
  }

  // ---------------------------------------------------------------------------
  // Messages : envoi, réception, états
  // ---------------------------------------------------------------------------

  List<MeshEndpoint> _recipientsFor(ChatMessage message) {
    if (message.roomId != null) {
      final Room? room = roomById(message.roomId!);
      if (room == null) return <MeshEndpoint>[];
      final List<MeshEndpoint> list = <MeshEndpoint>[];
      for (final String memberId in room.members) {
        final MeshEndpoint? endpoint = mesh.endpointForContact(memberId);
        if (endpoint != null) list.add(endpoint);
      }
      return list;
    }
    if (message.contactId != null) {
      final MeshEndpoint? target = mesh.endpointForContact(message.contactId!);
      return target == null ? <MeshEndpoint>[] : <MeshEndpoint>[target];
    }
    final List<MeshEndpoint> connected = mesh.connectedEndpoints
        .where((MeshEndpoint endpoint) => endpoint.contactId != null)
        .toList();
    return connected.isEmpty
        ? <MeshEndpoint>[]
        : <MeshEndpoint>[connected.first];
  }

  bool _appliesTo(ChatMessage message, String contactId) {
    if (message.roomId != null) {
      final Room? room = roomById(message.roomId!);
      return room != null && room.members.contains(contactId);
    }
    // Un message direct sans destinataire précis (mis en file hors ligne)
    // peut partir vers le premier contact connecté. Un message dont le
    // destinataire est connu ne part qu vers ce contact.
    if (message.contactId == null) return true;
    return message.contactId == contactId;
  }

  Future<void> sendText(
    String text, {
    String? contactId,
    String? roomId,
    String? replyToId,
  }) async {
    final String clean = text.trim();
    if (clean.isEmpty) return;
    if (roomId != null && roomById(roomId)?.status != RoomStatus.active) {
      return;
    }
    final ChatMessage? quoted = replyToId == null
        ? null
        : messages
              .where((ChatMessage item) => item.id == replyToId)
              .firstOrNull;
    final ChatMessage message = ChatMessage(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      text: clean,
      at: DateTime.now(),
      outgoing: true,
      contactId: contactId,
      roomId: roomId,
      replyToId: quoted?.id,
      replyText: quoted == null ? null : quoted.quoteText,
      replyName: quoted?.outgoing == true
          ? 'Moi'
          : contactName(quoted?.contactId),
    );
    messages = <ChatMessage>[...messages, message];
    if (contactId != null) {
      final String key = 'direct:$contactId';
      if (prefsForKey(key).hidden) {
        prefs = Map<String, ChatPrefs>.from(prefs)
          ..[key] = prefsForKey(key).copyWith(hidden: false);
      }
    }
    await _persist();
    await _dispatch(message);
  }

  Future<void> sendAttachment({
    required String path,
    required String name,
    required int size,
    required MessageKind kind,
    int durationMs = 0,
    String? contactId,
    String? roomId,
    String caption = '',
    String? albumId,
    int albumCount = 1,
  }) async {
    if (roomId != null && roomById(roomId)?.status != RoomStatus.active) {
      return;
    }
    final ChatMessage message = ChatMessage(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      text: caption,
      at: DateTime.now(),
      outgoing: true,
      kind: kind,
      contactId: contactId,
      roomId: roomId,
      filePath: path,
      fileName: name,
      fileSize: size,
      durationMs: durationMs,
      transferTotal: size == 0 ? 1 : (size / chunkSize).ceil(),
      albumId: albumId,
      albumCount: albumCount,
    );
    messages = <ChatMessage>[...messages, message];
    await _persist();
    await _dispatch(message);
  }

  /// Envoie plusieurs photos en un seul album, avec une légende unique.
  Future<void> sendAlbum({
    required List<String> paths,
    required List<int> sizes,
    String caption = '',
    String? contactId,
    String? roomId,
  }) async {
    if (paths.isEmpty) return;
    final String albumId =
        'album-${DateTime.now().microsecondsSinceEpoch.toString()}';
    for (int index = 0; index < paths.length; index += 1) {
      await sendAttachment(
        path: paths[index],
        name: 'photo-${index + 1}.jpg',
        size: sizes[index],
        kind: MessageKind.photo,
        contactId: contactId,
        roomId: roomId,
        caption: index == 0 ? caption : '',
        albumId: albumId,
        albumCount: paths.length,
      );
    }
  }

  /// Envoie une position approximative, sans réseau.
  Future<void> sendLocation({
    required double lat,
    required double lng,
    String? contactId,
    String? roomId,
  }) async {
    final ChatMessage message = ChatMessage(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      text: '$lat,$lng',
      at: DateTime.now(),
      outgoing: true,
      kind: MessageKind.location,
      contactId: contactId,
      roomId: roomId,
    );
    messages = <ChatMessage>[...messages, message];
    await _persist();
    await _dispatch(message);
  }

  Future<void> _dispatch(ChatMessage message) async {
    final List<MeshEndpoint> recipients = _recipientsFor(message);
    for (final MeshEndpoint endpoint in recipients) {
      final String? contactId = endpoint.contactId;
      if (contactId == null) continue;
      await _deliver(message, endpoint.id, contactId);
    }
    if (recipients.isEmpty &&
        message.contactId != null &&
        (message.kind == MessageKind.text ||
            message.kind == MessageKind.location)) {
      await _queueRelay(message, message.contactId!);
    }
  }

  Future<void> _deliver(
    ChatMessage message,
    String endpointId,
    String contactId,
  ) async {
    if (message.kind == MessageKind.location) {
      final List<String> parts = message.text.split(',');
      if (parts.length != 2) return;
      final String sealed = await _seal(contactId, <String, dynamic>{
        't': 'loc',
        'id': message.id,
        'lat': double.tryParse(parts[0]),
        'lng': double.tryParse(parts[1]),
        'at': message.at.millisecondsSinceEpoch,
        'room': message.roomId,
      });
      final bool sent = await mesh.sendTo(
        endpointId,
        Uint8List.fromList(utf8.encode(sealed)),
      );
      if (sent) {
        await _updateMessage(
          message.id,
          (ChatMessage item) => item.copyWith(state: MessageState.sent),
        );
      }
      return;
    }
    if (message.kind == MessageKind.text) {
      final String sealed = await _seal(contactId, <String, dynamic>{
        't': 'msg',
        'id': message.id,
        'text': message.text,
        'at': message.at.millisecondsSinceEpoch,
        'room': message.roomId,
        'reply': message.replyToId,
        'replyText': message.replyText,
        'replyName': message.replyName,
      });
      final bool sent = await mesh.sendTo(
        endpointId,
        Uint8List.fromList(utf8.encode(sealed)),
      );
      if (sent) {
        // L'accusé peut revenir avant la fin de l'envoi : ne jamais reculer d'état.
        await _updateMessage(
          message.id,
          (ChatMessage item) => item.copyWith(
            state: item.state.index < MessageState.sent.index
                ? MessageState.sent
                : item.state,
            contactId: item.contactId ?? contactId,
          ),
        );
        _scheduleRetry();
      } else {
        _scheduleRetry(immediate: true);
      }
      return;
    }
    await _startTransfer(message, endpointId, contactId);
  }

  Future<void> _updateMessage(
    String id,
    ChatMessage Function(ChatMessage) update,
  ) async {
    final int index = messages.indexWhere((ChatMessage item) => item.id == id);
    if (index < 0) return;
    messages = List<ChatMessage>.from(messages)
      ..[index] = update(messages[index]);
    _schedulePersist();
  }

  /// Fait avancer l'état d'un message sans jamais reculer (envoyé, remis, lu).
  Future<void> _advanceState(String messageId, MessageState next) async {
    final int index = messages.indexWhere(
      (ChatMessage item) => item.id == messageId,
    );
    if (index < 0) return;
    if (next.index <= messages[index].state.index) return;
    messages = List<ChatMessage>.from(messages)
      ..[index] = messages[index].copyWith(state: next);
    _schedulePersist();
    _scheduleRetry();
  }

  String? contactName(String? contactId) {
    if (contactId == null) return null;
    final String? alias = prefsForKey('direct:$contactId').alias;
    if (alias != null && alias.trim().isNotEmpty) return alias.trim();
    return contacts[contactId]?.name;
  }

  String? rawContactName(String? contactId) =>
      contactId == null ? null : contacts[contactId]?.name;

  static String conversationKey({String? contactId, String? roomId}) =>
      roomId != null ? 'room:$roomId' : 'direct:$contactId';

  ChatPrefs prefsForKey(String key) => prefs[key] ?? const ChatPrefs();

  ChatPrefs prefsFor({String? contactId, String? roomId}) =>
      prefsForKey(conversationKey(contactId: contactId, roomId: roomId));

  bool isBlocked(String contactId) => prefsForKey('direct:$contactId').blocked;

  // ---------------------------------------------------------------------------
  // Filtre de sécurité local
  // ---------------------------------------------------------------------------

  /// Fin du blocage automatique, ou null si le contact n'est pas bloqué.
  DateTime? autoBlockedUntil(String? contactId) {
    if (contactId == null) return null;
    final DateTime? until = autoBlocked[contactId];
    if (until == null) return null;
    if (!until.isAfter(DateTime.now())) {
      autoBlocked = Map<String, DateTime>.from(autoBlocked)..remove(contactId);
      _persist();
      return null;
    }
    return until;
  }

  bool isAutoBlocked(String? contactId) => autoBlockedUntil(contactId) != null;

  Future<void> unblockAuto(String contactId) async {
    autoBlocked = Map<String, DateTime>.from(autoBlocked)..remove(contactId);
    await _persist();
  }

  Future<void> applySafetyPreset(SafetySettings preset) async {
    safety = preset;
    await _persist();
  }

  Future<void> setSafetyLevel(SafetyCategory category, SafetyLevel level) async {
    safety = safety.withLevel(category, level);
    await _persist();
  }

  Future<void> setSafetyThresholds({
    int? autoBlockCount,
    int? autoBlockWindowMinutes,
    int? autoBlockDays,
  }) async {
    safety = safety.withThresholds(
      autoBlockCount: autoBlockCount,
      autoBlockWindowMinutes: autoBlockWindowMinutes,
      autoBlockDays: autoBlockDays,
    );
    await _persist();
  }

  Future<void> clearSafetyLog() async {
    safetyLog = <SafetyLogEntry>[];
    await _persist();
  }

  int safetyCountFor(String threadKey) {
    final DateTime limit = DateTime.now().subtract(const Duration(days: 7));
    return safetyLog
        .where(
          (SafetyLogEntry entry) =>
              entry.threadKey == threadKey && entry.at.isAfter(limit),
        )
        .length;
  }

  int get safetyWeekTotal {
    final DateTime limit = DateTime.now().subtract(const Duration(days: 7));
    return safetyLog
        .where((SafetyLogEntry entry) => entry.at.isAfter(limit))
        .length;
  }

  List<SafetyLogEntry> logsFor(String threadKey) => safetyLog
      .where((SafetyLogEntry entry) => entry.threadKey == threadKey)
      .toList();

  /// Analyse un message reçu. Retourne l'action et la règle la plus forte.
  Future<({SafetyLevel action, SafetyHit? hit})> _screenReceived({
    required String text,
    required String? fileName,
    required String? contactId,
    required String? roomId,
  }) async {
    if (!safety.enabled) {
      return (action: SafetyLevel.off, hit: null);
    }
    final String threadKey = conversationKey(
      contactId: contactId,
      roomId: roomId,
    );
    final DateTime now = DateTime.now();
    if (isAutoBlocked(contactId)) {
      final SafetyHit hit = const SafetyHit(
        category: SafetyCategory.behaviour,
        rule: 'auto-blocage',
        why: 'Ce contact est bloqué automatiquement après trop de messages filtrés.',
        weight: 3,
      );
      await _logSafety(
        hit: hit,
        action: SafetyLevel.block,
        threadKey: threadKey,
        contactId: contactId,
        text: text,
        fileName: fileName,
      );
      return (action: SafetyLevel.block, hit: hit);
    }

    // Rafale : nombre de messages reçus du même contact dans la dernière minute.
    final String burstKey = contactId ?? threadKey;
    final List<DateTime> recent = _recentIncoming.putIfAbsent(
      burstKey,
      () => <DateTime>[],
    );
    recent.removeWhere(
      (DateTime at) => now.difference(at) > const Duration(minutes: 1),
    );
    recent.add(now);

    // Même texte recopié : combien de discussions différentes en 10 minutes.
    final String normalized = text.trim().toLowerCase();
    int sameThreads = 0;
    if (normalized.isNotEmpty) {
      final List<(String, DateTime)> seen = _sameText.putIfAbsent(
        normalized,
        () => <(String, DateTime)>[],
      );
      seen.removeWhere(
        ((String, DateTime) row) =>
            now.difference(row.$2) > const Duration(minutes: 10),
      );
      sameThreads = seen.map(((String, DateTime) row) => row.$1).toSet().length;
      if (!seen.any(((String, DateTime) row) => row.$1 == threadKey)) {
        seen.add((threadKey, now));
        sameThreads += 1;
      }
    }

    final bool known =
        contactId != null &&
        messages.any(
          (ChatMessage item) =>
              item.contactId == contactId || item.roomId == roomId,
        );
    final List<SafetyHit> hits = SafetyEngine.inspect(
      SafetyInput(
        text: text,
        fileName: fileName,
        unknownContact: !known,
        burstCount: recent.length,
        sameTextThreads: sameThreads,
      ),
    );
    final SafetyLevel action = safetyAction(hits, safety);
    final SafetyHit? hit = strongestHit(hits, safety);
    if (action == SafetyLevel.off || hit == null) {
      return (action: SafetyLevel.off, hit: null);
    }
    await _logSafety(
      hit: hit,
      action: action,
      threadKey: threadKey,
      contactId: contactId,
      text: text,
      fileName: fileName,
    );
    if (action == SafetyLevel.block &&
        safety.behaviour == SafetyLevel.block &&
        hit.category == SafetyCategory.behaviour) {
      await _maybeAutoBlock(contactId, threadKey);
    }
    return (action: action, hit: hit);
  }

  Future<void> _logSafety({
    required SafetyHit hit,
    required SafetyLevel action,
    required String threadKey,
    required String? contactId,
    required String text,
    required String? fileName,
  }) async {
    safetyLog = <SafetyLogEntry>[
      SafetyLogEntry(
        at: DateTime.now(),
        threadKey: threadKey,
        conversation:
            contactName(contactId) ??
            roomById(threadKey.replaceFirst('room:', ''))?.name ??
            'Discussion',
        category: hit.category,
        rule: hit.rule,
        action: action,
        excerpt: safetyExcerpt(
          text.isNotEmpty ? text : (fileName ?? 'Fichier reçu'),
        ),
        contactId: contactId,
      ),
      ...safetyLog,
    ].take(200).toList();
    await _persist();
  }

  /// Bloque 7 jours si trop de messages filtrés en peu de temps.
  Future<void> _maybeAutoBlock(String? contactId, String threadKey) async {
    if (contactId == null) return;
    final DateTime limit = DateTime.now().subtract(
      Duration(minutes: safety.autoBlockWindowMinutes),
    );
    final int count = safetyLog
        .where(
          (SafetyLogEntry entry) =>
              entry.contactId == contactId &&
              entry.action == SafetyLevel.block &&
              entry.at.isAfter(limit),
        )
        .length;
    if (count < safety.autoBlockCount) return;
    autoBlocked = Map<String, DateTime>.from(autoBlocked)
      ..[contactId] = DateTime.now().add(Duration(days: safety.autoBlockDays));
    await _persist();
  }

  List<NearbyContact> get blockedContacts =>
      contacts.values.where((NearbyContact item) => isBlocked(item.id)).toList()
        ..sort(
          (NearbyContact a, NearbyContact b) =>
              contactName(a.id)!.compareTo(contactName(b.id)!),
        );

  Future<void> updatePrefs(
    String key,
    ChatPrefs Function(ChatPrefs) update,
  ) async {
    prefs = Map<String, ChatPrefs>.from(prefs)
      ..[key] = update(prefsForKey(key));
    await _persist();
  }

  Future<void> setPinned({String? contactId, String? roomId}) async {
    final String key = conversationKey(contactId: contactId, roomId: roomId);
    await updatePrefs(
      key,
      (ChatPrefs item) => item.copyWith(pinned: !item.pinned),
    );
  }

  Future<void> setArchived({
    String? contactId,
    String? roomId,
    bool? value,
  }) async {
    final String key = conversationKey(contactId: contactId, roomId: roomId);
    await updatePrefs(
      key,
      (ChatPrefs item) => item.copyWith(archived: value ?? !item.archived),
    );
  }

  Future<void> setMuted({
    String? contactId,
    String? roomId,
    bool? value,
  }) async {
    final String key = conversationKey(contactId: contactId, roomId: roomId);
    await updatePrefs(
      key,
      (ChatPrefs item) => item.copyWith(muted: value ?? !item.muted),
    );
  }

  Future<void> setUnread({
    String? contactId,
    String? roomId,
    bool value = true,
  }) async {
    final String key = conversationKey(contactId: contactId, roomId: roomId);
    await updatePrefs(key, (ChatPrefs item) => item.copyWith(unread: value));
  }

  Future<void> setDraft({
    String? contactId,
    String? roomId,
    required String draft,
  }) async {
    final String key = conversationKey(contactId: contactId, roomId: roomId);
    await updatePrefs(key, (ChatPrefs item) => item.copyWith(draft: draft));
  }

  Future<void> renameContact(String contactId, String alias) async {
    await updatePrefs(
      'direct:$contactId',
      (ChatPrefs item) =>
          item.copyWith(alias: alias.trim().isEmpty ? null : alias.trim()),
    );
  }

  Future<void> setBlocked(String contactId, bool value) async {
    await updatePrefs(
      'direct:$contactId',
      (ChatPrefs item) => item.copyWith(blocked: value),
    );
  }

  /// Messages épinglés d'une conversation, du plus récent au plus ancien.
  List<ChatMessage> pinnedFor({String? contactId, String? roomId}) {
    return messages
        .where(
          (ChatMessage item) =>
              item.pinned &&
              !item.deleted &&
              (roomId != null
                  ? item.roomId == roomId
                  : item.roomId == null && item.contactId == contactId),
        )
        .toList()
      ..sort((ChatMessage a, ChatMessage b) => b.at.compareTo(a.at));
  }

  Future<void> unpinAll({String? contactId, String? roomId}) async {
    messages = messages
        .map(
          (ChatMessage item) =>
              item.pinned &&
                  (roomId != null
                      ? item.roomId == roomId
                      : item.roomId == null && item.contactId == contactId)
              ? item.copyWith(pinned: false)
              : item,
        )
        .toList();
    await _persist();
  }

  Future<void> togglePinMessage(String messageId) async {
    messages = messages
        .map(
          (ChatMessage item) =>
              item.id == messageId ? item.copyWith(pinned: !item.pinned) : item,
        )
        .toList();
    await _persist();
  }

  Future<void> deleteMessages(List<String> ids) async {
    final Set<String> set = ids.toSet();
    messages = messages
        .where((ChatMessage item) => !set.contains(item.id))
        .toList();
    await _persist();
  }

  Future<void> deleteConversation({String? contactId, String? roomId}) async {
    final List<ChatMessage> removed = messages
        .where(
          (ChatMessage item) => roomId != null
              ? item.roomId == roomId
              : item.roomId == null && item.contactId == contactId,
        )
        .toList();
    for (final ChatMessage item in removed) {
      final String? path = item.filePath;
      if (path == null || path.isEmpty) continue;
      try {
        final File file = File(path);
        if (await file.exists()) await file.delete();
      } on Object {
        // ignore
      }
    }
    messages = messages
        .where(
          (ChatMessage item) => roomId != null
              ? item.roomId != roomId
              : item.roomId != null || item.contactId != contactId,
        )
        .toList();
    final String key = conversationKey(contactId: contactId, roomId: roomId);
    prefs = Map<String, ChatPrefs>.from(prefs)
      ..[key] = prefsForKey(key)
          .copyWith(hidden: true, pinned: false, unread: false);
    await _persist();
  }

  List<ChatMessage> messagesFor({String? contactId, String? roomId}) {
    if (roomId != null) {
      return messages
          .where((ChatMessage item) => item.roomId == roomId)
          .toList();
    }
    return messages
        .where(
          (ChatMessage item) =>
              item.roomId == null && item.contactId == contactId,
        )
        .toList();
  }

  int unreadFor({String? contactId, String? roomId}) {
    final List<ChatMessage> thread = messagesFor(
      contactId: contactId,
      roomId: roomId,
    );
    final int count = thread
        .where(
          (ChatMessage item) =>
              !item.outgoing && item.state != MessageState.read,
        )
        .length;
    final bool manual = prefsFor(contactId: contactId, roomId: roomId).unread;
    return count > 0 ? count : (manual ? 1 : 0);
  }

  int get totalUnread {
    int total = 0;
    for (final ConversationSummary item in conversations) {
      if (item.archived) continue;
      total += item.unread;
    }
    return total;
  }

  ChatMessage? lastMessageFor({String? contactId, String? roomId}) {
    final List<ChatMessage> thread = messagesFor(
      contactId: contactId,
      roomId: roomId,
    );
    return thread.isEmpty ? null : thread.last;
  }

  List<ConversationSummary> get conversations {
    final List<ConversationSummary> list = <ConversationSummary>[];
    final Set<String> ids = <String>{
      ...contacts.keys,
      for (final ChatMessage item in messages)
        if (item.roomId == null && item.contactId != null) item.contactId!,
    };
    for (final String id in ids) {
      final ChatPrefs pref = prefsForKey('direct:$id');
      if (pref.blocked) continue;
      final ChatMessage? last = lastMessageFor(contactId: id);
      if (pref.hidden && last == null) continue;
      list.add(
        ConversationSummary(
          key: 'direct:$id',
          id: id,
          title: contactName(id) ?? 'Contact Bluechat',
          isRoom: false,
          subtitle: last == null ? 'Aucun message' : BcFormat.preview(last),
          lastAt: last?.at,
          unread: unreadFor(contactId: id),
          pinned: pref.pinned,
          archived: pref.archived,
          muted: pref.muted,
          draft: pref.draft,
          online: mesh.endpointForContact(id)?.connected == true,
          pending:
              last != null &&
              last.outgoing &&
              last.state == MessageState.queued,
        ),
      );
    }
    for (final Room room in activeRooms) {
      final ChatPrefs pref = prefsForKey('room:${room.id}');
      final ChatMessage? last = lastMessageFor(roomId: room.id);
      list.add(
        ConversationSummary(
          key: 'room:${room.id}',
          id: room.id,
          title: room.name,
          isRoom: true,
          subtitle: last == null
              ? '${room.members.length + 1} membres'
              : BcFormat.preview(last),
          lastAt: last?.at,
          unread: unreadFor(roomId: room.id),
          pinned: pref.pinned,
          archived: pref.archived,
          muted: pref.muted,
          draft: pref.draft,
        ),
      );
    }
    list.sort((ConversationSummary a, ConversationSummary b) {
      if (a.pinned != b.pinned) return a.pinned ? -1 : 1;
      final DateTime at = a.lastAt ?? DateTime.fromMillisecondsSinceEpoch(0);
      final DateTime bt = b.lastAt ?? DateTime.fromMillisecondsSinceEpoch(0);
      return bt.compareTo(at);
    });
    return list;
  }

  Future<void> _handleIncomingLocation(
    String contactId,
    Map<String, dynamic> inner,
  ) async {
    final String? id = inner['id'] as String?;
    final num? lat = inner['lat'] as num?;
    final num? lng = inner['lng'] as num?;
    if (id == null || lat == null || lng == null) return;
    if (isBlocked(contactId) || isAutoBlocked(contactId)) return;
    final String? roomId = inner['room'] as String?;
    if (roomId != null) {
      await _ensureRoomFromWire(roomId, inner, contactId);
    }
    if (messages.any((ChatMessage item) => item.id == id)) return;
    final ChatMessage message = ChatMessage(
      id: id,
      text: '${lat.toDouble()},${lng.toDouble()}',
      at: DateTime.fromMillisecondsSinceEpoch(
        (inner['at'] as int?) ?? DateTime.now().millisecondsSinceEpoch,
      ),
      outgoing: false,
      kind: MessageKind.location,
      contactId: contactId,
      roomId: roomId,
      state: MessageState.delivered,
    );
    messages = <ChatMessage>[...messages, message];
    await _persist();
    await _notifyFor(message);
  }

  Future<void> _handleIncomingText(
    String endpointId,
    String contactId,
    Map<String, dynamic> inner,
  ) async {
    final String? id = inner['id'] as String?;
    final String? text = inner['text'] as String?;
    if (id == null || text == null || text.trim().isEmpty) return;

    final String? roomId = inner['room'] as String?;
    if (roomId != null) {
      await _ensureRoomFromWire(roomId, inner, contactId);
    }

    if (isBlocked(contactId)) {
      await _sendAck(endpointId, contactId, id, MessageState.delivered);
      return;
    }
    final bool known = messages.any((ChatMessage item) => item.id == id);
    final String key = 'direct:$contactId';
    if (prefsForKey(key).hidden) {
      prefs = Map<String, ChatPrefs>.from(prefs)
        ..[key] = prefsForKey(key).copyWith(hidden: false);
    }
    SafetyLevel screenedLevel = SafetyLevel.off;
    SafetyHit? screenedHit;
    if (!known) {
      final ({SafetyLevel action, SafetyHit? hit}) screened =
          await _screenReceived(
            text: text,
            fileName: null,
            contactId: contactId,
            roomId: roomId,
          );
      if (screened.action == SafetyLevel.block) {
        // Le message reste dans le journal local. L'expéditeur voit « remis ».
        await _sendAck(endpointId, contactId, id, MessageState.delivered);
        return;
      }
      screenedLevel = screened.action;
      screenedHit = screened.hit;
    }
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
          roomId: roomId,
          replyToId: inner['reply'] as String?,
          replyText: inner['replyText'] as String?,
          replyName: inner['replyName'] as String?,
          safetyLevel: screenedLevel,
          safetyRule: screenedHit?.rule,
          safetyWhy: screenedHit?.why,
          safetyCategory: screenedHit?.category,
        ),
      ];
      await _persist();
      await _notifyFor(messages.last);
    }
    await _sendAck(endpointId, contactId, id, MessageState.delivered);
  }

  Future<void> _handleAck(Map<String, dynamic> inner) async {
    final String? id = inner['id'] as String?;
    if (id == null) return;
    final int index = messages.indexWhere((ChatMessage item) => item.id == id);
    if (index < 0 || !messages[index].outgoing) return;
    await _advanceState(id, MessageState.fromId(inner['s'] as String?));
  }

  Future<void> _handleDelete(Map<String, dynamic> inner) async {
    final String? id = inner['id'] as String?;
    if (id == null) return;
    final int index = messages.indexWhere((ChatMessage item) => item.id == id);
    if (index < 0) return;
    messages = List<ChatMessage>.from(messages)
      ..[index] = messages[index].copyWith(deleted: true, filePath: null);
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
  // Réactions et modifications
  // ---------------------------------------------------------------------------

  /// Ajoute, remplace ou enlève la réaction de ce téléphone.
  Future<void> setReaction(String messageId, String emoji) async {
    final int index = messages.indexWhere(
      (ChatMessage item) => item.id == messageId,
    );
    if (index < 0) return;
    final ChatMessage message = messages[index];
    final Map<String, String> reactions = Map<String, String>.from(
      message.reactions,
    );
    final Map<String, String> names = Map<String, String>.from(
      message.reactionNames,
    );
    final String next = reactions['me'] == emoji ? '' : emoji;
    if (next.isEmpty) {
      reactions.remove('me');
      names.remove('me');
    } else {
      reactions['me'] = next;
      names['me'] = displayName;
    }
    messages = List<ChatMessage>.from(messages)
      ..[index] = message.copyWith(
        reactions: reactions,
        reactionNames: names,
      );
    await _persist();
    await _queueControl(
      message: message,
      kind: 'react',
      emoji: next,
    );
  }

  /// Liste les personnes qui ont réagi, avec leur émoji.
  List<(String, String)> reactionPeople(ChatMessage message) {
    final List<(String, String)> list = <(String, String)>[];
    for (final MapEntry<String, String> entry in message.reactions.entries) {
      final String stored = message.reactionNames[entry.key] ?? '';
      final String name = entry.key == 'me'
          ? 'Moi'
          : (stored.isNotEmpty
                ? stored
                : (contactName(entry.key) ?? 'Quelqu\'un'));
      list.add((entry.value, name));
    }
    return list;
  }

  /// Modifie son propre texte, pendant 48 heures au maximum.
  Future<bool> editMessage(String messageId, String text) async {
    final int index = messages.indexWhere(
      (ChatMessage item) => item.id == messageId,
    );
    if (index < 0) return false;
    final ChatMessage message = messages[index];
    if (!message.editable) return false;
    final String clean = text.trim();
    if (clean.isEmpty) return false;
    messages = List<ChatMessage>.from(messages)
      ..[index] = message.copyWith(
        text: clean,
        edited: true,
        editedAt: DateTime.now(),
      );
    await _persist();
    await _queueControl(message: message, kind: 'edit', text: clean);
    return true;
  }

  Future<void> _handleReaction(
    String contactId,
    Map<String, dynamic> inner,
  ) async {
    final String? id = inner['id'] as String?;
    if (id == null) return;
    final int index = messages.indexWhere(
      (ChatMessage item) => item.id == id,
    );
    if (index < 0) return;
    final String emoji = (inner['emoji'] as String?) ?? '';
    final Map<String, String> reactions = Map<String, String>.from(
      messages[index].reactions,
    );
    final Map<String, String> names = Map<String, String>.from(
      messages[index].reactionNames,
    );
    if (emoji.isEmpty) {
      reactions.remove(contactId);
    } else {
      reactions[contactId] = emoji;
      final String sent = (inner['name'] as String?) ?? '';
      names[contactId] = sent.isNotEmpty
          ? sent
          : (contactName(contactId) ?? 'Quelqu\'un');
    }
    messages = List<ChatMessage>.from(messages)
      ..[index] = messages[index].copyWith(
        reactions: reactions,
        reactionNames: names,
      );
    await _persist();
  }

  Future<void> _handleEdit(
    String contactId,
    Map<String, dynamic> inner,
  ) async {
    final String? id = inner['id'] as String?;
    final String? text = (inner['text'] as String?)?.trim();
    if (id == null || text == null || text.isEmpty) return;
    final int index = messages.indexWhere(
      (ChatMessage item) => item.id == id,
    );
    if (index < 0) return;
    messages = List<ChatMessage>.from(messages)
      ..[index] = messages[index].copyWith(
        text: text,
        edited: true,
        editedAt: DateTime.now(),
      );
    await _persist();
  }

  /// Destinataires d'un contrôle : le contact, ou tous les membres du salon.
  List<String> _controlTargets(ChatMessage message) {
    if (message.roomId != null) {
      final Room? room = roomById(message.roomId!);
      return room == null ? <String>[] : List<String>.from(room.members);
    }
    if (message.contactId != null) return <String>[message.contactId!];
    return <String>[];
  }

  Future<void> _queueControl({
    required ChatMessage message,
    required String kind,
    String emoji = '',
    String text = '',
  }) async {
    for (final String target in _controlTargets(message)) {
      final Map<String, dynamic> entry = <String, dynamic>{
        'id': '${DateTime.now().microsecondsSinceEpoch}-$target',
        'to': target,
        'kind': kind,
        'mid': message.id,
        'emoji': emoji,
        'text': text,
        'at': DateTime.now().millisecondsSinceEpoch,
      };
      final bool sent = await _sendControlEntry(entry);
      if (!sent) {
        outbox = <Map<String, dynamic>>[
          entry,
          ...outbox.where(
            (Map<String, dynamic> item) =>
                !(item['to'] == target &&
                    item['mid'] == message.id &&
                    item['kind'] == kind),
          ),
        ];
        await _persist();
      }
    }
  }

  Future<bool> _sendControlEntry(Map<String, dynamic> entry) async {
    final String? target = entry['to'] as String?;
    if (target == null) return false;
    final MeshEndpoint? endpoint = mesh.endpointForContact(target);
    if (endpoint == null) return false;
    final String kind = (entry['kind'] as String?) ?? '';
    final Map<String, dynamic> payload = switch (kind) {
      'react' => <String, dynamic>{
        't': 'react',
        'id': entry['mid'],
        'emoji': entry['emoji'],
        'name': displayName,
      },
      'delete' => <String, dynamic>{'t': 'delete', 'id': entry['mid']},
      _ => <String, dynamic>{
        't': 'edit',
        'id': entry['mid'],
        'text': entry['text'],
      },
    };
    final String sealed = await _seal(target, payload);
    return mesh.sendTo(
      endpoint.id,
      Uint8List.fromList(utf8.encode(sealed)),
    );
  }

  /// Renvoie les contrôles qui attendaient un contact à portée.
  /// Transfère des messages vers des contacts ou des salons.
  /// Renvoie les noms des destinataires touchés.
  Future<List<String>> transferMessages(
    List<String> messageIds,
    List<String> destinations,
  ) async {
    final List<String> names = <String>[];
    for (final String destination in destinations) {
      final bool room = destination.startsWith('room:');
      final String id = destination.substring(destination.indexOf(':') + 1);
      final String? destinationName = room
          ? roomById(id)?.name
          : contactName(id);
      if (destinationName != null) names.add(destinationName);
      for (final String messageId in messageIds) {
        final ChatMessage? message = messages
            .where((ChatMessage item) => item.id == messageId)
            .firstOrNull;
        if (message == null || message.deleted) continue;
        final bool online = room
            ? _roomHasEndpoint(id)
            : mesh.endpointForContact(id) != null;
        if (!online) {
          _queueTransfer(destination, messageId);
          continue;
        }
        if (room) {
          await _sendTransferCopy(message, roomId: id);
        } else {
          await _sendTransferCopy(message, contactId: id);
        }
      }
    }
    await _persist();
    return names;
  }

  bool _roomHasEndpoint(String roomId) =>
      _recipientsFor(
        ChatMessage(
          id: '',
          text: '',
          at: DateTime.now(),
          outgoing: true,
          state: MessageState.sent,
          roomId: roomId,
        ),
      ).isNotEmpty;

  void _queueTransfer(String destination, String messageId) {
    final bool exists = transfers.any(
      (Map<String, dynamic> item) =>
          item['to'] == destination && item['mid'] == messageId,
    );
    if (exists) return;
    transfers = <Map<String, dynamic>>[
      <String, dynamic>{
        'id': '${DateTime.now().microsecondsSinceEpoch}-$destination',
        'to': destination,
        'mid': messageId,
        'at': DateTime.now().millisecondsSinceEpoch,
      },
      ...transfers,
    ].take(200).toList();
  }

  Future<void> _sendTransferCopy(
    ChatMessage message, {
    String? contactId,
    String? roomId,
  }) async {
    if (message.kind == MessageKind.text) {
      if (message.text.trim().isEmpty) return;
      await sendText(message.text, contactId: contactId, roomId: roomId);
      return;
    }
    final String? path = message.filePath;
    if (path == null || !File(path).existsSync()) return;
    await sendAttachment(
      path: path,
      name: message.fileName ?? 'fichier',
      size: message.fileSize,
      kind: message.kind,
      durationMs: message.durationMs,
      contactId: contactId,
      roomId: roomId,
      caption: message.text,
    );
  }

  /// Supprime une sélection, mais seulement les messages envoyés par nous.
  Future<int> deleteOwnMessages(List<String> ids) async {
    final Set<String> own = messages
        .where(
          (ChatMessage item) =>
              ids.contains(item.id) && item.outgoing && !item.deleted,
        )
        .map((ChatMessage item) => item.id)
        .toSet();
    if (own.isEmpty) return 0;
    messages = messages.where((ChatMessage item) => !own.contains(item.id)).toList();
    await _persist();
    return own.length;
  }

  /// Renvoie les transferts qui attendaient un destinataire à portée.
  Future<void> _flushTransfers() async {
    if (transfers.isEmpty) return;
    final List<Map<String, dynamic>> pending = List<Map<String, dynamic>>.from(
      transfers,
    );
    for (final Map<String, dynamic> entry in pending) {
      final String? destination = entry['to'] as String?;
      final String? messageId = entry['mid'] as String?;
      if (destination == null || messageId == null) continue;
      final bool room = destination.startsWith('room:');
      final String id = destination.substring(destination.indexOf(':') + 1);
      final bool online = room
          ? _roomHasEndpoint(id)
          : mesh.endpointForContact(id) != null;
      if (!online) continue;
      final ChatMessage? message = messages
          .where((ChatMessage item) => item.id == messageId)
          .firstOrNull;
      if (message == null || message.deleted) {
        transfers = transfers
            .where((Map<String, dynamic> item) => item['id'] != entry['id'])
            .toList();
        continue;
      }
      if (room) {
        await _sendTransferCopy(message, roomId: id);
      } else {
        await _sendTransferCopy(message, contactId: id);
      }
      transfers = transfers
          .where((Map<String, dynamic> item) => item['id'] != entry['id'])
          .toList();
      await _persist();
    }
  }

  Future<void> _flushOutbox() async {
    await _flushTransfers();
    if (outbox.isEmpty) return;
    final List<Map<String, dynamic>> pending = List<Map<String, dynamic>>.from(
      outbox,
    );
    for (final Map<String, dynamic> entry in pending) {
      final bool sent = await _sendControlEntry(entry);
      if (sent) {
        outbox = outbox
            .where((Map<String, dynamic> item) => item['id'] != entry['id'])
            .toList();
      }
    }
    await _persist();
  }

  Future<void> flushQueue(String endpointId) async {
    final String? contactId = _endpointContacts[endpointId];
    if (contactId == null) return;
    final List<ChatMessage> queue = messages
        .where(
          (ChatMessage item) =>
              item.state == MessageState.queued && _appliesTo(item, contactId),
        )
        .toList();
    for (final ChatMessage message in queue) {
      await _deliver(message, endpointId, contactId);
    }
  }

  /// Marque les messages reçus comme lus et prévient l'expéditeur.
  Future<void> markConversationRead({String? contactId, String? roomId}) async {
    final String key = conversationKey(contactId: contactId, roomId: roomId);
    if (prefsForKey(key).unread) {
      await updatePrefs(key, (ChatPrefs item) => item.copyWith(unread: false));
    }
    final List<ChatMessage> unread = messages
        .where(
          (ChatMessage item) =>
              !item.outgoing &&
              item.state != MessageState.read &&
              (roomId != null
                  ? item.roomId == roomId
                  : item.roomId == null && item.contactId == contactId),
        )
        .toList();
    if (unread.isEmpty) return;
    final int disappear = prefsForKey(key).disappearSeconds;
    final DateTime until = DateTime.now().add(Duration(seconds: disappear));
    messages = messages
        .map(
          (ChatMessage item) =>
              !item.outgoing &&
                  item.state != MessageState.read &&
                  (roomId != null
                      ? item.roomId == roomId
                      : item.roomId == null && item.contactId == contactId)
              ? item.copyWith(
                  state: MessageState.read,
                  expiresAt: disappear > 0 ? until : null,
                )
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

  Future<void> deleteForMe(String messageId) async {
    messages = messages
        .where((ChatMessage item) => item.id != messageId)
        .toList();
    await _persist();
  }

  Future<void> deleteForAll(String messageId) async {
    final ChatMessage? message = messages
        .where((ChatMessage item) => item.id == messageId)
        .firstOrNull;
    if (message == null || !message.outgoing) return;
    messages = messages
        .map(
          (ChatMessage item) => item.id == messageId
              ? item.copyWith(deleted: true, filePath: null)
              : item,
        )
        .toList();
    await _persist();
    // Passe par la file : si l'autre appareil est loin, la demande part à la
    // reconnexion, comme les réactions et les modifications.
    await _queueControl(message: message, kind: 'delete');
  }

  // ---------------------------------------------------------------------------
  // Salons
  // ---------------------------------------------------------------------------

  Room? roomById(String id) =>
      rooms.where((Room room) => room.id == id).firstOrNull;

  List<Room> get activeRooms =>
      rooms.where((Room room) => room.status == RoomStatus.active).toList();

  List<Room> get invitations =>
      rooms.where((Room room) => room.status == RoomStatus.invited).toList();

  Future<void> _saveRoom(Room room) async {
    final int index = rooms.indexWhere((Room item) => item.id == room.id);
    if (index < 0) {
      rooms = <Room>[...rooms, room];
    } else {
      rooms = List<Room>.from(rooms)..[index] = room;
    }
    await _persist();
  }

  Future<void> setRoomPhoto(String roomId, String? path) async {
    final Room? room = roomById(roomId);
    if (room == null) return;
    final Room updated = path == null
        ? room.copyWith(clearPhoto: true)
        : room.copyWith(photoPath: path);
    await _saveRoom(updated);
  }

  Future<Room> createRoom(String name, List<String> contactIds) async {
    final DateTime now = DateTime.now();
    final Room room = Room(
      id: 'room-${now.microsecondsSinceEpoch}',
      name: name.trim().isEmpty ? 'Salon' : name.trim(),
      ownerId: 'me',
      members: List<String>.from(contactIds),
      memberNames: <String, String>{
        for (final String id in contactIds)
          if (contacts[id] != null) id: contacts[id]!.name,
      },
      createdAt: now,
    );
    await _saveRoom(room);
    for (final String contactId in contactIds) {
      await _sendRoomInvite(room, contactId);
    }
    return room;
  }

  Future<void> _sendRoomInvite(Room room, String contactId) async {
    final MeshEndpoint? endpoint = mesh.endpointForContact(contactId);
    if (endpoint == null) return;
    final String sealed = await _seal(contactId, <String, dynamic>{
      't': 'roomInvite',
      'roomId': room.id,
      'roomName': room.name,
      'owner': displayName,
    });
    await mesh.sendTo(endpoint.id, Uint8List.fromList(utf8.encode(sealed)));
  }

  Future<void> _broadcastRoom(Room room) async {
    for (final String memberId in room.members) {
      final MeshEndpoint? endpoint = mesh.endpointForContact(memberId);
      if (endpoint == null) continue;
      final String sealed = await _seal(memberId, <String, dynamic>{
        't': 'roomState',
        'roomId': room.id,
        'roomName': room.name,
        'owner': displayName,
        'members': room.members
            .map(
              (String id) => <String, dynamic>{
                'id': id,
                'name':
                    room.memberNames[id] ?? contacts[id]?.name ?? 'Appareil',
              },
            )
            .toList(),
      });
      await mesh.sendTo(endpoint.id, Uint8List.fromList(utf8.encode(sealed)));
    }
  }

  Future<void> inviteToRoom(String roomId, String contactId) async {
    final Room? room = roomById(roomId);
    if (room == null) return;
    final Map<String, String> names = Map<String, String>.from(room.memberNames)
      ..[contactId] = contacts[contactId]?.name ?? 'Appareil';
    final Room updated = room.copyWith(
      members: <String>[
        ...room.members,
        if (!room.members.contains(contactId)) contactId,
      ],
      memberNames: names,
    );
    await _saveRoom(updated);
    await _sendRoomInvite(updated, contactId);
    await _broadcastRoom(updated);
  }

  Future<void> requestJoin(String roomId) async {
    final Room? room = roomById(roomId);
    if (room == null) return;
    await _saveRoom(room.copyWith(status: RoomStatus.requested));
    final MeshEndpoint? endpoint = mesh.endpointForContact(room.ownerId);
    if (endpoint == null) return;
    final String sealed = await _seal(room.ownerId, <String, dynamic>{
      't': 'roomRequest',
      'roomId': room.id,
      'roomName': room.name,
      'name': displayName,
    });
    await mesh.sendTo(endpoint.id, Uint8List.fromList(utf8.encode(sealed)));
  }

  Future<void> acceptJoin(String roomId, String contactId) async {
    final Room? room = roomById(roomId);
    if (room == null) return;
    final String name =
        room.requests
            .where((RoomRequest item) => item.contactId == contactId)
            .firstOrNull
            ?.name ??
        contacts[contactId]?.name ??
        'Appareil';
    final Room updated = room.copyWith(
      members: <String>[
        ...room.members,
        if (!room.members.contains(contactId)) contactId,
      ],
      memberNames: <String, String>{...room.memberNames, contactId: name},
      requests: room.requests
          .where((RoomRequest item) => item.contactId != contactId)
          .toList(),
    );
    await _saveRoom(updated);
    await _broadcastRoom(updated);
    final MeshEndpoint? endpoint = mesh.endpointForContact(contactId);
    if (endpoint != null) {
      final String sealed = await _seal(contactId, <String, dynamic>{
        't': 'roomState',
        'roomId': updated.id,
        'roomName': updated.name,
        'owner': displayName,
        'members': updated.members
            .map(
              (String id) => <String, dynamic>{
                'id': id,
                'name':
                    updated.memberNames[id] ?? contacts[id]?.name ?? 'Appareil',
              },
            )
            .toList(),
      });
      await mesh.sendTo(endpoint.id, Uint8List.fromList(utf8.encode(sealed)));
    }
  }

  Future<void> refuseJoin(String roomId, String contactId) async {
    final Room? room = roomById(roomId);
    if (room == null) return;
    await _saveRoom(
      room.copyWith(
        requests: room.requests
            .where((RoomRequest item) => item.contactId != contactId)
            .toList(),
      ),
    );
    final MeshEndpoint? endpoint = mesh.endpointForContact(contactId);
    if (endpoint == null) return;
    final String sealed = await _seal(contactId, <String, dynamic>{
      't': 'roomDenied',
      'roomId': room.id,
    });
    await mesh.sendTo(endpoint.id, Uint8List.fromList(utf8.encode(sealed)));
  }

  /// Retire un membre. Réservé au créateur du salon.
  Future<void> removeRoomMember(String roomId, String contactId) async {
    final Room? room = roomById(roomId);
    if (room == null || !room.isOwner) return;
    if (!room.members.contains(contactId)) return;
    final String name =
        room.memberNames[contactId] ??
        contacts[contactId]?.name ??
        'Appareil';
    final Room updated = room.copyWith(
      members: room.members
          .where((String id) => id != contactId)
          .toList(),
      memberNames: Map<String, String>.from(room.memberNames)
        ..remove(contactId),
    );
    await _saveRoom(updated);
    // Le membre retiré reçoit l'ordre directement, sans serveur.
    final MeshEndpoint? endpoint = mesh.endpointForContact(contactId);
    if (endpoint != null) {
      final String sealed = await _seal(contactId, <String, dynamic>{
        't': 'roomRemove',
        'roomId': room.id,
      });
      await mesh.sendTo(
        endpoint.id,
        Uint8List.fromList(utf8.encode(sealed)),
      );
    }
    await _broadcastRoom(updated);
    roomLog = <Map<String, dynamic>>[
      <String, dynamic>{
        'at': DateTime.now().millisecondsSinceEpoch,
        'room': room.id,
        'roomName': room.name,
        'action': 'retrait',
        'actor': displayName,
        'target': name,
      },
      ...roomLog,
    ].take(200).toList();
    await _persist();
  }

  Future<void> _handleRoomRemoved(
    String contactId,
    Map<String, dynamic> inner,
  ) async {
    final String? roomId = inner['roomId'] as String?;
    if (roomId == null) return;
    final Room? room = roomById(roomId);
    if (room == null || room.isOwner) return;
    await _saveRoom(room.copyWith(status: RoomStatus.removed));
    roomLog = <Map<String, dynamic>>[
      <String, dynamic>{
        'at': DateTime.now().millisecondsSinceEpoch,
        'room': room.id,
        'roomName': room.name,
        'action': 'retrait-subi',
        'actor': contactName(contactId) ?? 'Le créateur',
        'target': displayName,
      },
      ...roomLog,
    ].take(200).toList();
    await _persist();
  }

  Future<void> leaveRoom(String roomId) async {
    final Room? room = roomById(roomId);
    if (room == null) return;
    final Room updated = room.copyWith(status: RoomStatus.denied);
    await _saveRoom(updated);
    if (room.isOwner) return;
    final String ownerId = room.ownerId;
    final MeshEndpoint? endpoint = mesh.endpointForContact(ownerId);
    if (endpoint == null) return;
    final String sealed = await _seal(ownerId, <String, dynamic>{
      't': 'roomDenied',
      'roomId': room.id,
    });
    await mesh.sendTo(endpoint.id, Uint8List.fromList(utf8.encode(sealed)));
  }

  Future<void> _handleRoomInvite(
    String contactId,
    Map<String, dynamic> inner,
  ) async {
    final String? roomId = inner['roomId'] as String?;
    if (roomId == null) return;
    final Room? existing = roomById(roomId);
    if (existing != null && existing.status == RoomStatus.active) return;
    final Room room = Room(
      id: roomId,
      name: (inner['roomName'] as String?) ?? 'Salon',
      ownerId: contactId,
      members: <String>[contactId],
      memberNames: <String, String>{
        contactId: (inner['owner'] as String?) ?? 'Appareil',
      },
      status: RoomStatus.invited,
      createdAt: DateTime.now(),
    );
    await _saveRoom(room);
  }

  Future<void> _handleRoomRequest(
    String contactId,
    Map<String, dynamic> inner,
  ) async {
    final String? roomId = inner['roomId'] as String?;
    if (roomId == null) return;
    Room? room = roomById(roomId);
    if (room == null) {
      room = Room(
        id: roomId,
        name: (inner['roomName'] as String?) ?? 'Salon',
        ownerId: 'me',
        createdAt: DateTime.now(),
      );
    }
    final String name =
        (inner['name'] as String?) ?? contacts[contactId]?.name ?? 'Appareil';
    final Room updated = room.copyWith(
      requests: <RoomRequest>[
        ...room.requests.where(
          (RoomRequest item) => item.contactId != contactId,
        ),
        RoomRequest(contactId: contactId, name: name),
      ],
    );
    await _saveRoom(updated);
  }

  Future<void> _handleRoomState(Map<String, dynamic> inner) async {
    final String? roomId = inner['roomId'] as String?;
    if (roomId == null) return;
    final List<dynamic> raw =
        (inner['members'] as List<dynamic>?) ?? <dynamic>[];
    final List<String> ids = <String>[];
    final Map<String, String> names = <String, String>{};
    for (final dynamic item in raw) {
      final Map<String, dynamic> row = item as Map<String, dynamic>;
      final String id = (row['id'] as String?) ?? '';
      if (id.isEmpty) continue;
      ids.add(id);
      names[id] = (row['name'] as String?) ?? 'Appareil';
    }
    final Room? existing = roomById(roomId);
    final Room room =
        (existing ??
                Room(
                  id: roomId,
                  name: (inner['roomName'] as String?) ?? 'Salon',
                  ownerId: '',
                  createdAt: DateTime.now(),
                ))
            .copyWith(
              status: RoomStatus.active,
              members: ids,
              memberNames: names,
            );
    await _saveRoom(room);
  }

  Future<void> _handleRoomDenied(Map<String, dynamic> inner) async {
    final String? roomId = inner['roomId'] as String?;
    if (roomId == null) return;
    final Room? room = roomById(roomId);
    if (room == null) return;
    await _saveRoom(room.copyWith(status: RoomStatus.denied));
  }

  Future<void> _ensureRoomFromWire(
    String roomId,
    Map<String, dynamic> inner,
    String contactId,
  ) async {
    final Room? existing = roomById(roomId);
    if (existing != null) return;
    await _saveRoom(
      Room(
        id: roomId,
        name: (inner['roomName'] as String?) ?? 'Salon',
        ownerId: contactId,
        members: <String>[contactId],
        memberNames: <String, String>{
          contactId: contacts[contactId]?.name ?? 'Appareil',
        },
        createdAt: DateTime.now(),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Pièces jointes : envoi par morceaux, reprise, progression
  // ---------------------------------------------------------------------------

  Future<void> _sendControl(
    String endpointId,
    String contactId,
    Map<String, dynamic> payload,
  ) async {
    final String sealed = await _seal(contactId, payload);
    await mesh.sendTo(endpointId, Uint8List.fromList(utf8.encode(sealed)));
  }

  Future<void> _startTransfer(
    ChatMessage message,
    String endpointId,
    String contactId,
  ) async {
    if (_activeTransfers.contains(message.id)) return;
    final String? path = message.filePath;
    if (path == null) return;
    final File file = File(path);
    if (!await file.exists()) {
      wireNotice = 'Fichier introuvable : ${message.fileName}';
      notifyListeners();
      return;
    }
    _activeTransfers.add(message.id);
    try {
      final int total = message.transferTotal > 0
          ? message.transferTotal
          : max(1, (message.fileSize / chunkSize).ceil());
      await _sendControl(endpointId, contactId, <String, dynamic>{
        't': 'fileStart',
        'tid': message.id,
        'msgId': message.id,
        'name': message.fileName,
        'size': message.fileSize,
        'kind': message.kind.name,
        'dur': message.durationMs,
        'room': message.roomId,
        'text': message.text,
      });
      // Le destinataire prépare son fichier et répond fileAck last=-1.
      await _waitForChunkAck(message.id, -1);
      int acked = message.transferAcked.clamp(0, total);
      final RandomAccessFile handle = await file.open();
      try {
        while (acked < total) {
          await handle.setPosition(acked * chunkSize);
          final Uint8List bytes = await handle.read(chunkSize);
          await _sendControl(endpointId, contactId, <String, dynamic>{
            't': 'fileChunk',
            'tid': message.id,
            'idx': acked,
            'data': base64Encode(bytes),
          });
          final bool ok = await _waitForChunkAck(message.id, acked);
          if (!ok) break;
          acked += 1;
          await _updateMessage(
            message.id,
            (ChatMessage item) => item.copyWith(
              transferAcked: acked,
              transferTotal: total,
              state: MessageState.sent,
              contactId: item.contactId ?? contactId,
            ),
          );
        }
      } finally {
        await handle.close();
      }
    } on Object catch (error) {
      wireNotice = 'Transfert interrompu : $error';
      notifyListeners();
    } finally {
      _activeTransfers.remove(message.id);
    }
  }

  Future<bool> _waitForChunkAck(String tid, int index) async {
    final String key = '$tid:$index';
    final Completer<bool> completer = Completer<bool>();
    _chunkWaiters[key] = completer;
    try {
      return await completer.future.timeout(
        const Duration(seconds: 25),
        onTimeout: () => false,
      );
    } finally {
      _chunkWaiters.remove(key);
    }
  }

  void _completeChunkWaiter(Map<String, dynamic> inner) {
    final String? tid = inner['tid'] as String?;
    final int? last = inner['last'] as int?;
    if (tid == null || last == null) return;
    final String key = '$tid:$last';
    final Completer<bool>? waiter = _chunkWaiters[key];
    if (waiter != null && !waiter.isCompleted) waiter.complete(true);
  }

  Future<void> _handleFileStart(
    String endpointId,
    String contactId,
    Map<String, dynamic> inner,
  ) async {
    final String? tid = inner['tid'] as String?;
    if (tid == null) return;
    final String dir = await store.attachmentsDir();
    final _IncomingTransfer transfer = _IncomingTransfer(
      id: tid,
      partPath: '$dir/$tid.part',
      total: max(1, (((inner['size'] as int?) ?? 0) / chunkSize).ceil()),
      name: (inner['name'] as String?) ?? 'fichier',
      kind: MessageKind.fromId(inner['kind'] as String?),
      size: (inner['size'] as int?) ?? 0,
      durationMs: (inner['dur'] as int?) ?? 0,
      roomId: inner['room'] as String?,
      msgId: (inner['msgId'] as String?) ?? tid,
      contactId: contactId,
      endpointId: endpointId,
      caption: (inner['text'] as String?) ?? '',
    );
    final ({SafetyLevel action, SafetyHit? hit}) screened =
        await _screenReceived(
          text: '',
          fileName: transfer.name,
          contactId: contactId,
          roomId: transfer.roomId,
        );
    transfer.safetyLevel = screened.action;
    transfer.safetyCategory = screened.hit?.category;
    transfer.safetyRule = screened.hit?.rule;
    transfer.safetyWhy = screened.hit?.why;
    transfer.blocked = screened.action == SafetyLevel.block;
    _incoming[tid] = transfer;
    await File(transfer.partPath).writeAsBytes(<int>[], flush: true);
    await _sendControl(endpointId, contactId, <String, dynamic>{
      't': 'fileAck',
      'tid': tid,
      'last': -1,
    });
  }

  Future<void> _handleFileChunk(
    String contactId,
    Map<String, dynamic> inner,
  ) async {
    final String? tid = inner['tid'] as String?;
    final int? index = inner['idx'] as int?;
    final String? data = inner['data'] as String?;
    if (tid == null || index == null || data == null) return;
    final _IncomingTransfer? transfer = _incoming[tid];
    if (transfer == null) return;
    final String endpointId = transfer.endpointId;

    if (index > transfer.received) {
      // Un morceau manque : on redemande à partir du dernier reçu.
      await _sendControl(endpointId, contactId, <String, dynamic>{
        't': 'fileAck',
        'tid': tid,
        'last': transfer.received - 1,
      });
      return;
    }
    if (index < transfer.received) {
      await _sendControl(endpointId, contactId, <String, dynamic>{
        't': 'fileAck',
        'tid': tid,
        'last': index,
      });
      return;
    }

    final Uint8List bytes = base64Decode(data);
    final File part = File(transfer.partPath);
    await part.writeAsBytes(bytes, mode: FileMode.append, flush: true);
    transfer.received += 1;

    await _sendControl(endpointId, contactId, <String, dynamic>{
      't': 'fileAck',
      'tid': tid,
      'last': transfer.received - 1,
    });

    if (transfer.received >= transfer.total) {
      await _finishIncoming(transfer, part);
    }
  }

  Future<void> _finishIncoming(_IncomingTransfer transfer, File part) async {
    // Évite un doublon si le même transfert est terminé deux fois.
    if (messages.any((ChatMessage item) => item.id == transfer.msgId)) {
      await part.delete();
      _incoming.remove(transfer.id);
      return;
    }
    final String dir = await store.attachmentsDir();
    final String safeName = transfer.name.replaceAll(
      RegExp(r'[^A-Za-z0-9._-]'),
      '_',
    );
    final String finalPath = '$dir/${transfer.id}-$safeName';
    await part.copy(finalPath);
    await part.delete();

    if (transfer.blocked) {
      // Le fichier n'apparaît pas. Le journal garde la trace, sans le contenu.
      await File(finalPath).delete();
      _incoming.remove(transfer.id);
      await _sendControl(
        transfer.endpointId,
        transfer.contactId,
        <String, dynamic>{
          't': 'fileDone',
          'tid': transfer.id,
          'msgId': transfer.msgId,
        },
      );
      return;
    }

    messages = <ChatMessage>[
      ...messages,
      ChatMessage(
        id: transfer.msgId,
        text: transfer.caption,
        at: DateTime.now(),
        outgoing: false,
        kind: transfer.kind,
        filePath: finalPath,
        fileName: transfer.name,
        fileSize: transfer.size,
        durationMs: transfer.durationMs,
        roomId: transfer.roomId,
        contactId: transfer.contactId,
        state: MessageState.delivered,
        transferTotal: transfer.total,
        transferAcked: transfer.total,
        safetyLevel: transfer.safetyLevel,
        safetyRule: transfer.safetyRule,
        safetyWhy: transfer.safetyWhy,
        safetyCategory: transfer.safetyCategory,
      ),
    ];
    await _persist();
    await _notifyFor(messages.last);
    await _sendControl(
      transfer.endpointId,
      transfer.contactId,
      <String, dynamic>{
        't': 'fileDone',
        'tid': transfer.id,
        'msgId': transfer.msgId,
      },
    );
    _incoming.remove(transfer.id);
  }

  Future<void> _handleFileDone(Map<String, dynamic> inner) async {
    final String? msgId = inner['msgId'] as String? ?? inner['tid'] as String?;
    if (msgId == null) return;
    await _advanceState(msgId, MessageState.delivered);
  }

  Future<void> resumeTransfers() async {
    for (final ChatMessage message in messages.where(
      (ChatMessage item) =>
          item.outgoing &&
          item.isIncomingTransfer &&
          item.state != MessageState.delivered &&
          item.state != MessageState.read,
    )) {
      String? recipientId;
      if (message.roomId != null) {
        final Room? room = roomById(message.roomId!);
        if (room != null) {
          for (final String memberId in room.members) {
            if (mesh.endpointForContact(memberId) != null) {
              recipientId = memberId;
              break;
            }
          }
        }
      } else {
        recipientId = message.contactId;
      }
      // Choisir l'endpoint du destinataire, jamais le premier connecté.
      final MeshEndpoint? endpoint = recipientId == null
          ? null
          : mesh.endpointForContact(recipientId);
      if (endpoint == null) continue;
      final String? contactId = endpoint.contactId;
      if (contactId == null) continue;
      await _startTransfer(message, endpoint.id, contactId);
    }
  }

  // ---------------------------------------------------------------------------
  // Sauvegardes
  // ---------------------------------------------------------------------------

  /// Paquet de données pour un transfert ou une sauvegarde.
  ///
  /// `includeIdentity` n'est vrai que pour une sauvegarde : un transfert vers
  /// un autre téléphone garde l'identité de chaque appareil.
  Future<Map<String, dynamic>> buildBundle({
    bool everything = true,
    bool includeIdentity = false,
    bool withMedia = true,
  }) async {
    final List<ChatMessage> kept = withMedia
        ? messages
        : messages
              .where(
                (ChatMessage item) =>
                    item.kind == MessageKind.text ||
                    item.kind == MessageKind.system,
              )
              .toList();
    final Map<String, String> media = <String, String>{};
    if (withMedia) {
      for (final ChatMessage item in kept) {
        final String? path = item.filePath;
        if (path == null || item.kind == MessageKind.text) continue;
        final File file = File(path);
        if (!await file.exists()) continue;
        try {
          media[item.id] = base64Encode(await file.readAsBytes());
        } on Object {
          // Une pièce jointe illisible ne bloque pas le reste.
        }
      }
    }
    return <String, dynamic>{
      'kind': 'bluechat-bundle',
      'v': 1,
      'createdAt': DateTime.now().millisecondsSinceEpoch,
      if (everything) 'profile': profile?.toJson(),
      if (everything) 'visibility': visibility.id,
      'contacts': contacts.values
          .map((NearbyContact item) => item.toJson())
          .toList(),
      'rooms': rooms.map((Room item) => item.toJson()).toList(),
      'messages': kept.map((ChatMessage item) => item.toJson()).toList(),
      'media': media,
      'prefs': prefs.map(
        (String key, ChatPrefs value) =>
            MapEntry<String, dynamic>(key, value.toJson()),
      ),
      if (includeIdentity && _identity != null)
        'identity': <String, dynamic>{
          'seed': base64Encode(_identitySeed!),
          'pub': base64Encode(_publicKey!),
        },
    };
  }

  /// Poids estimé d'un paquet, pièces jointes comprises.
  Future<int> bundleWeight({bool withMedia = true}) async =>
      bundleSize(await buildBundle(withMedia: withMedia));

  /// Applique un paquet reçu. Rien n'est remplacé sans `replace: true`.
  Future<void> applyBundle(
    Map<String, dynamic> bundle, {
    required bool replace,
  }) async {
    final List<NearbyContact> incomingContacts =
        ((bundle['contacts'] as List<dynamic>?) ?? <dynamic>[])
            .map(
              (dynamic row) =>
                  NearbyContact.fromJson(row as Map<String, dynamic>),
            )
            .toList();
    final List<Room> incomingRooms =
        ((bundle['rooms'] as List<dynamic>?) ?? <dynamic>[])
            .map((dynamic row) => Room.fromJson(row as Map<String, dynamic>))
            .toList();
    List<ChatMessage> incomingMessages =
        ((bundle['messages'] as List<dynamic>?) ?? <dynamic>[])
            .map(
              (dynamic row) =>
                  ChatMessage.fromJson(row as Map<String, dynamic>),
            )
            .toList();
    // Les pièces jointes arrivent dans le paquet, jamais en clair sur le disque
    // avant la fin du transfert. On les écrit seulement maintenant.
    final Map<String, dynamic> media =
        (bundle['media'] as Map<String, dynamic>?) ?? <String, dynamic>{};
    if (media.isNotEmpty) {
      final List<ChatMessage> restored = <ChatMessage>[];
      for (final ChatMessage item in incomingMessages) {
        final String? encoded = media[item.id] as String?;
        if (encoded == null) {
          restored.add(item);
          continue;
        }
        try {
          final String path = await _storeIncomingMedia(
            item.id,
            base64Decode(encoded),
            item.fileName ?? 'fichier',
          );
          restored.add(item.copyWith(filePath: path));
        } on Object {
          restored.add(item);
        }
      }
      incomingMessages = restored;
    }
    final Map<String, ChatPrefs> incomingPrefs =
        ((bundle['prefs'] as Map<String, dynamic>?) ?? <String, dynamic>{})
            .map(
              (String key, dynamic value) => MapEntry<String, ChatPrefs>(
                key,
                ChatPrefs.fromJson(value as Map<String, dynamic>),
              ),
            );

    if (replace) {
      if (bundle['profile'] is Map<String, dynamic>) {
        profile = Profile.fromJson(bundle['profile'] as Map<String, dynamic>);
        visibility = BcVisibility.fromId(bundle['visibility'] as String?);
      }
      contacts = <String, NearbyContact>{
        for (final NearbyContact item in incomingContacts) item.id: item,
      };
      rooms = incomingRooms;
      messages = incomingMessages;
      prefs = incomingPrefs;
      final Map<String, dynamic>? identity =
          bundle['identity'] as Map<String, dynamic>?;
      if (identity?['seed'] is String) {
        await _restoreIdentity(base64Decode(identity!['seed'] as String));
      }
    } else {
      final Map<String, NearbyContact> mergedContacts =
          Map<String, NearbyContact>.from(contacts);
      for (final NearbyContact item in incomingContacts) {
        mergedContacts.putIfAbsent(item.id, () => item);
      }
      contacts = mergedContacts;
      final Map<String, Room> mergedRooms = <String, Room>{
        for (final Room room in rooms) room.id: room,
      };
      for (final Room room in incomingRooms) {
        mergedRooms.putIfAbsent(room.id, () => room);
      }
      rooms = mergedRooms.values.toList();
      final Set<String> known = messages
          .map((ChatMessage item) => item.id)
          .toSet();
      messages = <ChatMessage>[
        ...messages,
        ...incomingMessages.where(
          (ChatMessage item) => !known.contains(item.id),
        ),
      ];
      final Map<String, ChatPrefs> mergedPrefs = Map<String, ChatPrefs>.from(
        prefs,
      );
      for (final MapEntry<String, ChatPrefs> entry in incomingPrefs.entries) {
        mergedPrefs.putIfAbsent(entry.key, () => entry.value);
      }
      prefs = mergedPrefs;
      if (profile == null && bundle['profile'] is Map<String, dynamic>) {
        profile = Profile.fromJson(bundle['profile'] as Map<String, dynamic>);
      }
    }
    await _persist();
    notifyListeners();
  }

  Future<String> _storeIncomingMedia(
    String id,
    Uint8List bytes,
    String name,
  ) async {
    final String dir = await store.attachmentsDir();
    final int dot = name.lastIndexOf('.');
    String ext = dot > 0 && dot < name.length - 1
        ? name.substring(dot + 1).toLowerCase().replaceAll(
            RegExp(r'[^a-z0-9]'),
            '',
          )
        : 'bin';
    if (ext.isEmpty || ext.length > 5) ext = 'bin';
    final File file = File(
      '$dir/${DateTime.now().microsecondsSinceEpoch}-${id.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '')}.$ext',
    );
    await file.writeAsBytes(bytes, flush: true);
    return file.path;
  }

  /// Envoie un autocollant comme pièce jointe, sans bulle chez le destinataire.
  Future<void> sendSticker(
    StickerItem item, {
    String? contactId,
    String? roomId,
  }) async {
    String path = item.path;
    if (item.asset) {
      final ByteData data = await rootBundle.load(item.path);
      final String dir = await store.attachmentsDir();
      final File file = File(
        '$dir/autocollant-${DateTime.now().microsecondsSinceEpoch}.webp',
      );
      await file.writeAsBytes(data.buffer.asUint8List(), flush: true);
      path = file.path;
    }
    final int size = await File(path).length();
    await sendAttachment(
      path: path,
      name: 'autocollant.webp',
      size: size,
      kind: MessageKind.sticker,
      contactId: contactId,
      roomId: roomId,
    );
    await stickers.touchRecent(item);
  }

  /// Le transfert prend le pont Bluetooth : la veille et le maillage s'arrêtent.
  Future<void> pauseForTransfer() async {
    await mesh.stop();
  }

  Future<void> resumeAfterTransfer() async {
    await startNearby();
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
    await mesh.stop();
    await veille.setLevel(VeilleLevel.off);
    await veille.drain();
    await store.deleteAll();
    profile = null;
    visibility = BcVisibility.visible;
    messages = <ChatMessage>[];
    contacts = <String, NearbyContact>{};
    rooms = <Room>[];
    backups = <BackupEntry>[];
    _incoming.clear();
    _salt = null;
    _hash = null;
    _failedCodeAttempts = 0;
    _codeLockedUntil = null;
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
    _disposed = true;
    _cancelRetry();
    _persistTimer?.cancel();
    mesh.removeListener(_onMesh);
    mesh.dispose();
    super.dispose();
  }
}


