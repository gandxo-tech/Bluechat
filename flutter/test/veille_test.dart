import 'package:bluechat/data/veille.dart';
import 'package:bluechat/state/veille_controller.dart';
import 'package:flutter_test/flutter_test.dart';

class FakeVeille implements VeillePlatform {
  VeilleLevel level = VeilleLevel.normal;
  DateTime? pausedUntil;
  bool boot = false;
  bool lowBattery = false;
  int battery = 100;
  bool charging = false;
  bool notifications = true;
  bool running = true;
  int starts = 0;
  int stops = 0;

  @override
  Future<VeilleStatus> status() async => VeilleStatus(
    level: level,
    pausedUntil: pausedUntil,
    boot: boot,
    lowBattery: lowBattery,
    battery: battery,
    charging: charging,
    running: running,
    notifications: notifications,
  );

  @override
  Future<void> configure({required String name, required String hello}) async {}

  @override
  Future<void> start(VeilleLevel value) async {
    starts++;
    level = value;
    running = value != VeilleLevel.off;
    pausedUntil = null;
  }

  @override
  Future<void> stop() async {
    stops++;
    level = VeilleLevel.off;
    running = false;
  }

  @override
  Future<void> pauseUntil(DateTime until) async {
    pausedUntil = until;
    running = false;
  }

  @override
  Future<void> resume() async {
    pausedUntil = null;
    lowBattery = false;
    running = level != VeilleLevel.off;
  }

  @override
  Future<void> setBoot(bool enabled) async => boot = enabled;

  @override
  Future<List<Map<String, String>>> drainQueue() async => <Map<String, String>>[];

  @override
  Future<bool> requestNotifications() async {
    notifications = true;
    return true;
  }

  @override
  Future<void> openNotificationSettings() async {}
  @override
  Future<void> openBatterySettings() async {}
  @override
  Future<void> openAutostartSettings() async {}
  @override
  Future<bool> takeOpenVeille() async => false;
}

void main() {
  test('règle : les trois niveaux', () {
    expect(
      VeillePolicy.decide(
        level: VeilleLevel.off,
        battery: 80,
        charging: false,
      ),
      VeilleRunState.off,
    );
    expect(
      VeillePolicy.decide(
        level: VeilleLevel.eco,
        battery: 80,
        charging: false,
      ),
      VeilleRunState.running,
    );
    expect(
      VeillePolicy.decide(
        level: VeilleLevel.normal,
        battery: 80,
        charging: false,
      ),
      VeilleRunState.running,
    );
    expect(VeilleLevel.eco.cost, contains('1 %'));
    expect(VeilleLevel.normal.cost, contains('2 à 3'));
    expect(VeilleLevel.off.cost, 'aucune réception');
  });

  test('arrêt sous 15 % et reprise au branchement', () {
    expect(
      VeillePolicy.decide(
        level: VeilleLevel.normal,
        battery: 14,
        charging: false,
      ),
      VeilleRunState.lowBattery,
    );
    expect(
      VeillePolicy.decide(
        level: VeilleLevel.normal,
        battery: 15,
        charging: false,
      ),
      VeilleRunState.running,
    );
    expect(
      VeillePolicy.decide(
        level: VeilleLevel.normal,
        battery: 8,
        charging: true,
      ),
      VeilleRunState.running,
    );
  });

  test('pause temporaire : l\'état passe en pause puis revient', () async {
    final FakeVeille platform = FakeVeille();
    final DateTime now = DateTime(2026, 12, 12, 9);
    final VeilleController controller = VeilleController(
      platform: platform,
      clock: () => now,
    );

    await controller.pause(const Duration(hours: 1));
    expect(controller.state, VeilleRunState.paused);
    expect(controller.pausedUntil, now.add(const Duration(hours: 1)));
    expect(controller.pauseLabel, '10:00');

    await controller.resume();
    expect(controller.state, VeilleRunState.running);
    expect(platform.pausedUntil, isNull);
  });

  test('changer de niveau pilote le service natif', () async {
    final FakeVeille platform = FakeVeille();
    final VeilleController controller = VeilleController(platform: platform);

    await controller.setLevel(VeilleLevel.eco);
    expect(controller.level, VeilleLevel.eco);
    expect(platform.starts, 1);

    await controller.setLevel(VeilleLevel.normal);
    expect(platform.starts, 2);

    await controller.setLevel(VeilleLevel.off);
    expect(controller.state, VeilleRunState.off);
    expect(platform.stops, 1);
    expect(platform.running, isFalse);
  });

  test('batterie faible et reprise : la règle suit le téléphone', () async {
    final FakeVeille platform = FakeVeille()..battery = 10;
    final VeilleController controller = VeilleController(platform: platform);
    await controller.refresh();
    expect(controller.state, VeilleRunState.lowBattery);

    platform.charging = true;
    await controller.refresh();
    expect(controller.state, VeilleRunState.running);

    platform.charging = false;
    platform.battery = 60;
    await controller.refresh();
    expect(controller.state, VeilleRunState.running);
  });

  test('le texte de la notification suit le nombre d\'appareils', () {
    expect(veilleNotificationText(0), 'À portée : 0 appareil');
    expect(veilleNotificationText(1), 'À portée : 1 appareil');
    expect(veilleNotificationText(3), 'À portée : 3 appareils');
    // Le texte ne change pas tout seul : même nombre, même phrase.
    expect(veilleNotificationText(3), veilleNotificationText(3));
  });

  test('un message reçu app fermée donne le nom et le début', () {
    final MessageNotice shown = MessageNotice.build(
      sender: 'Awa',
      text: 'Oui, je suis au marché. Le Bluetooth passe bien.',
      showPreview: true,
    );
    expect(shown.title, 'Awa');
    expect(shown.body, startsWith('Oui, je suis au marché'));

    // Aperçu masqué : le nom reste, le texte disparaît.
    final MessageNotice hidden = MessageNotice.build(
      sender: 'Awa',
      text: 'Oui, je suis au marché.',
      showPreview: false,
    );
    expect(hidden.title, 'Awa');
    expect(hidden.body, 'Nouveau message');
  });

  test('le réglage éteint n\'arrête tout et ne démarre rien', () async {
    final FakeVeille platform = FakeVeille()
      ..level = VeilleLevel.off
      ..boot = false
      ..running = false;
    final VeilleController controller = VeilleController(platform: platform);
    await controller.refresh();
    expect(controller.receiving, isFalse);

    await controller.setReceiving(false);
    expect(platform.starts, 0);
    expect(platform.stops, 1);
    expect(controller.receiving, isFalse);

    await controller.setReceiving(true);
    expect(platform.starts, 1);
    // Activer la réception autorise aussi la reprise au redémarrage.
    expect(platform.boot, isTrue);
    expect(controller.receiving, isTrue);
  });

  test('le réglage de reprise au redémarrage est transmis', () async {
    final FakeVeille platform = FakeVeille();
    final VeilleController controller = VeilleController(platform: platform);
    await controller.setBoot(false);
    expect(controller.boot, isFalse);
    expect(platform.boot, isFalse);
  });

  test('la veille est éteinte par défaut', () {
    final FakeVeille platform = FakeVeille();
    final VeilleController controller = VeilleController(platform: platform);
    expect(controller.level, VeilleLevel.off);
  });
}
