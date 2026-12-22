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
        fontWeight: FontWeight.w700,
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

/// Petit bouton carré de l'en-tête : fond blanc, trait fin, icône bleue.
/// La zone tactile reste de 48 × 48 autour du carré de 38.
class BcIconButton extends StatelessWidget {
  const BcIconButton({
    required this.icon,
    super.key,
    this.onTap,
    this.tooltip,
    this.semanticLabel,
    this.filled = false,
  });

  final BcIconName icon;
  final VoidCallback? onTap;
  final String? tooltip;
  final String? semanticLabel;

  /// Fond dégradé bleu, icône blanche (bouton actif).
  final bool filled;

  @override
  Widget build(BuildContext context) {
    final Widget square = Container(
      width: 38,
      height: 38,
      decoration: BoxDecoration(
        color: filled ? null : Bc.surface,
        gradient: filled ? Bc.accentGradient : null,
        borderRadius: BorderRadius.circular(12),
        border: filled ? null : Border.all(color: Bc.line),
      ),
      alignment: Alignment.center,
      child: BcIcon(
        name: icon,
        size: 19,
        color: filled ? Colors.white : Bc.blue,
      ),
    );
    final Widget target = InkResponse(
      onTap: onTap,
      radius: 24,
      child: SizedBox(
        width: 48,
        height: 48,
        child: Center(child: square),
      ),
    );
    final Widget labelled = semanticLabel == null
        ? target
        : Semantics(button: true, label: semanticLabel, child: target);
    return tooltip == null
        ? labelled
        : Tooltip(message: tooltip!, child: labelled);
  }
}

/// En-tête de la maison : bouton carré, titre 18 en 600, actions à droite.
/// [centered] pose le titre au centre, comme dans les maquettes.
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
    this.centered = false,
    this.titleSize = 18,
    this.bold = false,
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

  /// Titre centré, bouton retour à gauche, actions à droite.
  final bool centered;
  final double titleSize;
  final bool bold;

  Widget _title() {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: centered
          ? CrossAxisAlignment.center
          : CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          textAlign: centered ? TextAlign.center : TextAlign.start,
          style: Bc.base.copyWith(
            fontSize: titleSize,
            fontWeight: bold ? FontWeight.w700 : FontWeight.w600,
            color: Bc.white,
          ),
        ),
        if (subtitle != null) ...<Widget>[
          const SizedBox(height: 1),
          Text(
            subtitle!,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 12, color: Bc.muted),
          ),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final Widget? back = onBack == null
        ? null
        : BcIconButton(
            icon: BcIconName.chevronLeft,
            semanticLabel: 'Retour',
            tooltip: 'Retour',
            onTap: onBack,
          );
    final List<Widget> right = <Widget>[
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
    ];

    if (centered) {
      return Container(
        color: Colors.transparent,
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: compact ? 44 : 48),
          child: Stack(
            alignment: Alignment.center,
            children: <Widget>[
              if (back != null) Align(alignment: Alignment.centerLeft, child: back),
              Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: right.isEmpty ? 48 : 48,
                ),
                child: _title(),
              ),
              if (right.isNotEmpty)
                Align(
                  alignment: Alignment.centerRight,
                  child: Row(mainAxisSize: MainAxisSize.min, children: right),
                ),
            ],
          ),
        ),
      );
    }

    return Container(
      color: Colors.transparent,
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: compact ? 44 : 48),
        child: Row(
          children: <Widget>[
            if (back != null) ...<Widget>[
              back,
              const SizedBox(width: 4),
            ],
            if (avatar != null) ...<Widget>[
              avatar!,
              const SizedBox(width: 10),
            ],
            Expanded(child: _title()),
            for (final Widget item in right) item,
            if (onBack == null && actions.isEmpty && trailing == null)
              const SizedBox(width: 2),
          ],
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

/// Barre de navigation du bas : trois onglets, icône au-dessus du libellé.
class BcNavBar extends StatelessWidget {
  const BcNavBar({required this.index, required this.onSelect, super.key});

  final int index;
  final ValueChanged<int> onSelect;

  static const List<(String, BcIconName)> items = <(String, BcIconName)>[
    ('Discussions', BcIconName.chat),
    ('Contacts', BcIconName.person),
    ('Réglages', BcIconName.gear),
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
          height: 62,
          child: Row(
            children: <Widget>[
              for (int i = 0; i < items.length; i++)
                Expanded(
                  child: Semantics(
                    button: true,
                    selected: i == index,
                    label: items[i].$1,
                    child: InkResponse(
                      onTap: () => onSelect(i),
                      radius: 46,
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: <Widget>[
                          BcIcon(
                            name: items[i].$2,
                            size: 22,
                            color: i == index ? Bc.blue : Bc.section,
                            stroke: 1.9,
                          ),
                          const SizedBox(height: 4),
                          Text(
                            items[i].$1,
                            style: TextStyle(
                              fontSize: 10.5,
                              height: 1.1,
                              fontWeight: FontWeight.w600,
                              color: i == index ? Bc.blue : Bc.section,
                            ),
                          ),
                        ],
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

/// Le bouton principal : plein bleu en dégradé, texte blanc, coins 18.
class BcBar extends StatelessWidget {
  const BcBar({
    required this.label,
    super.key,
    this.onPressed,
    this.icon,
    this.busy = false,
    this.height = 52,
  });

  final String label;
  final VoidCallback? onPressed;
  final BcIconName? icon;
  final bool busy;
  final double height;

  @override
  Widget build(BuildContext context) {
    final bool enabled = onPressed != null && !busy;
    return Container(
      width: double.infinity,
      height: height,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(Bc.radiusCard),
        boxShadow: enabled
            ? <BoxShadow>[
                BoxShadow(
                  color: Bc.blue.withValues(alpha: 0.28),
                  blurRadius: 20,
                  offset: const Offset(0, 8),
                ),
              ]
            : null,
      ),
      child: TextButton(
        onPressed: enabled ? onPressed : null,
        style: TextButton.styleFrom(
          backgroundColor: Bc.blue,
          foregroundColor: Colors.white,
          disabledBackgroundColor: Bc.blue.withValues(alpha: 0.35),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(Bc.radiusCard),
          ),
          padding: EdgeInsets.zero,
        ),
        child: Ink(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(Bc.radiusCard),
            gradient: enabled ? Bc.accentGradient : null,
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
                    fontSize: 15.5,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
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

/// Bouton secondaire : blanc, bordure fine, coins 16.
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
            color: danger ? Bc.redLine : Bc.line,
          ),
        ),
        textStyle: const TextStyle(
          fontFamily: 'Inter',
          fontSize: 14.5,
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
                fontSize: 14.5,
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

/// Bouton rouge pâle des actions destructrices : « Bloquer cet appareil ».
class BcDangerButton extends StatelessWidget {
  const BcDangerButton({
    required this.label,
    super.key,
    this.icon = BcIconName.userX,
    this.onPressed,
  });

  final String label;
  final BcIconName icon;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      height: 50,
      child: TextButton(
        onPressed: onPressed,
        style: TextButton.styleFrom(
          backgroundColor: Bc.redWash,
          foregroundColor: Bc.red,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(color: Bc.redLine),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 14),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            BcIcon(name: icon, size: 18, color: Bc.red),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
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

/// Petit titre de section : 11, 700, capitales, #7B8AA3.
class BcSectionTitle extends StatelessWidget {
  const BcSectionTitle(this.label, {super.key, this.trailing, this.icon});

  final String label;
  final Widget? trailing;
  final BcIconName? icon;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Row(
        children: <Widget>[
          if (icon != null) ...<Widget>[
            BcIcon(name: icon!, size: 14, color: Bc.section),
            const SizedBox(width: 6),
          ],
          Expanded(
            child: Text(
              label.toUpperCase(),
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.99,
                color: Bc.section,
              ),
            ),
          ),
          if (trailing != null) trailing!,
        ],
      ),
    );
  }
}

/// Bloc de la maison : fond blanc, coins 18, bordure fine, ombre douce.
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
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(Bc.radiusCard),
        boxShadow: flat || Bc.isDark
            ? null
            : const <BoxShadow>[
                BoxShadow(
                  color: Color(0x0A0F1B33),
                  blurRadius: 2,
                  offset: Offset(0, 1),
                ),
              ],
      ),
      child: Material(
        color: Bc.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Bc.radiusCard),
          side: flat ? BorderSide.none : BorderSide(color: Bc.line),
        ),
        clipBehavior: Clip.antiAlias,
        child: Padding(padding: padding, child: child),
      ),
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
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(Bc.radiusCard),
        boxShadow: border && !Bc.isDark
            ? const <BoxShadow>[
                BoxShadow(
                  color: Color(0x0A0F1B33),
                  blurRadius: 2,
                  offset: Offset(0, 1),
                ),
              ]
            : null,
      ),
      child: Material(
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
      ),
    );
  }
}

/// Ligne de liste : avatar 40, nom 15 en 600, aperçu 13 gris.
class BcListRow extends StatelessWidget {
  const BcListRow({
    required this.title,
    super.key,
    this.subtitle,
    this.trailing,
    this.leading,
    this.onTap,
    this.onLongPress,
    this.height = 68,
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
            padding: EdgeInsets.fromLTRB(14 + indent, 0, 14, 0),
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

/// Ligne de fiche : icône dans un carré bleu pâle, libellé, valeur, chevron.
class BcInfoRow extends StatelessWidget {
  const BcInfoRow({
    required this.icon,
    required this.title,
    super.key,
    this.subtitle,
    this.value,
    this.trailing,
    this.chevron = false,
    this.onTap,
    this.iconSize = 30,
  });

  final BcIconName icon;
  final String title;
  final String? subtitle;
  final String? value;
  final Widget? trailing;
  final bool chevron;
  final VoidCallback? onTap;
  final double iconSize;

  @override
  Widget build(BuildContext context) {
    final Widget row = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
      child: Row(
        children: <Widget>[
          Container(
            width: iconSize,
            height: iconSize,
            decoration: BoxDecoration(
              color: Bc.blueWash,
              borderRadius: BorderRadius.circular(10),
            ),
            alignment: Alignment.center,
            child: BcIcon(name: icon, size: 17, color: Bc.blue),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                    color: Bc.white,
                  ),
                ),
                if (subtitle != null) ...<Widget>[
                  const SizedBox(height: 2),
                  Text(
                    subtitle!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11.5,
                      color: Bc.muted,
                      height: 1.35,
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (value != null) ...<Widget>[
            const SizedBox(width: 8),
            Text(
              value!,
              style: TextStyle(fontSize: 13, color: Bc.muted),
            ),
          ],
          if (trailing != null) ...<Widget>[
            const SizedBox(width: 8),
            trailing!,
          ],
          if (chevron) ...<Widget>[
            const SizedBox(width: 6),
            BcIcon(name: BcIconName.chevronRight, size: 18, color: Bc.faint),
          ],
        ],
      ),
    );
    if (onTap == null) return row;
    return InkWell(onTap: onTap, child: row);
  }
}

/// Quatre raccourcis en grille : Message, Fichier, Partager, Plus.
class BcActionTiles extends StatelessWidget {
  const BcActionTiles({required this.tiles, super.key});

  final List<BcActionTile> tiles;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: <Widget>[
        for (int i = 0; i < tiles.length; i++) ...<Widget>[
          if (i > 0) const SizedBox(width: 8),
          Expanded(child: _Tile(tile: tiles[i])),
        ],
      ],
    );
  }
}

class BcActionTile {
  const BcActionTile(this.icon, this.label, this.onTap);

  final BcIconName icon;
  final String label;
  final VoidCallback onTap;
}

class _Tile extends StatelessWidget {
  const _Tile({required this.tile});

  final BcActionTile tile;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Bc.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: Bc.line),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: tile.onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(4, 10, 4, 9),
          child: Column(
            children: <Widget>[
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: Bc.isDark
                        ? <Color>[Bc.blue.withValues(alpha: 0.3), Bc.blueWash]
                        : const <Color>[Color(0xFFE4EDFF), Color(0xFFD6E3FF)],
                  ),
                ),
                alignment: Alignment.center,
                child: BcIcon(name: tile.icon, size: 19, color: Bc.blue),
              ),
              const SizedBox(height: 6),
              Text(
                tile.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w600,
                  color: Bc.isDark ? Bc.muted : const Color(0xFF475569),
                ),
              ),
            ],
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
  chevronLeft,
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
    this.stroke = 1.7,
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
        BcIconName.chevronLeft: HugeIcons.strokeRoundedChevronLeft,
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
