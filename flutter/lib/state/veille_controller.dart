import 'package:flutter/foundation.dart';

import '../data/veille.dart';

/// Pilote la veille : niveau, pause, batterie, redémarrage.
class VeilleController extends ChangeNotifier {
  VeilleController({VeillePlatform? platform, DateTime Function()? clock})
    : _platform = platform ?? const AndroidVeillePlatform(),
      _clock = clock ?? DateTime.now;

  final VeillePlatform _platform;
  final DateTime Function() _clock;

  VeilleLevel level = VeilleLevel.normal;
  DateTime? pausedUntil;
  bool boot = true;
  bool lowBattery = false;
  int battery = 100;
  bool charging = false;
  bool notifications = true;
  bool running = false;

  VeilleRunState get state => VeillePolicy.decide(
    level: level,
    battery: battery,
    charging: charging,
    pausedUntil: pausedUntil,
    now: _clock(),
  );

  bool get paused => state == VeilleRunState.paused;

  String get pauseLabel {
    final DateTime? until = pausedUntil;
    if (until == null || !until.isAfter(_clock())) return '';
    final DateTime local = until.toLocal();
    String two(int value) => value.toString().padLeft(2, '0');
    return '${two(local.hour)}:${two(local.minute)}';
  }

  Future<void> refresh() async {
    final VeilleStatus status = await _platform.status();
    level = status.level;
    pausedUntil = status.pausedUntil;
    boot = status.boot;
    lowBattery = status.lowBattery;
    battery = status.battery;
    charging = status.charging;
    notifications = status.notifications;
    running = status.running;
    notifyListeners();
  }

  Future<void> configure({required String name, required String hello}) =>
      _platform.configure(name: name, hello: hello);

  /// Le réglage « Recevoir app fermée » : la veille tourne ou s'arrête.
  bool get receiving => level != VeilleLevel.off;

  Future<void> setReceiving(bool value) async {
    if (value) {
      await setLevel(
        level == VeilleLevel.off ? VeilleLevel.normal : level,
      );
      if (!boot) await setBoot(true);
    } else {
      await setLevel(VeilleLevel.off);
    }
  }

  Future<void> setLevel(VeilleLevel value) async {
    level = value;
    pausedUntil = null;
    lowBattery = false;
    notifyListeners();
    if (value == VeilleLevel.off) {
      await _platform.stop();
    } else {
      await _platform.start(value);
    }
    await refresh();
  }

  /// Pause d'une heure, de huit heures, ou jusqu'à demain 7 h.
  Future<void> pause(Duration? duration) async {
    final DateTime now = _clock();
    final DateTime until = duration == null
        ? DateTime(now.year, now.month, now.day + 1, 7)
        : now.add(duration);
    pausedUntil = until;
    notifyListeners();
    await _platform.pauseUntil(until);
    await refresh();
  }

  Future<void> resume() async {
    pausedUntil = null;
    lowBattery = false;
    notifyListeners();
    await _platform.resume();
    if (level != VeilleLevel.off) await _platform.start(level);
    await refresh();
  }

  Future<void> setBoot(bool value) async {
    boot = value;
    notifyListeners();
    await _platform.setBoot(value);
  }

  Future<bool> askNotifications() async {
    final bool granted = await _platform.requestNotifications();
    notifications = granted;
    notifyListeners();
    return granted;
  }

  Future<List<Map<String, String>>> drain() => _platform.drainQueue();

  Future<bool> takeOpenVeille() => _platform.takeOpenVeille();

  Future<void> openNotificationSettings() =>
      _platform.openNotificationSettings();

  Future<void> openBatterySettings() => _platform.openBatterySettings();

  Future<void> openAutostartSettings() => _platform.openAutostartSettings();
}
