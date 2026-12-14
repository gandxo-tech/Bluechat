import 'models.dart';

/// Dates courtes, en français, sans dépendance.
class BcFormat {
  static const List<String> _months = <String>[
    'janv.', 'févr.', 'mars', 'avr.', 'mai', 'juin',
    'juil.', 'août', 'sept.', 'oct.', 'nov.', 'déc.',
  ];

  static String two(int value) => value.toString().padLeft(2, '0');

  static String time(DateTime value) => '${two(value.hour)}:${two(value.minute)}';

  static String day(DateTime value) => '${two(value.day)}/${two(value.month)}/${value.year}';

  static String longDate(DateTime value) =>
      '${value.day} ${_months[value.month - 1]} ${value.year}';

  /// Heure pour aujourd'hui, « Hier », sinon la date.
  static String relative(DateTime value, {DateTime? now}) {
    final DateTime ref = now ?? DateTime.now();
    final DateTime d = DateTime(value.year, value.month, value.day);
    final DateTime today = DateTime(ref.year, ref.month, ref.day);
    final int days = today.difference(d).inDays;
    if (days == 0) return time(value);
    if (days == 1) return 'Hier';
    if (days < 7) return const <String>[
      'lundi', 'mardi', 'mercredi', 'jeudi', 'vendredi', 'samedi', 'dimanche',
    ][value.weekday - 1];
    if (value.year == ref.year) return '${two(value.day)}/${two(value.month)}';
    return day(value);
  }

  /// Séparateur de date dans un fil.
  static String separator(DateTime value, {DateTime? now}) {
    final DateTime ref = now ?? DateTime.now();
    final DateTime d = DateTime(value.year, value.month, value.day);
    final DateTime today = DateTime(ref.year, ref.month, ref.day);
    final int days = today.difference(d).inDays;
    if (days == 0) return 'Aujourd\'hui';
    if (days == 1) return 'Hier';
    return longDate(value);
  }

  static bool sameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  static String duration(int ms) {
    final int total = (ms / 1000).round();
    return '${total ~/ 60}:${two(total % 60)}';
  }

  static String size(int bytes) {
    if (bytes < 1024) return '$bytes o';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} Ko';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} Mo';
  }

  /// Aperçu d'un message dans la liste des conversations.
  static String preview(ChatMessage message) {
    if (message.deleted) return 'Message supprimé';
    final String prefix = message.outgoing ? 'Toi : ' : '';
    switch (message.kind) {
      case MessageKind.photo:
        return '${prefix}Photo';
      case MessageKind.location:
        return '${prefix}Position';
      case MessageKind.file:
        return '${prefix}Fichier';
      case MessageKind.audio:
        return '${prefix}Note vocale';
      case MessageKind.sticker:
        return '${prefix}Autocollant';
      case MessageKind.system:
        return message.text;
      case MessageKind.text:
        return '$prefix${message.text.replaceAll('\n', ' ')}';
    }
  }
}
