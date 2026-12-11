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
  });

  final String id;
  final String text;
  final DateTime at;
  final bool outgoing;
  final MessageState state;

  /// Contact qui a reçu (ou doit recevoir) le message.
  final String? contactId;

  ChatMessage copyWith({MessageState? state, String? contactId}) {
    return ChatMessage(
      id: id,
      text: text,
      at: at,
      outgoing: outgoing,
      state: state ?? this.state,
      contactId: contactId ?? this.contactId,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'id': id,
    'text': text,
    'at': at.millisecondsSinceEpoch,
    'out': outgoing,
    'state': state.name,
    'contact': contactId,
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

class BackupEntry {
  const BackupEntry({required this.path, required this.createdAt, required this.size});

  final String path;
  final DateTime createdAt;
  final int size;
}
