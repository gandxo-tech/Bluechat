import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';

import 'bc_theme.dart';

/// Titre de la maison : plat, à gauche, sans ombre ni relief.
class BcTitle extends StatelessWidget {
  const BcTitle(
    this.text, {
    super.key,
    this.size = 34,
    this.depth = 0,
    this.align = TextAlign.left,
  });

  final String text;
  final double size;

  /// Gardé pour compatibilité : le titre est toujours plat.
  final double depth;
  final TextAlign align;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      textAlign: align,
      style: Bc.base.copyWith(
        fontSize: size,
        fontWeight: FontWeight.w800,
        letterSpacing: size >= 26 ? -0.6 : -0.2,
        height: 1.15,
      ),
    );
  }
}

/// Ancienne pastille de la maison : supprimée du dessin.
class BcPastille extends StatelessWidget {
  const BcPastille({super.key, this.size = 8, this.color});

  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}

/// Action en texte bleu, à droite d'un en-tête.
class BcHeaderAction {
  const BcHeaderAction(this.label, {this.onPressed});

  final String label;
  final VoidCallback? onPressed;
}

/// En-tête unique : titre à gauche, actions en texte bleu à droite,
/// trait fin de séparation dessous. Rien d'autre.
class BcHeader extends StatelessWidget {
  const BcHeader({
    required this.title,
    super.key,
    this.onBack,
    this.actions = const <BcHeaderAction>[],
    this.trailing,
    this.avatar,
    this.compact = false,
  });

  final String title;
  final VoidCallback? onBack;
  final List<BcHeaderAction> actions;
  final Widget? trailing;

  /// Petit avatar rond posé avant le titre, quand une photo existe.
  final Widget? avatar;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return Material(
        color: Bc.surface,
        child: DecoratedBox(
          decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: Bc.line, width: 1)),
          ),
          child: SizedBox(
        height: compact ? 50 : 56,
        child: Row(
          children: <Widget>[
            if (onBack != null)
              InkResponse(
                onTap: onBack,
                radius: 24,
                child: SizedBox(
                  width: 46,
                  height: 56,
                  child: Center(
                    child: BcIcon(name: BcIconName.back, size: 20, color: Bc.blueSoft),
                  ),
                ),
              )
            else
              const SizedBox(width: 16),
            if (avatar != null) ...<Widget>[
              avatar!,
              const SizedBox(width: 10),
            ],
            Expanded(
              child: Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Bc.base.copyWith(
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.2,
                ),
              ),
            ),
            for (final BcHeaderAction action in actions)
              TextButton(
                onPressed: action.onPressed,
                style: TextButton.styleFrom(
                  minimumSize: const Size(0, 40),
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  foregroundColor: Bc.blueSoft,
                  shape: const RoundedRectangleBorder(),
                  textStyle: const TextStyle(
                    fontFamily: 'Roboto',
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                child: Text(action.label),
              ),
            if (trailing != null) trailing!,
            const SizedBox(width: 6),
          ],
        ),
          ),
        ),
    );
  }
}

/// Barre de navigation du bas : plate, blanche, trait fin en haut.
class BcNavBar extends StatelessWidget {
  const BcNavBar({required this.index, required this.onSelect, super.key});

  final int index;
  final ValueChanged<int> onSelect;

  static const List<(String, BcIconName)> items = <(String, BcIconName)>[
    ('Discussions', BcIconName.chat),
    ('Salons', BcIconName.room),
    ('Profil', BcIconName.person),
  ];

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: Bc.surface,
        border: Border(top: BorderSide(color: Bc.line, width: 1)),
      ),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 56,
          child: Row(
            children: <Widget>[
              for (int i = 0; i < items.length; i++)
                Expanded(
                  child: InkResponse(
                    onTap: () => onSelect(i),
                    radius: 40,
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: <Widget>[
                        BcIcon(
                          name: items[i].$2,
                          size: 21,
                          color: i == index ? Bc.blueSoft : Bc.muted,
                          stroke: 1.4,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          items[i].$1,
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: i == index
                                ? FontWeight.w700
                                : FontWeight.w500,
                            color: i == index ? Bc.blueSoft : Bc.muted,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Barre blanche : le bouton principal.
class BcBar extends StatelessWidget {
  const BcBar({
    required this.label,
    super.key,
    this.onPressed,
    this.icon,
    this.busy = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final BcIconName? icon;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final bool enabled = onPressed != null && !busy;
    return SizedBox(
      width: double.infinity,
              height: 50,
        child: TextButton(
        onPressed: enabled ? onPressed : null,
        style: TextButton.styleFrom(
          backgroundColor: enabled ? Bc.blue : Bc.blue.withValues(alpha: 0.4),
          foregroundColor: Bc.outgoingText,
          disabledBackgroundColor: Bc.line,
          shape: const RoundedRectangleBorder(),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            if (busy)
              SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Bc.outgoingText,
                ),
              )
            else if (icon != null)
              BcIcon(name: icon!, size: 20, color: Bc.outgoingText),
            if (busy || icon != null) const SizedBox(width: 10),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.2,
                  color: enabled ? Bc.outgoingText : Bc.muted,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Bouton secondaire, contour fin.
class BcGhost extends StatelessWidget {
  const BcGhost({
    required this.label,
    super.key,
    this.onPressed,
    this.icon,
    this.danger = false,
    this.expand = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final BcIconName? icon;
  final bool danger;
  final bool expand;

  @override
  Widget build(BuildContext context) {
    final Color tone = danger ? Bc.red : Bc.blueSoft;
    final Widget content = Row(
      mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
      mainAxisAlignment: expand
          ? MainAxisAlignment.center
          : MainAxisAlignment.start,
      children: <Widget>[
        if (icon != null) ...<Widget>[
          BcIcon(name: icon!, size: 18, color: tone),
          const SizedBox(width: 8),
        ],
        Flexible(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w600,
              color: tone,
            ),
          ),
        ),
      ],
    );

    return TextButton(
      onPressed: onPressed,
      style: TextButton.styleFrom(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        minimumSize: expand
            ? const Size(double.infinity, 46)
            : const Size(0, 44),
        backgroundColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Bc.radius),
          side: BorderSide(
            color: danger ? Bc.red.withValues(alpha: 0.5) : Bc.line,
          ),
        ),
      ),
      child: content,
    );
  }
}

/// Étiquette discrète.
class BcPill extends StatelessWidget {
  const BcPill({
    required this.label,
    super.key,
    this.active = false,
    this.dot = false,
  });

  final String label;
  final bool active;
  final bool dot;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 6),
      decoration: const BoxDecoration(),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          if (dot) ...<Widget>[BcPastille(size: 6), const SizedBox(width: 6)],
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                letterSpacing: 0.8,
                color: active ? Bc.blueSoft : Bc.muted,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Petit titre de section, en capitales espacées.
class BcSectionTitle extends StatelessWidget {
  const BcSectionTitle(this.label, {super.key, this.trailing});

  final String label;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: <Widget>[
        Text(
          label.toUpperCase(),
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            letterSpacing: 1.6,
            color: Bc.muted,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(child: Container(height: 1, color: Bc.line)),
        if (trailing != null) ...<Widget>[const SizedBox(width: 10), trailing!],
      ],
    );
  }
}

/// Bloc plat : fond blanc, aucun arrondi, aucun bord, trait fin en bas.
class BcCard extends StatelessWidget {
  const BcCard({
    required this.child,
    super.key,
    this.padding = const EdgeInsets.fromLTRB(16, 14, 16, 14),
  });

  final Widget child;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Bc.surface,
      child: Container(
        width: double.infinity,
        padding: padding,
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: Bc.line, width: 1)),
        ),
        child: child,
      ),
    );
  }
}

/// Ligne de liste plate : avatar, titre, sous-titre, heure, séparateur.
class BcListRow extends StatelessWidget {
  const BcListRow({
    required this.title,
    super.key,
    this.subtitle,
    this.trailing,
    this.leading,
    this.onTap,
    this.onLongPress,
    this.height = 72,
    this.indent = 0,
    this.tint,
  });

  final String title;
  final String? subtitle;
  final Widget? trailing;
  final Widget? leading;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final double height;
  final double indent;
  final Color? tint;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Bc.surface,
      child: InkWell(
        onTap: onTap,
        onLongPress: onLongPress,
        child: Column(
          children: <Widget>[
            SizedBox(
              height: height,
              child: Padding(
                padding: const EdgeInsets.only(left: 16, right: 16),
                child: Row(
                  children: <Widget>[
                    if (leading != null) ...<Widget>[
                      leading!,
                      const SizedBox(width: 12),
                    ],
                    Expanded(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                              color: tint ?? Bc.white,
                            ),
                          ),
                          if (subtitle != null) ...<Widget>[
                            const SizedBox(height: 3),
                            Text(
                              subtitle!,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 13,
                                color: Bc.muted,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    if (trailing != null) ...<Widget>[
                      const SizedBox(width: 10),
                      trailing!,
                    ],
                  ],
                ),
              ),
            ),
            Padding(
              padding: EdgeInsets.only(left: indent),
              child: Container(height: 1, color: Bc.line),
            ),
          ],
        ),
      ),
    );
  }
}

enum BcIconName {
  bluetooth,
  lock,
  gear,
  camera,
  gallery,
  send,
  back,
  close,
  eye,
  eyeOff,
  mask,
  trash,
  save,
  check,
  kid,
  key,
  attach,
  mic,
  users,
  play,
  pause,
  file,
  more,
  copy,
  plus,
  search,
  pin,
  archive,
  bell,
  bellOff,
  edit,
  info,
  sun,
  moon,
  userX,
  smile,
  paw,
  cup,
  ball,
  car,
  bulb,
  hash,
  backspace,
  done,
  doneAll,
  clock,
  radioOn,
  radioOff,
  mix,
  shield,
  doc,
  refresh,
  chat,
  room,
  person,
  thumbUp,
  heart,
  laugh,
  surprise,
  sad,
  thanks,
}

/// Une seule famille d'icônes : Hugeicons, style trait arrondi.
///
/// [filled] marque l'état actif : trait plus épais et pastille pleine, dans la
/// même couleur. Le paquet gratuit ne fournit que le style trait arrondi.
class BcIcon extends StatelessWidget {
  BcIcon({
    required this.name,
    super.key,
    this.size = 20,
    this.color,
    this.stroke = 1.5,
    this.filled = false,
  });

  final BcIconName name;
  final double size;
  final Color? color;
  final double stroke;
  final bool filled;

  /// La table complète, vérifiée par le test des icônes.
  static const Map<BcIconName, List<List<dynamic>>> iconsForTest = _icons;

  static const Map<BcIconName, List<List<dynamic>>> _icons =
      <BcIconName, List<List<dynamic>>>{
        BcIconName.bluetooth: HugeIcons.strokeRoundedBluetooth,
        BcIconName.lock: HugeIcons.strokeRoundedSquareLock01,
        BcIconName.gear: HugeIcons.strokeRoundedSettings01,
        BcIconName.camera: HugeIcons.strokeRoundedCamera01,
        BcIconName.gallery: HugeIcons.strokeRoundedImage01,
        BcIconName.send: HugeIcons.strokeRoundedSent,
        BcIconName.back: HugeIcons.strokeRoundedArrowLeft01,
        BcIconName.close: HugeIcons.strokeRoundedCancel01,
        BcIconName.eye: HugeIcons.strokeRoundedView,
        BcIconName.eyeOff: HugeIcons.strokeRoundedViewOffSlash,
        BcIconName.mask: HugeIcons.strokeRoundedIncognito,
        BcIconName.trash: HugeIcons.strokeRoundedDelete02,
        BcIconName.save: HugeIcons.strokeRoundedSave,
        BcIconName.check: HugeIcons.strokeRoundedTick02,
        BcIconName.kid: HugeIcons.strokeRoundedUserCircle,
        BcIconName.key: HugeIcons.strokeRoundedKey01,
        BcIconName.attach: HugeIcons.strokeRoundedAttachment,
        BcIconName.mic: HugeIcons.strokeRoundedMic01,
        BcIconName.users: HugeIcons.strokeRoundedUserGroup,
        BcIconName.play: HugeIcons.strokeRoundedPlay,
        BcIconName.pause: HugeIcons.strokeRoundedPause,
        BcIconName.file: HugeIcons.strokeRoundedFile01,
        BcIconName.more: HugeIcons.strokeRoundedMoreHorizontal,
        BcIconName.copy: HugeIcons.strokeRoundedCopy01,
        BcIconName.plus: HugeIcons.strokeRoundedPlusSign,
        BcIconName.search: HugeIcons.strokeRoundedSearch01,
        BcIconName.pin: HugeIcons.strokeRoundedPin02,
        BcIconName.archive: HugeIcons.strokeRoundedArchive,
        BcIconName.bell: HugeIcons.strokeRoundedNotification01,
        BcIconName.bellOff: HugeIcons.strokeRoundedNotificationOff01,
        BcIconName.edit: HugeIcons.strokeRoundedPencilEdit01,
        BcIconName.info: HugeIcons.strokeRoundedInformationCircle,
        BcIconName.sun: HugeIcons.strokeRoundedSun01,
        BcIconName.moon: HugeIcons.strokeRoundedMoon01,
        BcIconName.userX: HugeIcons.strokeRoundedUserBlock01,
        BcIconName.smile: HugeIcons.strokeRoundedSmile,
        BcIconName.paw: HugeIcons.strokeRoundedPawPrint,
        BcIconName.cup: HugeIcons.strokeRoundedCoffee01,
        BcIconName.ball: HugeIcons.strokeRoundedFootball,
        BcIconName.car: HugeIcons.strokeRoundedCar01,
        BcIconName.bulb: HugeIcons.strokeRoundedBulb,
        BcIconName.hash: HugeIcons.strokeRoundedHashtag,
        BcIconName.backspace: HugeIcons.strokeRoundedEraser,
        BcIconName.done: HugeIcons.strokeRoundedTick01,
        BcIconName.doneAll: HugeIcons.strokeRoundedTickDouble01,
        BcIconName.clock: HugeIcons.strokeRoundedClock01,
        BcIconName.radioOn: HugeIcons.strokeRoundedRadioButton,
        BcIconName.radioOff: HugeIcons.strokeRoundedRadioOff,
        BcIconName.mix: HugeIcons.strokeRoundedBlend,
        BcIconName.shield: HugeIcons.strokeRoundedShield01,
        BcIconName.doc: HugeIcons.strokeRoundedDoc01,
        BcIconName.refresh: HugeIcons.strokeRoundedRefresh,
        BcIconName.chat: HugeIcons.strokeRoundedChat01,
        BcIconName.room: HugeIcons.strokeRoundedHashtag,
        BcIconName.person: HugeIcons.strokeRoundedUser,
        BcIconName.thumbUp: HugeIcons.strokeRoundedThumbsUp,
        BcIconName.heart: HugeIcons.strokeRoundedFavourite,
        BcIconName.laugh: HugeIcons.strokeRoundedLaughing,
        BcIconName.surprise: HugeIcons.strokeRoundedSurprise,
        BcIconName.sad: HugeIcons.strokeRoundedSad01,
        BcIconName.thanks: HugeIcons.strokeRoundedHandPrayer,
      };

  @override
  Widget build(BuildContext context) {
    final double side = size >= 22
        ? 24
        : size >= 18
        ? 20
        : size;
    final Color tone = color ?? Bc.white;
    Widget icon = HugeIcon(
      icon: _icons[name]!,
      size: side,
      color: tone,
      strokeWidth: filled ? 2.2 : stroke,
    );
    if (filled) {
      icon = Container(
        width: side + 8,
        height: side + 8,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: tone.withValues(alpha: 0.14),
          shape: BoxShape.circle,
        ),
        child: icon,
      );
    }
    return icon;
  }
}
