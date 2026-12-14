import '../theme/bc_widgets.dart';

/// Une réaction rapide du menu d'un message.
///
/// L'identifiant est un mot stable, envoyé tel quel dans le message chiffré.
/// L'interface ne montre jamais cet identifiant, seulement l'icône au trait et
/// le libellé.
class BcReaction {
  const BcReaction(this.id, this.label, this.icon);

  final String id;
  final String label;
  final BcIconName icon;
}

/// Les six réactions, dans l'ordre du menu.
const List<BcReaction> reactions = <BcReaction>[
  BcReaction('bien-vu', 'Bien vu', BcIconName.thumbUp),
  BcReaction('coeur', 'Cœur', BcIconName.heart),
  BcReaction('rire', 'Rire', BcIconName.laugh),
  BcReaction('surprise', 'Surprise', BcIconName.surprise),
  BcReaction('triste', 'Triste', BcIconName.sad),
  BcReaction('merci', 'Merci', BcIconName.thanks),
];

/// Réaction inconnue (ancienne version ou autre appareil) : icône neutre.
const BcReaction unknownReaction = BcReaction('', 'Réaction', BcIconName.smile);

BcReaction reactionFor(String id) {
  for (final BcReaction item in reactions) {
    if (item.id == id) return item;
  }
  return unknownReaction;
}
