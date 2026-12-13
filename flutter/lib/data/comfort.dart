import 'dart:io';

import 'package:flutter/services.dart';

/// Petits appels au téléphone : notification, position, Plans.
///
/// Aucun réseau n'est utilisé ici : Android affiche la notification et ouvre
/// l'application Plans installée.
class Comfort {
  const Comfort._();

  static const MethodChannel _channel = MethodChannel(
    'tech.gandxo.bluechat/comfort',
  );

  static bool get _canCall => !Platform.environment.containsKey('FLUTTER_TEST');

  /// Affiche une notification de message. Le texte dépend du réglage.
  static Future<void> notify(String title, String body) async {
    if (!_canCall) return;
    try {
      await _channel.invokeMethod<void>('notify', <String, dynamic>{
        'title': title,
        'body': body,
      });
    } on Object {
      // Pas de notification possible : le message reste dans l'app.
    }
  }

  /// Position approximative. La permission est demandée à cet appel seulement.
  static Future<({double lat, double lng})?> location() async {
    if (!_canCall) return null;
    try {
      final Map<dynamic, dynamic>? result = await _channel
          .invokeMethod<Map<dynamic, dynamic>>('location');
      final num? lat = result?['lat'] as num?;
      final num? lng = result?['lng'] as num?;
      if (lat == null || lng == null) return null;
      return (lat: lat.toDouble(), lng: lng.toDouble());
    } on Object {
      return null;
    }
  }

  static Future<void> openMap(double lat, double lng) async {
    if (!_canCall) return;
    try {
      await _channel.invokeMethod<void>('openMap', <String, dynamic>{
        'lat': lat,
        'lng': lng,
      });
    } on Object {
      // Rien à ouvrir.
    }
  }
}
