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
    this.status = 'waiting',
  });

  final String id;
  final String text;
  final DateTime at;
  final bool outgoing;

  /// waiting : gardé sur l'appareil, aucun contact joignable pour l'instant.
  final String status;

  Map<String, dynamic> toJson() => <String, dynamic>{
    'id': id,
    'text': text,
    'at': at.millisecondsSinceEpoch,
    'out': outgoing,
    'status': status,
  };

  static ChatMessage fromJson(Map<String, dynamic> json) {
    return ChatMessage(
      id: (json['id'] as String?) ?? '',
      text: (json['text'] as String?) ?? '',
      at: DateTime.fromMillisecondsSinceEpoch((json['at'] as int?) ?? 0),
      outgoing: (json['out'] as bool?) ?? false,
      status: (json['status'] as String?) ?? 'waiting',
    );
  }
}

class BackupEntry {
  const BackupEntry({required this.path, required this.createdAt, required this.size});

  final String path;
  final DateTime createdAt;
  final int size;
}
