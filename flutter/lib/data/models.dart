import 'dart:convert';

import 'package:crypto/crypto.dart' as hashing;

import 'safety.dart';

/// Apparence de l'application.
enum BcThemeMode {
  light('Clair'),
  dark('Sombre'),
  system('Suivre le téléphone');

  const BcThemeMode(this.label);

  final String label;

  static BcThemeMode fromId(String? value) {
    return BcThemeMode.values.firstWhere(
      (BcThemeMode item) => item.name == value,
      orElse: () => BcThemeMode.system,
    );
  }
}

/// Taille du texte choisie dans les réglages.
enum BcTextSize {
  small('Petit', 0.9),
  normal('Normal', 1.0),
  large('Grand', 1.15);

  const BcTextSize(this.label, this.factor);

  final String label;
  final double factor;

  static BcTextSize fromId(String? value) {
    return BcTextSize.values.firstWhere(
      (BcTextSize item) => item.name == value,
      orElse: () => BcTextSize.normal,
    );
  }
}

/// Réglages propres à une conversation, gardés localement.
class ChatPrefs {
  const ChatPrefs({
    this.pinned = false,
    this.archived = false,
    this.muted = false,
    this.unread = false,
    this.draft = '',
    this.alias,
    this.blocked = false,
    this.hidden = false,
    this.disappearSeconds = 0,
  });

  final bool pinned;
  final bool archived;
  final bool muted;
  final bool unread;
  final String draft;
  final String? alias;
  final bool blocked;

  /// Conversation supprimée : la ligne revient au premier nouveau message.
  final bool hidden;

  /// 0 = désactivé ; 90, 86400 ou 604800 après lecture, en local.
  final int disappearSeconds;

  ChatPrefs copyWith({
    bool? pinned,
    bool? archived,
    bool? muted,
    bool? unread,
    String? draft,
    String? alias,
    bool? blocked,
    bool? hidden,
    int? disappearSeconds,
  }) {
    return ChatPrefs(
      pinned: pinned ?? this.pinned,
      archived: archived ?? this.archived,
      muted: muted ?? this.muted,
      unread: unread ?? this.unread,
      draft: draft ?? this.draft,
      alias: alias ?? this.alias,
      blocked: blocked ?? this.blocked,
      hidden: hidden ?? this.hidden,
      disappearSeconds: disappearSeconds ?? this.disappearSeconds,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'pinned': pinned,
    'archived': archived,
    'muted': muted,
    'unread': unread,
    'draft': draft,
    'alias': alias,
    'blocked': blocked,
    'hidden': hidden,
    'disappear': disappearSeconds,
  };

  static ChatPrefs fromJson(Map<String, dynamic> json) {
    return ChatPrefs(
      pinned: json['pinned'] == true,
      archived: json['archived'] == true,
      muted: json['muted'] == true,
      unread: json['unread'] == true,
      draft: (json['draft'] as String?) ?? '',
      alias: json['alias'] as String?,
      blocked: json['blocked'] == true,
      hidden: json['hidden'] == true,
      disappearSeconds: (json['disappear'] as num?)?.toInt() ?? 0,
    );
  }
}

/// Ligne de la liste des discussions.
class ConversationSummary {
  const ConversationSummary({
    required this.key,
    required this.id,
    required this.title,
    required this.isRoom,
    this.subtitle = '',
    this.lastAt,
    this.unread = 0,
    this.pinned = false,
    this.archived = false,
    this.muted = false,
    this.blocked = false,
    this.pending = false,
    this.online = false,
    this.draft = '',
  });

  final String key;

  /// Identifiant du contact ou du salon.
  final String id;
  final String title;
  final bool isRoom;
  final String subtitle;
  final DateTime? lastAt;
  final int unread;
  final bool pinned;
  final bool archived;
  final bool muted;
  final bool blocked;
  final bool pending;
  final bool online;
  final String draft;
}

/// Visibilité choisie par le propriétaire du téléphone.
enum BcVisibility {
  visible('visible', 'Visible'),
  invisible('invisible', 'Invisible'),
  anonymous('anonyme', 'Anonyme');

  const BcVisibility(this.id, this.label);

  final String id;
  final String label;

  static BcVisibility fromId(String? value) {
    return BcVisibility.values.firstWhere(
      (BcVisibility item) => item.id == value,
      orElse: () => BcVisibility.visible,
    );
  }
}

/// État d'un message, visible dans la bulle.
enum MessageState {
  queued('en attente d\'un contact'),
  sent('envoyé'),
  delivered('remis'),
  read('lu');

  const MessageState(this.label);

  final String label;

  static MessageState fromId(String? value) {
    return switch (value) {
      'sent' => MessageState.sent,
      'delivered' => MessageState.delivered,
      'read' => MessageState.read,
      _ => MessageState.queued,
    };
  }
}

enum MessageKind {
  text,
  photo,
  file,
  location,
  audio,
  sticker,
  system;

  static MessageKind fromId(String? value) {
    return MessageKind.values.firstWhere(
      (MessageKind item) => item.name == value,
      orElse: () => MessageKind.text,
    );
  }
}

class Profile {
  const Profile({
    required this.pseudo,
    required this.bio,
    this.photoPath,
    this.createdAt,
  });

  final String pseudo;
  final String bio;
  final String? photoPath;
  final DateTime? createdAt;

  Profile copyWith({String? pseudo, String? bio, String? photoPath}) {
    return Profile(
      pseudo: pseudo ?? this.pseudo,
      bio: bio ?? this.bio,
      photoPath: photoPath ?? this.photoPath,
      createdAt: createdAt,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'pseudo': pseudo,
    'bio': bio,
    'photo': photoPath,
    'createdAt': createdAt?.millisecondsSinceEpoch,
  };

  static Profile fromJson(Map<String, dynamic> json) {
    final int? stamp = json['createdAt'] as int?;
    return Profile(
      pseudo: (json['pseudo'] as String?) ?? '',
      bio: (json['bio'] as String?) ?? '',
      photoPath: json['photo'] as String?,
      createdAt: stamp == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(stamp),
    );
  }
}

class ChatMessage {
  const ChatMessage({
    required this.id,
    required this.text,
    required this.at,
    required this.outgoing,
    this.state = MessageState.queued,
    this.contactId,
    this.roomId,
    this.kind = MessageKind.text,
    this.filePath,
    this.fileName,
    this.fileSize = 0,
    this.durationMs = 0,
    this.replyToId,
    this.replyText,
    this.replyName,
    this.deleted = false,
    this.transferTotal = 0,
    this.transferAcked = 0,
    this.pinned = false,
    this.safetyLevel = SafetyLevel.off,
    this.safetyRule,
    this.safetyWhy,
    this.safetyCategory,
    this.reactions = const <String, String>{},
    this.reactionNames = const <String, String>{},
    this.edited = false,
    this.editedAt,
    this.albumId,
    this.albumCount = 1,
    this.expiresAt,
    this.relayVia = 0,
  });

  final String id;
  final String text;
  final DateTime at;
  final bool outgoing;
  final MessageState state;

  /// Contact qui a reçu (ou doit recevoir) le message.
  final String? contactId;
  final String? roomId;
  final MessageKind kind;
  final String? filePath;
  final String? fileName;
  final int fileSize;
  final int durationMs;
  final String? replyToId;
  final String? replyText;
  final String? replyName;
  final bool deleted;
  final int transferTotal;
  final int transferAcked;

  /// Épinglé dans le fil, en local seulement.
  final bool pinned;

  /// Résultat du filtre local pour un message reçu.
  final SafetyLevel safetyLevel;
  final String? safetyRule;
  final String? safetyWhy;
  final SafetyCategory? safetyCategory;

  /// Une réaction par personne : la clé est « me » ou l'identifiant du contact.
  final Map<String, String> reactions;

  /// Nom affiché de chaque personne qui a réagi (utile dans un salon).
  final Map<String, String> reactionNames;
  final bool edited;
  final DateTime? editedAt;

  /// Photos envoyées ensemble : même identifiant pour tout l'album.
  final String? albumId;
  final int albumCount;

  /// Nombre de téléphones qui ont relayé ce message (0 = direct).
  final int relayVia;

  /// Moment où le message disparaît, seulement sur ce téléphone.
  final DateTime? expiresAt;

  /// On ne modifie que son texte, et seulement pendant 48 heures.
  bool get editable =>
      outgoing &&
      !deleted &&
      kind == MessageKind.text &&
      text.trim().isNotEmpty &&
      DateTime.now().difference(at) < const Duration(hours: 48);

  bool get safetyBlocked => safetyLevel == SafetyLevel.block;
  bool get safetyFlagged =>
      safetyLevel == SafetyLevel.warn || safetyLevel == SafetyLevel.hide;

  bool get isIncomingTransfer =>
      kind != MessageKind.text && kind != MessageKind.system;

  /// Texte court d'un message quand on le cite : « Photo », « Note vocale »…
  String get quoteText => switch (kind) {
    MessageKind.photo => 'Photo',
    MessageKind.audio => 'Note vocale',
    MessageKind.file => fileName ?? 'Fichier',
    MessageKind.location => 'Position',
    MessageKind.sticker => 'Autocollant',
    _ => text,
  };

  double? get progress => transferTotal > 0
      ? (transferAcked / transferTotal).clamp(0.0, 1.0)
      : null;

  ChatMessage copyWith({
    MessageState? state,
    String? contactId,
    String? roomId,
    String? filePath,
    String? fileName,
    bool? deleted,
    int? transferAcked,
    int? transferTotal,
    bool? pinned,
    SafetyLevel? safetyLevel,
    String? safetyRule,
    String? safetyWhy,
    SafetyCategory? safetyCategory,
    Map<String, String>? reactions,
    Map<String, String>? reactionNames,
    bool? edited,
    DateTime? editedAt,
    String? text,
    String? albumId,
    int? albumCount,
    int? relayVia,
    DateTime? expiresAt,
  }) {
    return ChatMessage(
      id: id,
      text: text ?? this.text,
      at: at,
      outgoing: outgoing,
      state: state ?? this.state,
      contactId: contactId ?? this.contactId,
      roomId: roomId ?? this.roomId,
      kind: kind,
      filePath: filePath ?? this.filePath,
      fileName: fileName ?? this.fileName,
      fileSize: fileSize,
      durationMs: durationMs,
      replyToId: replyToId,
      replyText: replyText,
      replyName: replyName,
      deleted: deleted ?? this.deleted,
      transferTotal: transferTotal ?? this.transferTotal,
      transferAcked: transferAcked ?? this.transferAcked,
      pinned: pinned ?? this.pinned,
      safetyLevel: safetyLevel ?? this.safetyLevel,
      safetyRule: safetyRule ?? this.safetyRule,
      safetyWhy: safetyWhy ?? this.safetyWhy,
      safetyCategory: safetyCategory ?? this.safetyCategory,
      reactions: reactions ?? this.reactions,
      reactionNames: reactionNames ?? this.reactionNames,
      edited: edited ?? this.edited,
      editedAt: editedAt ?? this.editedAt,
      albumId: albumId ?? this.albumId,
      albumCount: albumCount ?? this.albumCount,
      relayVia: relayVia ?? this.relayVia,
      expiresAt: expiresAt ?? this.expiresAt,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'id': id,
    'text': text,
    'at': at.millisecondsSinceEpoch,
    'out': outgoing,
    'state': state.name,
    'contact': contactId,
    'room': roomId,
    'kind': kind.name,
    'file': filePath,
    'name': fileName,
    'size': fileSize,
    'dur': durationMs,
    'reply': replyToId,
    'replyText': replyText,
    'replyName': replyName,
    'deleted': deleted,
    'total': transferTotal,
    'acked': transferAcked,
    'pinned': pinned,
    'safety': safetyLevel.name,
    'safetyRule': safetyRule,
    'safetyWhy': safetyWhy,
    'safetyCat': safetyCategory?.name,
    'rx': reactions,
    'rxn': reactionNames,
    'edited': edited,
    'editedAt': editedAt?.millisecondsSinceEpoch,
    'album': albumId,
    'albumCount': albumCount,
    'relayVia': relayVia,
    'expiresAt': expiresAt?.millisecondsSinceEpoch,
  };

  static ChatMessage fromJson(Map<String, dynamic> json) {
    final String? raw = json['state'] as String? ?? json['status'] as String?;
    return ChatMessage(
      id: (json['id'] as String?) ?? '',
      text: (json['text'] as String?) ?? '',
      at: DateTime.fromMillisecondsSinceEpoch((json['at'] as int?) ?? 0),
      outgoing: (json['out'] as bool?) ?? false,
      state: raw == 'waiting' ? MessageState.queued : MessageState.fromId(raw),
      contactId: json['contact'] as String?,
      roomId: json['room'] as String?,
      kind: MessageKind.fromId(json['kind'] as String?),
      filePath: json['file'] as String?,
      fileName: json['name'] as String?,
      fileSize: (json['size'] as int?) ?? 0,
      durationMs: (json['dur'] as int?) ?? 0,
      replyToId: json['reply'] as String?,
      replyText: json['replyText'] as String?,
      replyName: json['replyName'] as String?,
      deleted: json['deleted'] == true,
      transferTotal: (json['total'] as int?) ?? 0,
      transferAcked: (json['acked'] as int?) ?? 0,
      pinned: json['pinned'] == true,
      safetyLevel: SafetyLevel.fromId(json['safety'] as String?),
      safetyRule: json['safetyRule'] as String?,
      safetyWhy: json['safetyWhy'] as String?,
      safetyCategory: json['safetyCat'] == null
          ? null
          : SafetyCategory.fromId(json['safetyCat'] as String?),
      reactions: ((json['rx'] as Map<dynamic, dynamic>?) ??
              <dynamic, dynamic>{})
          .map(
            (dynamic key, dynamic value) =>
                MapEntry<String, String>(key.toString(), value.toString()),
          ),
      reactionNames: ((json['rxn'] as Map<dynamic, dynamic>?) ??
              <dynamic, dynamic>{})
          .map(
            (dynamic key, dynamic value) =>
                MapEntry<String, String>(key.toString(), value.toString()),
          ),
      edited: json['edited'] == true,
      editedAt: json['editedAt'] == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(json['editedAt'] as int),
      albumId: json['album'] as String?,
      albumCount: (json['albumCount'] as num?)?.toInt() ?? 1,
      relayVia: (json['relayVia'] as num?)?.toInt() ?? 0,
      expiresAt: json['expiresAt'] == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(json['expiresAt'] as int),
    );
  }
}

/// Appareil rencontré par Bluetooth, devenu contact après l'échange de clés.
class NearbyContact {
  const NearbyContact({
    required this.id,
    required this.name,
    required this.publicKey,
    required this.lastSeen,
    this.bio = '',
    this.photoPath,
    this.photoFingerprint,
  });

  final String id;
  final String name;
  final String publicKey;
  final DateTime lastSeen;
  final String bio;

  /// Photo reçue de cette personne, gardée dans le dossier privé de l'app.
  final String? photoPath;

  /// Signature de l'appareil qui a fourni la photo. Une photo dont
  /// la signature ne correspond pas est ignorée.
  final String? photoFingerprint;

  NearbyContact copyWith({
    String? name,
    DateTime? lastSeen,
    String? bio,
    String? photoPath,
    String? photoFingerprint,
    bool clearPhoto = false,
  }) {
    return NearbyContact(
      id: id,
      name: name ?? this.name,
      publicKey: publicKey,
      lastSeen: lastSeen ?? this.lastSeen,
      bio: bio ?? this.bio,
      photoPath: clearPhoto ? null : (photoPath ?? this.photoPath),
      photoFingerprint: clearPhoto
          ? null
          : (photoFingerprint ?? this.photoFingerprint),
    );
  }

  /// Code court et lisible du téléphone, pour comparer deux appareils.
  /// Identique au SHA-256 de la clé publique (comme le code de ce téléphone).
  String get fingerprint {
    try {
      final List<int> bytes = base64Decode(publicKey);
      return hashing.sha256.convert(bytes).toString().substring(0, 12).toUpperCase();
    } on Object {
      return publicKey.replaceAll(RegExp(r'[^A-Za-z0-9]'), '').toUpperCase();
    }
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'id': id,
    'name': name,
    'pub': publicKey,
    'lastSeen': lastSeen.millisecondsSinceEpoch,
    'bio': bio,
    'photo': photoPath,
    'photoFp': photoFingerprint,
  };

  static NearbyContact fromJson(Map<String, dynamic> json) {
    return NearbyContact(
      id: (json['id'] as String?) ?? '',
      name: (json['name'] as String?) ?? 'Appareil',
      publicKey: (json['pub'] as String?) ?? '',
      lastSeen: DateTime.fromMillisecondsSinceEpoch(
        (json['lastSeen'] as int?) ?? 0,
      ),
      bio: (json['bio'] as String?) ?? '',
      photoPath: json['photo'] as String?,
      photoFingerprint: json['photoFp'] as String?,
    );
  }
}

enum RoomStatus {
  active('Salon actif'),
  invited('Invitation'),
  requested('Demande envoyée'),
  denied('Refusé'),
  removed('Tu n\'es plus dans ce salon');

  const RoomStatus(this.label);

  final String label;

  static RoomStatus fromId(String? value) {
    return RoomStatus.values.firstWhere(
      (RoomStatus item) => item.name == value,
      orElse: () => RoomStatus.active,
    );
  }
}

class RoomRequest {
  const RoomRequest({required this.contactId, required this.name});

  final String contactId;
  final String name;

  Map<String, dynamic> toJson() => <String, dynamic>{
    'id': contactId,
    'name': name,
  };

  static RoomRequest fromJson(Map<String, dynamic> json) {
    return RoomRequest(
      contactId: (json['id'] as String?) ?? '',
      name: (json['name'] as String?) ?? 'Appareil',
    );
  }
}

class Room {
  const Room({
    required this.id,
    required this.name,
    required this.ownerId,
    this.members = const <String>[],
    this.memberNames = const <String, String>{},
    this.status = RoomStatus.active,
    this.requests = const <RoomRequest>[],
    this.createdAt,
    this.photoPath,
  });

  final String id;
  final String name;

  /// 'me' si ce téléphone a créé le salon.
  final String ownerId;
  final List<String> members;
  final Map<String, String> memberNames;
  final RoomStatus status;
  final List<RoomRequest> requests;
  final DateTime? createdAt;
  final String? photoPath;

  bool get isOwner => ownerId == 'me';

  Room copyWith({
    String? name,
    List<String>? members,
    Map<String, String>? memberNames,
    RoomStatus? status,
    List<RoomRequest>? requests,
    String? photoPath,
    bool clearPhoto = false,
  }) {
    return Room(
      id: id,
      name: name ?? this.name,
      ownerId: ownerId,
      members: members ?? this.members,
      memberNames: memberNames ?? this.memberNames,
      status: status ?? this.status,
      requests: requests ?? this.requests,
      createdAt: createdAt,
      photoPath: clearPhoto ? null : (photoPath ?? this.photoPath),
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'id': id,
    'name': name,
    'owner': ownerId,
    'members': members,
    'names': memberNames,
    'status': status.name,
    'requests': requests.map((RoomRequest item) => item.toJson()).toList(),
    'createdAt': createdAt?.millisecondsSinceEpoch,
    'photo': photoPath,
  };

  static Room fromJson(Map<String, dynamic> json) {
    final Map<dynamic, dynamic> names =
        (json['names'] as Map<dynamic, dynamic>?) ?? <dynamic, dynamic>{};
    return Room(
      id: (json['id'] as String?) ?? '',
      name: (json['name'] as String?) ?? 'Salon',
      ownerId: (json['owner'] as String?) ?? 'me',
      members: ((json['members'] as List<dynamic>?) ?? <dynamic>[])
          .map((dynamic item) => item.toString())
          .toList(),
      memberNames: names.map(
        (dynamic key, dynamic value) =>
            MapEntry<String, String>(key.toString(), value.toString()),
      ),
      status: RoomStatus.fromId(json['status'] as String?),
      requests: ((json['requests'] as List<dynamic>?) ?? <dynamic>[])
          .map(
            (dynamic item) =>
                RoomRequest.fromJson(item as Map<String, dynamic>),
          )
          .toList(),
      createdAt: json['createdAt'] == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(json['createdAt'] as int),
      photoPath: json['photo'] as String?,
    );
  }
}

class BackupEntry {
  const BackupEntry({
    required this.path,
    required this.createdAt,
    required this.size,
  });

  final String path;
  final DateTime createdAt;
  final int size;
}
