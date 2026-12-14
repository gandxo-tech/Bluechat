import 'dart:io' show Platform;

import 'package:flutter/services.dart';

/// Les trois niveaux de veille.
enum VeilleLevel {
  eco(
    'eco',
    'Économique',
    'moins de 1 % par jour',
    'La veille cherche 25 secondes, puis se repose 2 minutes. '
        'Un message peut attendre jusqu\'à 2 minutes.',
  ),
  normal(
    'normale',
    'Normale',
    '2 à 3 % par jour',
    'La veille cherche en continu. Un message arrive dès qu\'un contact '
        'est à portée.',
  ),
  off(
    'aucune',
    'Aucune',
    'aucune réception',
    'La veille s\'arrête. Tu ne recevras plus de messages avant de '
        'rouvrir l\'application.',
  );

  const VeilleLevel(this.id, this.label, this.cost, this.description);

  final String id;
  final String label;
  final String cost;
  final String description;

  static VeilleLevel fromId(String? value) => VeilleLevel.values.firstWhere(
    (VeilleLevel item) => item.id == value,
    orElse: () => VeilleLevel.off,
  );
}

/// Ce que fait la veille maintenant.
enum VeilleRunState {
  running('La veille tourne'),
  paused('En pause'),
  lowBattery('Veille arrêtée : batterie faible'),
  off('Veille arrêtée');

  const VeilleRunState(this.label);

  final String label;
}

/// Texte de la notification permanente de la veille.
String veilleNotificationText(int count) {
  if (count == 0) return 'À portée : 0 appareil';
  return 'À portée : $count appareil${count > 1 ? 's' : ''}';
}

/// Notification d'un message reçu hors de l'écran.
///
/// Le nom de la personne est toujours montré. Le début du message ne
/// s'affiche que si l'aperçu est autorisé dans les réglages.
class MessageNotice {
  const MessageNotice({required this.title, required this.body});

  final String title;
  final String body;

  static MessageNotice build({
    required String sender,
    required String text,
    required bool showPreview,
  }) {
    final String body = showPreview && text.trim().isNotEmpty
        ? text.trim()
        : 'Nouveau message';
    return MessageNotice(
      title: sender.trim().isEmpty ? 'Bluechat' : sender.trim(),
      body: body,
    );
  }
}

/// Règle pure, testée sans Android : niveau, pause et batterie.
class VeillePolicy {
  const VeillePolicy._();

  static const int lowBatteryLimit = 15;

  static VeilleRunState decide({
    required VeilleLevel level,
    required int battery,
    required bool charging,
    DateTime? pausedUntil,
    DateTime? now,
  }) {
    if (level == VeilleLevel.off) return VeilleRunState.off;
    final DateTime moment = now ?? DateTime.now();
    if (pausedUntil != null && pausedUntil.isAfter(moment)) {
      return VeilleRunState.paused;
    }
    if (battery < lowBatteryLimit && !charging) {
      return VeilleRunState.lowBattery;
    }
    return VeilleRunState.running;
  }
}

/// Lecture de l'état natif de la veille.
class VeilleStatus {
  const VeilleStatus({
    this.level = VeilleLevel.off,
    this.pausedUntil,
    this.boot = false,
    this.lowBattery = false,
    this.battery = 100,
    this.charging = false,
    this.running = false,
    this.notifications = true,
    this.pending = 0,
  });

  final VeilleLevel level;
  final DateTime? pausedUntil;
  final bool boot;
  final bool lowBattery;
  final int battery;
  final bool charging;
  final bool running;
  final bool notifications;
  final int pending;

  static VeilleStatus fromMap(Map<dynamic, dynamic>? map) {
    if (map == null) return const VeilleStatus(running: false);
    final int until = (map['pausedUntil'] as num?)?.toInt() ?? 0;
    return VeilleStatus(
      level: VeilleLevel.fromId(map['level'] as String?),
      pausedUntil: until > 0
          ? DateTime.fromMillisecondsSinceEpoch(until)
          : null,
      boot: map['boot'] == true,
      lowBattery: map['lowBattery'] == true,
      battery: (map['battery'] as num?)?.toInt() ?? 100,
      charging: map['charging'] == true,
      running: map['running'] == true,
      notifications: map['notifications'] != false,
      pending: (map['pending'] as num?)?.toInt() ?? 0,
    );
  }
}

/// Ce que la couche Android doit faire. Remplaçable dans les tests.
abstract class VeillePlatform {
  Future<VeilleStatus> status();
  Future<void> configure({required String name, required String hello});
  Future<void> start(VeilleLevel level);
  Future<void> stop();
  Future<void> pauseUntil(DateTime until);
  Future<void> resume();
  Future<void> setBoot(bool enabled);
  Future<List<Map<String, String>>> drainQueue();
  Future<bool> requestNotifications();
  Future<void> openNotificationSettings();
  Future<void> openBatterySettings();
  Future<void> openAutostartSettings();
  Future<bool> takeOpenVeille();
}

/// Pont vers `VeilleService.kt`.
class AndroidVeillePlatform implements VeillePlatform {
  const AndroidVeillePlatform();

  static const MethodChannel _channel = MethodChannel(
    'tech.gandxo.bluechat/veille',
  );

  /// Le pont répond en quelques millisecondes. Ce délai évite de bloquer
  /// l'interface si Android ne répond pas.
  static const Duration _timeout = Duration(milliseconds: 400);

  /// Dans `flutter test`, aucun service Android n'écoute le canal.
  static final bool _inTest =
      Platform.environment['FLUTTER_TEST'] == 'true';

  Future<T?> _invoke<T>(String method, [Map<String, dynamic>? args]) async {
    if (_inTest) return null;
    try {
      return await _channel.invokeMethod<T>(method, args).timeout(_timeout);
    } on Object {
      return null;
    }
  }

  @override
  Future<VeilleStatus> status() async {
    if (_inTest) return const VeilleStatus(running: false);
    try {
      final Map<dynamic, dynamic>? map = await _channel
          .invokeMapMethod<dynamic, dynamic>('status')
          .timeout(_timeout);
      return VeilleStatus.fromMap(map);
    } on Object {
      return const VeilleStatus(running: false);
    }
  }

  @override
  Future<void> configure({
    required String name,
    required String hello,
  }) async {
    await _invoke<void>('configure', <String, dynamic>{
      'name': name,
      'hello': hello,
    });
  }

  @override
  Future<void> start(VeilleLevel level) async {
    await _invoke<void>('start', <String, dynamic>{'level': level.id});
  }

  @override
  Future<void> stop() async {
    await _invoke<void>('stop');
  }

  @override
  Future<void> pauseUntil(DateTime until) async {
    await _invoke<void>('pause', <String, dynamic>{
      'until': until.millisecondsSinceEpoch,
    });
  }

  @override
  Future<void> resume() async {
    await _invoke<void>('resume');
  }

  @override
  Future<void> setBoot(bool enabled) async {
    await _invoke<void>('setBoot', <String, dynamic>{'enabled': enabled});
  }

  @override
  Future<List<Map<String, String>>> drainQueue() async {
    if (_inTest) return <Map<String, String>>[];
    try {
      final List<dynamic>? rows = await _channel
          .invokeListMethod<dynamic>('drainQueue')
          .timeout(_timeout);
      return (rows ?? <dynamic>[])
          .map((dynamic row) {
            final Map<dynamic, dynamic> map = row as Map<dynamic, dynamic>;
            return <String, String>{
              'id': (map['id'] ?? '').toString(),
              'data': (map['data'] ?? '').toString(),
            };
          })
          .where((Map<String, String> row) => row['data']!.isNotEmpty)
          .toList();
    } on Object {
      return <Map<String, String>>[];
    }
  }

  @override
  Future<bool> requestNotifications() async {
    if (_inTest) return true;
    return await _invoke<bool>('requestNotifications') ?? false;
  }

  @override
  Future<void> openNotificationSettings() async {
    await _invoke<void>('openNotificationSettings');
  }

  @override
  Future<void> openBatterySettings() async {
    await _invoke<void>('openBatterySettings');
  }

  @override
  Future<void> openAutostartSettings() async {
    await _invoke<void>('openAutostartSettings');
  }

  @override
  Future<bool> takeOpenVeille() async =>
      await _invoke<bool>('takeOpenVeille') ?? false;
}
