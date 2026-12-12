import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';

import 'bc_theme.dart';

/// Titre de la maison : blanc, ombre rouge, extrusion bleue.
class BcTitle extends StatelessWidget {
  const BcTitle(
    this.text, {
    super.key,
    this.size = 34,
    this.depth = 1,
    this.align = TextAlign.left,
  });

  final String text;
  final double size;

  /// 1 = ombre rouge + extrusion bleue. 0 = titre simple.
  final double depth;
  final TextAlign align;

  @override
  Widget build(BuildContext context) {
    final TextStyle style = Bc.base.copyWith(
      fontSize: size,
      fontWeight: FontWeight.w800,
      letterSpacing: -0.02 * size,
      height: 1.02,
    );
    if (depth <= 0) {
      return Text(text, style: style, textAlign: align);
    }
    final double unit = math.max(1.0, size * 0.055);
    return Stack(
      clipBehavior: Clip.none,
      children: <Widget>[
        Transform.translate(
          offset: Offset(unit * 1.6, unit * 1.6),
          child: Text(
            text,
            style: style.copyWith(color: Bc.blue.withValues(alpha: 0.9)),
            textAlign: align,
          ),
        ),
        Text(text, style: style, textAlign: align),
      ],
    );
  }
}

/// Pastille rouge de la maison.
class BcPastille extends StatelessWidget {
  const BcPastille({super.key, this.size = 8, this.color});

  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: color ?? Bc.blue,
        shape: BoxShape.circle,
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
      height: 52,
      child: TextButton(
        onPressed: enabled ? onPressed : null,
        style: TextButton.styleFrom(
          backgroundColor: enabled ? Bc.blue : Bc.blue.withValues(alpha: 0.45),
          foregroundColor: Bc.outgoingText,
          disabledBackgroundColor: Bc.blue.withValues(alpha: 0.35),
          shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.all(Radius.circular(10)),
          ),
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
                  color: Bc.outgoingText,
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
    final Color tone = danger ? Bc.red : Bc.white;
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
        backgroundColor: Bc.surfaceSoft,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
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
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: active ? Bc.blue.withValues(alpha: 0.14) : Colors.transparent,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: active ? Colors.transparent : Bc.line),
      ),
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
                letterSpacing: 0.5,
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

/// Carte sombre, bord fin.
class BcCard extends StatelessWidget {
  const BcCard({
    required this.child,
    super.key,
    this.padding = const EdgeInsets.all(14),
  });

  final Widget child;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: padding,
      decoration: BoxDecoration(
        color: Bc.surface,
        borderRadius: BorderRadius.circular(Bc.radius),
        border: Border.all(color: Bc.line),
      ),
      child: child,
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
