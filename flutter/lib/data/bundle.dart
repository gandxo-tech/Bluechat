import 'dart:convert';

/// Résumé d'un paquet de données Bluechat (transfert ou sauvegarde).
class BundleSummary {
  const BundleSummary({
    required this.conversations,
    required this.messages,
    this.createdAt,
  });

  final int conversations;
  final int messages;
  final DateTime? createdAt;

  static BundleSummary of(Map<String, dynamic> bundle) {
    final Set<String> keys = <String>{};
    final List<dynamic> messages =
        (bundle['messages'] as List<dynamic>?) ?? <dynamic>[];
    for (final dynamic row in messages) {
      final Map<String, dynamic> message = row as Map<String, dynamic>;
      final String? room =
          (message['roomId'] ?? message['room']) as String?;
      final String? contact =
          (message['contactId'] ?? message['contact']) as String?;
      if (room != null) {
        keys.add('room:$room');
      } else if (contact != null) {
        keys.add('direct:$contact');
      }
    }
    for (final dynamic row
        in (bundle['contacts'] as List<dynamic>?) ?? <dynamic>[]) {
      keys.add('direct:${(row as Map<String, dynamic>)['id']}');
    }
    for (final dynamic row
        in (bundle['rooms'] as List<dynamic>?) ?? <dynamic>[]) {
      keys.add('room:${(row as Map<String, dynamic>)['id']}');
    }
    final int created = (bundle['createdAt'] as num?)?.toInt() ?? 0;
    return BundleSummary(
      conversations: keys.length,
      messages: messages.length,
      createdAt: created > 0
          ? DateTime.fromMillisecondsSinceEpoch(created)
          : null,
    );
  }
}

/// Taille approximative du paquet, pour l'afficher avant l'envoi.
int bundleSize(Map<String, dynamic> bundle) =>
    utf8.encode(jsonEncode(bundle)).length;

/// Découpe un paquet en discussions, pour reprendre un transfert coupé.
List<Map<String, dynamic>> splitConversations(
  Map<String, dynamic> bundle, {
  Map<String, dynamic> media = const <String, dynamic>{},
}) {
  final Map<String, List<Map<String, dynamic>>> threads =
      <String, List<Map<String, dynamic>>>{};
  for (final dynamic row
      in (bundle['messages'] as List<dynamic>?) ?? <dynamic>[]) {
    final Map<String, dynamic> message = <String, dynamic>{
      ...(row as Map<String, dynamic>),
    };
    final dynamic attachment = media[message['id']];
    if (attachment != null) message['media'] = attachment;
    final String? room =
        (message['roomId'] ?? message['room']) as String?;
    final String? contact =
        (message['contactId'] ?? message['contact']) as String?;
    final String key = room != null
        ? 'room:$room'
        : (contact != null ? 'direct:$contact' : 'other');
    threads.putIfAbsent(key, () => <Map<String, dynamic>>[]).add(message);
  }
  final List<Map<String, dynamic>> out = <Map<String, dynamic>>[];
  for (final MapEntry<String, List<Map<String, dynamic>>> entry
      in threads.entries) {
    final String id = entry.key.substring(entry.key.indexOf(':') + 1);
    out.add(<String, dynamic>{
      'key': entry.key,
      'id': id,
      'isRoom': entry.key.startsWith('room:'),
      'messages': entry.value,
    });
  }
  out.sort((Map<String, dynamic> a, Map<String, dynamic> b) {
    final List<dynamic> am = a['messages'] as List<dynamic>;
    final List<dynamic> bm = b['messages'] as List<dynamic>;
    final int at = am.isEmpty
        ? 0
        : ((am.last as Map<String, dynamic>)['at'] as num?)?.toInt() ?? 0;
    final int bt = bm.isEmpty
        ? 0
        : ((bm.last as Map<String, dynamic>)['at'] as num?)?.toInt() ?? 0;
    return bt.compareTo(at);
  });
  return out;
}

/// Reconstruit un paquet complet à partir des discussions reçues.
Map<String, dynamic>? assembleBundle(
  Map<String, dynamic> meta,
  List<Map<String, dynamic>> conversations, {
  required int total,
}) {
  if (conversations.length != total) return null;
  final List<Map<String, dynamic>> messages = <Map<String, dynamic>>[];
  final Map<String, dynamic> media = <String, dynamic>{};
  for (final Map<String, dynamic> conversation in conversations) {
    for (final dynamic row
        in (conversation['messages'] as List<dynamic>?) ?? <dynamic>[]) {
      final Map<String, dynamic> message = <String, dynamic>{
        ...(row as Map<String, dynamic>),
      };
      final dynamic attachment = message.remove('media');
      if (attachment != null) media[message['id']] = attachment;
      messages.add(message);
    }
  }
  return <String, dynamic>{
    ...meta,
    'kind': 'bluechat-bundle',
    'v': 1,
    'messages': messages,
    'media': media,
  };
}

/// Transfert interrompu : seules les discussions confirmées comptent.
class TransferPlan {
  TransferPlan(this.conversations);

  final List<Map<String, dynamic>> conversations;
  int cursor = 0;

  int get total => conversations.length;
  bool get done => cursor >= total;
  Map<String, dynamic>? get current => done ? null : conversations[cursor];

  /// Le destinataire confirme la discussion [index] : on avance d'un cran.
  void acknowledge(int index) {
    if (index == cursor && cursor < total) cursor += 1;
  }

  /// Après une coupure, on reprend à la première discussion non confirmée.
  void rewind() {}
}
