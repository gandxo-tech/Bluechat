import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../state/app_state.dart';
import '../data/models.dart';
import 'nearby_transport.dart';

enum MeshStatus {
  stopped('Arrêté'),
  permissionNeeded('Permission à accorder'),
  permissionDenied('Permission refusée'),
  bluetoothOff('Bluetooth éteint'),
  looking('Recherche en cours'),
  connected('Contact connecté'),
  error('Erreur');

  const MeshStatus(this.label);

  final String label;
}

class MeshEndpoint {
  MeshEndpoint({required this.id, required this.name});

  final String id;
  String name;
  bool connecting = false;
  bool connected = false;
  String? contactId;
  String? contactName;
}

class IncomingRequest {
  const IncomingRequest({
    required this.id,
    required this.name,
    required this.code,
    required this.incoming,
  });

  final String id;
  final String name;
  final String code;
  final bool incoming;

  String get codeLabel =>
      code.length == 4 ? '${code.substring(0, 2)} ${code.substring(2)}' : code;
}

/// Cerveau de la couche Bluetooth : découverte, appairage, envoi de blocs.
class MeshController extends ChangeNotifier {
  MeshController(this.transport);

  final NearbyTransport transport;

  StreamSubscription<NearbySignal>? _subscription;
  AppState? _owner;
  bool _starting = false;
  bool _started = false;
  bool _disposed = false;

  MeshStatus status = MeshStatus.stopped;
  NearbyPermissions permissions = const NearbyPermissions(granted: false);
  bool advertising = false;
  bool discovering = false;
  String? lastError;
  String? notice;
  String advertisingName = '';

  final Map<String, MeshEndpoint> endpoints = <String, MeshEndpoint>{};
  final List<IncomingRequest> pending = <IncomingRequest>[];
  final List<String> events = <String>[];

  void attach(AppState owner) {
    _owner = owner;
  }

  List<MeshEndpoint> get connectedEndpoints => endpoints.values
      .where((MeshEndpoint endpoint) => endpoint.connected)
      .toList();

  bool get anyConnected => connectedEndpoints.isNotEmpty;

  MeshEndpoint? endpointForContact(String contactId) {
    for (final MeshEndpoint endpoint in endpoints.values) {
      if (endpoint.connected && endpoint.contactId == contactId)
        return endpoint;
    }
    return null;
  }

  String _clock() {
    final DateTime now = DateTime.now();
    String two(int value) => value.toString().padLeft(2, '0');
    return '${two(now.hour)}:${two(now.minute)}:${two(now.second)}';
  }

  void _log(String line) {
    events.insert(0, '${_clock()}  $line');
    if (events.length > 60) events.removeLast();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  Future<List<IncomingRequest>> debugPending() async => pending;

  /// Démarre la découverte et la publicité. Demande les permissions au bon moment.
  Future<void> start() async {
    if (_started) return;
    if (_starting) return;
    _starting = true;
    _subscription ??= transport.signals.listen(_onSignal);
    status = MeshStatus.looking;
    _log('Démarrage de la recherche');
    _notify();

    try {
      NearbyPermissions current = await transport.checkPermissions();
      permissions = current;
      if (!current.granted) {
        _log('Demande des permissions Bluetooth');
        current = await transport.requestPermissions();
        permissions = current;
      }
      if (!current.granted) {
        status = current.permanentlyDenied
            ? MeshStatus.permissionDenied
            : MeshStatus.permissionNeeded;
        notice = current.permanentlyDenied
            ? 'Les permissions Bluetooth sont refusées. Ouvre les réglages Android pour les accorder.'
            : 'Bluechat a besoin du Bluetooth pour trouver un contact.';
        _log('Permissions refusées : ${current.missing.join(', ')}');
        _notify();
        _starting = false;
        return;
      }
      if (!current.bluetooth) {
        status = MeshStatus.bluetoothOff;
        notice =
            'Le Bluetooth est éteint. Allume-le dans les réglages Android.';
        _log('Bluetooth éteint');
        _notify();
        _starting = false;
        return;
      }

      // Le nom diffusé suit la visibilité choisie et porte le début du code
      // du téléphone : un contact connu se reconnecte seul.
      advertisingName = _owner?.advertisingName ?? 'Bluechat';
      await transport.start(advertisingName);
      advertising = true;
      discovering = true;
      status = MeshStatus.looking;
      _started = true;
      notice = null;
      _log('Publicité : « $advertisingName »');
      _log('Recherche des appareils à portée');
    } on Object catch (error) {
      status = MeshStatus.error;
      lastError = error.toString();
      _log('Erreur au démarrage : $error');
    }
    _starting = false;
    _notify();
  }

  /// Relance la recherche : geste « tirer pour rafraîchir ».
  ///
  /// On ne coupe pas les connexions ni les transferts en cours : on relance
  /// seulement la publicité et la découverte.
  Future<void> refresh() async {
    _log('Nouvelle recherche demandée');
    _started = false;
    await start();
  }

  Future<void> stop() async {
    try {
      await transport.stop();
    } on Object catch (error) {
      lastError = error.toString();
    }
    advertising = false;
    discovering = false;
    endpoints.clear();
    pending.clear();
    status = MeshStatus.stopped;
    _started = false;
    _log('Recherche arrêtée');
    _notify();
  }

  /// Redemande les permissions puis relance.
  Future<void> requestAccess() async {
    permissions = await transport.requestPermissions();
    _log('Permissions : ${permissions.label}');
    _notify();
    if (permissions.usable) await start();
  }

  Future<void> openSettings() async {
    try {
      await transport.openSettings();
    } on Object catch (error) {
      lastError = error.toString();
    }
  }

  Future<void> connect(String endpointId) async {
    final MeshEndpoint? endpoint = endpoints[endpointId];
    if (endpoint == null) return;
    endpoint.connecting = true;
    _log('Connexion demandée à « ${endpoint.name} »');
    _notify();
    try {
      await transport.connect(endpointId);
    } on Object catch (error) {
      endpoint.connecting = false;
      lastError = error.toString();
      _log('Connexion impossible : $error');
      _notify();
    }
  }

  Future<void> accept(String endpointId) async {
    try {
      await transport.accept(endpointId);
      pending.removeWhere((IncomingRequest item) => item.id == endpointId);
      _log('Demande acceptée');
    } on Object catch (error) {
      lastError = error.toString();
      _log('Acceptation impossible : $error');
    }
    _notify();
  }

  Future<void> reject(String endpointId) async {
    try {
      await transport.reject(endpointId);
    } on Object catch (error) {
      lastError = error.toString();
    }
    pending.removeWhere((IncomingRequest item) => item.id == endpointId);
    endpoints.remove(endpointId);
    _log('Demande refusée');
    _notify();
  }

  Future<void> disconnect(String endpointId) async {
    try {
      await transport.disconnect(endpointId);
    } on Object catch (error) {
      lastError = error.toString();
    }
  }

  Future<bool> sendTo(String endpointId, Uint8List bytes) async {
    try {
      await transport.send(endpointId, bytes);
      return true;
    } on Object catch (error) {
      lastError = error.toString();
      _log('Envoi impossible : $error');
      _notify();
      return false;
    }
  }

  Future<Map<String, dynamic>> statusSnapshot() async {
    try {
      return await transport.status();
    } on Object {
      return <String, dynamic>{};
    }
  }

  void _onSignal(NearbySignal signal) {
    switch (signal.type) {
      case 'endpointFound':
        endpoints[signal.id] = MeshEndpoint(id: signal.id, name: signal.name);
        _log('Appareil trouvé : « ${signal.name} »');
        // Contact déjà connu : on se reconnecte sans attendre un geste.
        final String? known = _owner?.contactIdForAdvertisingName(signal.name);
        if (known != null &&
            _owner?.mesh.endpointForContact(known) == null &&
            !pending.any((IncomingRequest item) => item.id == signal.id)) {
          _log('Reconnexion automatique à « ${signal.name} »');
          unawaited(connect(signal.id));
        }
      case 'endpointLost':
        final MeshEndpoint? endpoint = endpoints[signal.id];
        if (endpoint != null && !endpoint.connected) {
          endpoints.remove(signal.id);
          _log('Appareil perdu : « ${endpoint.name} »');
        }
      case 'connectionInitiated':
        final String name = signal.name.isEmpty ? 'Appareil' : signal.name;
        endpoints[signal.id] = MeshEndpoint(id: signal.id, name: name)
          ..connecting = true;
        pending.removeWhere((IncomingRequest item) => item.id == signal.id);
        // Contact déjà connu (code du téléphone au bout du nom) : on accepte
        // tout de suite, sans redemander l'appairage.
        final String? known = _owner?.contactIdForAdvertisingName(name);
        if (known != null) {
          final MeshEndpoint knownEndpoint = endpoints[signal.id]!;
          knownEndpoint.contactId = known;
          knownEndpoint.contactName = _owner?.contactName(known) ?? name;
          _log('Connexion acceptée pour le contact connu « $name »');
          unawaited(accept(signal.id));
        } else {
          pending.add(
            IncomingRequest(
              id: signal.id,
              name: name,
              code: (signal.data['code'] as String?) ?? '',
              incoming: signal.data['incoming'] == true,
            ),
          );
          _log(
            'Appairage proposé par « $name », code ${signal.data['code'] ?? '----'}',
          );
        }
      case 'connected':
        final MeshEndpoint endpoint =
            endpoints[signal.id] ??
            MeshEndpoint(id: signal.id, name: 'Appareil');
        endpoint
          ..connected = true
          ..connecting = false;
        endpoints[signal.id] = endpoint;
        pending.removeWhere((IncomingRequest item) => item.id == signal.id);
        status = MeshStatus.connected;
        notice = null;
        _log('Connecté à « ${endpoint.name} »');
        _owner?.onTransportConnected(signal.id);
      case 'connectionFailed':
        final MeshEndpoint? endpoint = endpoints[signal.id];
        if (endpoint != null) endpoint.connecting = false;
        pending.removeWhere((IncomingRequest item) => item.id == signal.id);
        lastError =
            'La connexion a échoué (code ${signal.data['code'] ?? '?'}).';
        _log(lastError!);
      case 'disconnected':
        final MeshEndpoint? endpoint = endpoints[signal.id];
        if (endpoint != null) {
          endpoint
            ..connected = false
            ..contactId = null
            ..contactName = null;
        }
        if (!anyConnected) {
          status = MeshStatus.looking;
        }
        _log('Déconnecté de « ${endpoint?.name ?? signal.id} »');
        _owner?.onTransportDisconnected(signal.id);
      case 'payload':
        final String? data = signal.data['data'] as String?;
        if (data == null) return;
        _owner?.onTransportPayload(signal.id, base64Decode(data));
        return;
      case 'sendFailed':
        lastError = signal.message ?? 'Envoi impossible.';
        _log(lastError!);
      case 'error':
        lastError =
            '${signal.data['step'] ?? ''} : ${signal.message ?? 'erreur'}';
        _log(lastError!);
      default:
        _log('Événement : ${signal.type}');
    }
    _notify();
  }

  @override
  void dispose() {
    _disposed = true;
    _subscription?.cancel();
    super.dispose();
  }
}
