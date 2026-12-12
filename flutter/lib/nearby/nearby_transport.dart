import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';

/// État des permissions Bluetooth et localisation.
class NearbyPermissions {
  const NearbyPermissions({
    required this.granted,
    this.missing = const <String>[],
    this.permanentlyDenied = false,
    this.bluetooth = false,
    this.location = true,
  });

  /// Toutes les permissions demandées sont accordées.
  final bool granted;
  final List<String> missing;

  /// L'utilisateur a coché « ne plus demander ».
  final bool permanentlyDenied;
  final bool bluetooth;
  final bool location;

  bool get usable => granted && bluetooth;

  static NearbyPermissions fromMap(Map<dynamic, dynamic> map) {
    return NearbyPermissions(
      granted: map['granted'] == true,
      missing: (map['missing'] as List<dynamic>? ?? <dynamic>[])
          .map((dynamic item) => item.toString())
          .toList(),
      permanentlyDenied: map['permanentlyDenied'] == true,
      bluetooth: map['bluetooth'] == true,
      location: map['location'] != false,
    );
  }

  String get label {
    if (granted && bluetooth) return 'Autorisé';
    if (!granted) return 'Permission refusée';
    if (!bluetooth) return 'Bluetooth éteint';
    return 'Indisponible';
  }
}

/// Signal brut envoyé par la couche Android.
class NearbySignal {
  const NearbySignal(this.type, this.data);

  final String type;
  final Map<String, dynamic> data;

  String get id => (data['id'] as String?) ?? '';
  String get name => (data['name'] as String?) ?? '';
  String? get message => data['message'] as String?;

  @override
  String toString() => '$type ${data['id'] ?? ''}';
}

abstract class NearbyTransport {
  Stream<NearbySignal> get signals;
  Future<NearbyPermissions> checkPermissions();
  Future<NearbyPermissions> requestPermissions();
  Future<Map<String, dynamic>> status();
  Future<void> openSettings();
  Future<void> start(String name);

  /// Canal séparé, réservé au transfert entre deux téléphones.
  Future<void> startTransfer(String name);

  Future<void> stop();
  Future<void> connect(String id);
  Future<void> accept(String id);
  Future<void> reject(String id);
  Future<void> disconnect(String id);
  Future<void> send(String id, Uint8List bytes);
}

/// Pont Dart vers `NearbyBridge.kt` (API Nearby Connections de Google).
class AndroidNearbyTransport implements NearbyTransport {
  AndroidNearbyTransport();

  static const MethodChannel _methods = MethodChannel('tech.gandxo.bluechat/nearby');
  static const EventChannel _events = EventChannel('tech.gandxo.bluechat/nearby/events');

  Stream<NearbySignal>? _signals;

  @override
  Stream<NearbySignal> get signals {
    return _signals ??= _events.receiveBroadcastStream().map((dynamic raw) {
      final Map<dynamic, dynamic> map = (raw as Map<dynamic, dynamic>?) ?? <dynamic, dynamic>{};
      return NearbySignal(
        (map['type'] as String?) ?? 'unknown',
        map.map((dynamic key, dynamic value) => MapEntry<String, dynamic>(key.toString(), value)),
      );
    });
  }

  @override
  Future<NearbyPermissions> checkPermissions() async {
    final Map<dynamic, dynamic>? result =
        await _methods.invokeMapMethod<dynamic, dynamic>('permissions');
    return NearbyPermissions.fromMap(result ?? <dynamic, dynamic>{});
  }

  @override
  Future<NearbyPermissions> requestPermissions() async {
    final Map<dynamic, dynamic>? result =
        await _methods.invokeMapMethod<dynamic, dynamic>('requestPermissions');
    return NearbyPermissions.fromMap(result ?? <dynamic, dynamic>{});
  }

  @override
  Future<Map<String, dynamic>> status() async {
    final Map<dynamic, dynamic>? result =
        await _methods.invokeMapMethod<dynamic, dynamic>('status');
    return (result ?? <dynamic, dynamic>{}).map(
      (dynamic key, dynamic value) => MapEntry<String, dynamic>(key.toString(), value),
    );
  }

  @override
  Future<void> openSettings() => _methods.invokeMethod<void>('openSettings');

  @override
  Future<void> start(String name) => _methods.invokeMethod<void>('start', <String, dynamic>{'name': name});

  @override
  Future<void> startTransfer(String name) => _methods.invokeMethod<void>(
    'startTransfer',
    <String, dynamic>{'name': name},
  );

  @override
  Future<void> stop() => _methods.invokeMethod<void>('stop');

  @override
  Future<void> connect(String id) => _methods.invokeMethod<void>('connect', <String, dynamic>{'id': id});

  @override
  Future<void> accept(String id) => _methods.invokeMethod<void>('accept', <String, dynamic>{'id': id});

  @override
  Future<void> reject(String id) => _methods.invokeMethod<void>('reject', <String, dynamic>{'id': id});

  @override
  Future<void> disconnect(String id) =>
      _methods.invokeMethod<void>('disconnect', <String, dynamic>{'id': id});

  @override
  Future<void> send(String id, Uint8List bytes) => _methods.invokeMethod<void>(
    'send',
    <String, dynamic>{'id': id, 'data': base64Encode(bytes)},
  );
}
