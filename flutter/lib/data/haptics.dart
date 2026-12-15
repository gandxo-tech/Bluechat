import 'package:flutter/services.dart';

/// Vibration courte de Bluechat. Rien si le réglage « Vibrer » est coupé
/// ou si le téléphone a coupé ses vibrations.
class BcHaptics {
  const BcHaptics._();

  static bool enabled = true;

  /// Envoi d'un message : vibration courte.
  static Future<void> sent() async {
    if (!enabled) return;
    await HapticFeedback.lightImpact();
  }

  /// Passage du seuil de 50 du glisser pour répondre : plus marquée.
  static Future<void> threshold() async {
    if (!enabled) return;
    await HapticFeedback.mediumImpact();
  }
}
