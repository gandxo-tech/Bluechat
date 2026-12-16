import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';

import 'bc_theme.dart';

/// Titre de la maison : plat, à gauche, sans ombre ni relief.
class BcTitle extends StatelessWidget {
  const BcTitle(
    this.text, {
    super.key,
    this.size = 28,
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
        fontWeight: FontWeight.w600,
        letterSpacing: -0.4,
        height: 1.2,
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
  const BcHeaderAction(this.label, {this.onPressed, this.icon});

  final String label;
  final VoidCallback? onPressed;
  final BcIconName? icon;
}

/// En-tête de la maison : titre 17 en 600, sous-titre 12 gris, une seule
/// action en pastille bleu clair, trait fin de séparation dessous.
class BcHeader extends StatelessWidget {
  const BcHeader({
    required this.title,
    super.key,
    this.subtitle,
    this.onBack,
    this.actions = const <BcHeaderAction>[],
    this.trailing,
    this.avatar,
    this.compact = false,
  });

  final String title;

  /// Ligne sous le titre : « chiffré », « À portée »…
  final String? subtitle;
  final VoidCallback? onBack;
  final List<BcHeaderAction> actions;
  final Widget? trailing;

  /// Petit avatar rond posé avant le titre, quand une photo existe.
  final Widget? avatar;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return Container(
      color: Bc.bg,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: DecoratedBox(
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: Bc.line, width: 1)),
        ),
        child: SizedBox(
          height: 56,
          child: Row(
            children: <Widget>[
              if (onBack != null)
                Semantics(
                  button: true,
                  label: 'Retour',
                  child: Tooltip(
                    message: 'Retour',
                                          child: InkResponse(
                      onTap: onBack,
                      radius: 24,
                      child: Container(
                        width: 48,
                        height: 48,
                        decoration: BoxDecoration(
                          color: Bc.surface,
                          shape: BoxShape.circle,
                          border: Border.all(color: Bc.line),
                          boxShadow: const <BoxShadow>[
                            BoxShadow(
                              color: Color(0x14000000),
                              blurRadius: 6,
                              offset: Offset(0, 2),
                            ),
                          ],
                        ),
                        child: Center(
                          child: BcIcon(
                            name: BcIconName.back,
                            size: 18,
                            color: Bc.blue,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              if (avatar != null) ...<Widget>[
                avatar!,
                const SizedBox(width: 10),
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
                      style: Bc.base.copyWith(
                        fontSize: 18,
                        fontWeight: FontWeight.w600,
                        color: Bc.white,
                      ),
                    ),
                    if (subtitle != null) ...<Widget>[
                      const SizedBox(height: 2),
                      Text(
                        subtitle!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 13, color: Bc.muted),
                      ),
                    ],
                  ],
                ),
              ),
              for (final BcHeaderAction action in actions)
                Padding(
                  padding: const EdgeInsets.only(left: 8),
                  child: _HeaderPill(
                    label: action.label,
                    icon: action.icon,
                    onPressed: action.onPressed,
                  ),
                ),
              if (trailing != null) trailing!,
              if (onBack == null && actions.isEmpty && trailing == null)
                const SizedBox(width: 2),
            ],
          ),
        ),
      ),
    );
  }
}

/// Pastille ronde bleu très clair de l'en-tête.
class _HeaderPill extends StatelessWidget {
  const _HeaderPill({required this.label, this.icon, this.onPressed});

  final String label;
  final BcIconName? icon;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return TextButton(
      onPressed: onPressed,
      style: TextButton.styleFrom(
        backgroundColor: Bc.blueWash,
        foregroundColor: Bc.blueSoft,
        minimumSize: const Size(48, 48),
        padding: const EdgeInsets.symmetric(horizontal: 12),
        tapTargetSize: MaterialTapTargetSize.padded,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Bc.radiusPill),
          side: BorderSide(color: Bc.blueTint),
        ),
        textStyle: const TextStyle(
          fontFamily: 'Inter',
          fontSize: 12.5,
          fontWeight: FontWeight.w600,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          if (icon != null) ...<Widget>[
            BcIcon(name: icon!, size: 15, color: Bc.blueSoft),
            const SizedBox(width: 6),
          ],
          Text(label),
        ],
      ),
    );
  }
}

/// Barre de navigation du bas : 58 de haut, blanche, trait en haut.
class BcNavBar extends StatelessWidget {
  const BcNavBar({required this.index, required this.onSelect, super.key});

  final int index;
  final ValueChanged<int> onSelect;

  static const List<(String, BcIconName)> items = <(String, BcIconName)>[
    ('Discussions', BcIconName.chat),
    ('À portée', BcIconName.bluetooth),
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
          height: 58,
          child: Row(
            children: <Widget>[
              for (int i = 0; i < items.length; i++)
                Expanded(
                  child: InkResponse(
                    onTap: () => onSelect(i),
                    radius: 46,
                    child: Center(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 3,
                        ),
                        decoration: i == index
                            ? BoxDecoration(
                                color: Bc.blueWash,
                                borderRadius: BorderRadius.circular(999),
                              )
                            : null,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            BcIcon(
                              name: items[i].$2,
                              size: 18,
                              color: i == index ? Bc.blueSoft : Bc.muted,
                              stroke: 1.5,
                            ),
                            const SizedBox(height: 2),
                            Text(
                              items[i].$1,
                              style: TextStyle(
                                fontSize: 10,
                                height: 1.2,
                                fontWeight: FontWeight.w600,
                                color: i == index ? Bc.blueSoft : Bc.muted,
                              ),
                            ),
                          ],
                        ),
                      ),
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

/// Le bouton principal : plein bleu, texte blanc 14 en 600.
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
          backgroundColor: enabled ? Bc.blue : Bc.blue.withValues(alpha: 0.35),
          foregroundColor: Colors.white,
          disabledBackgroundColor: Bc.blue.withValues(alpha: 0.35),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(Bc.radiusField),
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            if (busy)
              const SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Colors.white,
                ),
              )
            else if (icon != null)
              BcIcon(name: icon!, size: 18, color: Colors.white),
            if (busy || icon != null) const SizedBox(width: 8),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: Colors.white,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Bouton secondaire : blanc, bordure fine, coins 10.
class BcGhost extends StatelessWidget {
  const BcGhost({
    required this.label,
    super.key,
    this.onPressed,
    this.icon,
    this.danger = false,
    this.expand = false,
    this.fill = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final BcIconName? icon;
  final bool danger;
  final bool expand;

  /// Remplit la largeur disponible.
  final bool fill;

  @override
  Widget build(BuildContext context) {
    final Color tone = danger ? Bc.red : Bc.blueSoft;
    return TextButton(
      onPressed: onPressed,
      style: TextButton.styleFrom(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        minimumSize: expand || fill
            ? const Size(double.infinity, 48)
            : const Size(48, 48),
        backgroundColor: Bc.surface,
        foregroundColor: tone,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Bc.radiusField),
          side: BorderSide(
            color: danger ? Bc.red.withValues(alpha: 0.4) : Bc.line,
          ),
        ),
        textStyle: const TextStyle(
          fontFamily: 'Inter',
          fontSize: 13.5,
          fontWeight: FontWeight.w600,
        ),
      ),
      child: Row(
        mainAxisSize: expand || fill ? MainAxisSize.max : MainAxisSize.min,
        mainAxisAlignment: expand || fill
            ? MainAxisAlignment.center
            : MainAxisAlignment.start,
        children: <Widget>[
          if (icon != null) ...<Widget>[
            BcIcon(name: icon!, size: 17, color: tone),
            const SizedBox(width: 7),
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
      ),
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

/// Petit titre de section : 11, 600, petites capitales, #64748B.
class BcSectionTitle extends StatelessWidget {
  const BcSectionTitle(this.label, {super.key, this.trailing, this.icon});

  final String label;
  final Widget? trailing;
  final BcIconName? icon;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: <Widget>[
        if (icon != null) ...<Widget>[
          BcIcon(name: icon!, size: 14, color: Bc.muted),
          const SizedBox(width: 6),
        ],
        Expanded(
          child: Text(
            label.toUpperCase(),
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              letterSpacing: 0.88,
              color: Bc.muted,
            ),
          ),
        ),
        if (trailing != null) trailing!,
      ],
    );
  }
}

/// Bloc de la maison : fond blanc, coins 12, bordure fine.
class BcCard extends StatelessWidget {
  const BcCard({
    required this.child,
    super.key,
    this.padding = const EdgeInsets.all(14),
    this.flat = false,
  });

  final Widget child;
  final EdgeInsets padding;

  /// Sans bordure : posé dans une liste, la bordure est celle du bloc.
  final bool flat;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Bc.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(Bc.radiusCard),
        side: flat ? BorderSide.none : BorderSide(color: Bc.line),
      ),
      clipBehavior: Clip.antiAlias,
      child: Padding(padding: padding, child: child),
    );
  }
}

/// Un bloc de lignes collées : un seul cadre blanc, un trait entre les lignes.
class BcListBlock extends StatelessWidget {
  const BcListBlock({required this.children, super.key, this.border = true});

  final List<Widget> children;
  final bool border;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Bc.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(Bc.radiusCard),
        side: border ? BorderSide(color: Bc.line) : BorderSide.none,
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: <Widget>[
          for (int i = 0; i < children.length; i++) ...<Widget>[
            if (i > 0) Container(height: 1, color: Bc.line),
            children[i],
          ],
        ],
      ),
    );
  }
}

/// Ligne de liste : avatar 40, nom 14 en 600, aperçu 12 gris.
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
    this.selected = false,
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
  final bool selected;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? Bc.blueWash : Bc.surface,
      child: InkWell(
        onTap: onTap,
        onLongPress: onLongPress,
        child: SizedBox(
          height: height,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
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
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          color: tint ?? Bc.white,
                        ),
                      ),
                      if (subtitle != null) ...<Widget>[
                        const SizedBox(height: 2),
                        Text(
                          subtitle!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 13, color: Bc.muted),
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
      ),
    );
  }
}

enum BcIconName {
  bluetooth,
  menu,
  chevronRight,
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
  logout,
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
        BcIconName.menu: HugeIcons.strokeRoundedMenu01,
        BcIconName.chevronRight: HugeIcons.strokeRoundedChevronRight,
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
        BcIconName.logout: HugeIcons.strokeRoundedLogout01,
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
