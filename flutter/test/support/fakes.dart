import 'dart:async';
import 'dart:io';
import 'dart:convert';
import 'dart:typed_data';

import 'package:bluechat/data/local_store.dart';
import 'package:bluechat/data/models.dart';
import 'package:bluechat/nearby/nearby_transport.dart';

/// Stockage en mémoire : remplace le fichier chiffré pendant les tests.
class MemoryStore extends LocalStore {
  Map<String, dynamic>? snapshot;
  final List<Map<String, dynamic>> writes = <Map<String, dynamic>>[];

  @override
  Future<void> init() async {}

  @override
  Future<Map<String, dynamic>?> readSnapshot() async => snapshot;

  @override
  Future<void> writeSnapshot(Map<String, dynamic> value) async {
    snapshot = Map<String, dynamic>.from(value);
    writes.add(value);
  }

  @override
  Future<List<BackupEntry>> listBackups() async => <BackupEntry>[];

  @override
  Future<String> attachmentsDir() async {
    final Directory dir = Directory.systemTemp.createTempSync('bluechat-files');
    return dir.path;
  }
}

/// Transport Bluetooth simulé : deux appareils reliés en mémoire.
class FakeTransport implements NearbyTransport {
  FakeTransport({this.endpointId = 'endpoint-local'});

  final String endpointId;
  final StreamController<NearbySignal> _controller =
      StreamController<NearbySignal>.broadcast();
  final List<Uint8List> sentPayloads = <Uint8List>[];

  FakeTransport? peer;
  String peerEndpointId = 'endpoint-peer';
  bool failSend = false;

  @override
  Stream<NearbySignal> get signals => _controller.stream;

  void emit(String type, Map<String, dynamic> data) {
    _controller.add(NearbySignal(type, <String, dynamic>{'id': peerEndpointId, ...data}));
  }

  /// Simule la connexion établie des deux côtés.
  Future<void> connectBoth() async {
    emit('connected', <String, dynamic>{});
    await Future<void>.delayed(Duration.zero);
  }

  @override
  Future<void> send(String id, Uint8List bytes) async {
    if (failSend) throw StateError('envoi coupé');
    sentPayloads.add(bytes);
    final FakeTransport? other = peer;
    if (other == null) return;
    other._controller.add(
      NearbySignal('payload', <String, dynamic>{
        'id': other.peerEndpointId,
        'data': base64Encode(bytes),
      }),
    );
    await Future<void>.delayed(Duration.zero);
  }

  @override
  Future<NearbyPermissions> checkPermissions() async =>
      const NearbyPermissions(granted: true, bluetooth: true);

  @override
  Future<NearbyPermissions> requestPermissions() async =>
      const NearbyPermissions(granted: true, bluetooth: true);

  @override
  Future<Map<String, dynamic>> status() async => <String, dynamic>{
    'bluetooth': true,
    'location': true,
    'sdk': 34,
    'advertising': true,
    'discovering': true,
  };

  @override
  Future<void> start(String name) async {}

  @override
  Future<void> startTransfer(String name) async {}

  @override
  Future<void> stop() async {}

  @override
  Future<void> connect(String id) async {}

  @override
  Future<void> accept(String id) async {}

  @override
  Future<void> reject(String id) async {}

  @override
  Future<void> disconnect(String id) async {}

  @override
  Future<void> openSettings() async {}
}
