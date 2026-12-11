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
  audio,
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
      createdAt: stamp == null ? null : DateTime.fromMillisecondsSinceEpoch(stamp),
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

  bool get isIncomingTransfer => kind != MessageKind.text && kind != MessageKind.system;

  double? get progress =>
      transferTotal > 0 ? (transferAcked / transferTotal).clamp(0.0, 1.0) : null;

  ChatMessage copyWith({
    MessageState? state,
    String? contactId,
    String? roomId,
    String? filePath,
    String? fileName,
    bool? deleted,
    int? transferAcked,
    int? transferTotal,
  }) {
    return ChatMessage(
      id: id,
      text: text,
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
  });

  final String id;
  final String name;
  final String publicKey;
  final DateTime lastSeen;

  NearbyContact copyWith({String? name, DateTime? lastSeen}) {
    return NearbyContact(
      id: id,
      name: name ?? this.name,
      publicKey: publicKey,
      lastSeen: lastSeen ?? this.lastSeen,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'id': id,
    'name': name,
    'pub': publicKey,
    'lastSeen': lastSeen.millisecondsSinceEpoch,
  };

  static NearbyContact fromJson(Map<String, dynamic> json) {
    return NearbyContact(
      id: (json['id'] as String?) ?? '',
      name: (json['name'] as String?) ?? 'Appareil',
      publicKey: (json['pub'] as String?) ?? '',
      lastSeen: DateTime.fromMillisecondsSinceEpoch((json['lastSeen'] as int?) ?? 0),
    );
  }
}

enum RoomStatus {
  active('Salon actif'),
  invited('Invitation'),
  requested('Demande envoyée'),
  denied('Refusé');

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

  Map<String, dynamic> toJson() => <String, dynamic>{'id': contactId, 'name': name};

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

  bool get isOwner => ownerId == 'me';

  Room copyWith({
    String? name,
    List<String>? members,
    Map<String, String>? memberNames,
    RoomStatus? status,
    List<RoomRequest>? requests,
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
        (dynamic key, dynamic value) => MapEntry<String, String>(key.toString(), value.toString()),
      ),
      status: RoomStatus.fromId(json['status'] as String?),
      requests: ((json['requests'] as List<dynamic>?) ?? <dynamic>[])
          .map((dynamic item) => RoomRequest.fromJson(item as Map<String, dynamic>))
          .toList(),
      createdAt: json['createdAt'] == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(json['createdAt'] as int),
    );
  }
}

class BackupEntry {
  const BackupEntry({required this.path, required this.createdAt, required this.size});

  final String path;
  final DateTime createdAt;
  final int size;
}
