import 'dart:io';

import 'package:flutter/material.dart';

import '../data/stickers.dart';
import '../theme/bc_theme.dart';
import '../theme/bc_widgets.dart';

/// Clavier d'autocollants : paquet Renard Gandxo en premier, grille 3 colonnes.
///
/// Tout est local : images livrées avec l'app ou fichiers du téléphone.
class StickerKeyboard extends StatefulWidget {
  const StickerKeyboard({
    required this.store,
    required this.onPick,
    required this.onClose,
    this.onCreatePack,
    super.key,
  });

  final StickerStore store;
  final ValueChanged<StickerItem> onPick;
  final VoidCallback onClose;
  final VoidCallback? onCreatePack;

  @override
  State<StickerKeyboard> createState() => _StickerKeyboardState();
}

class _StickerKeyboardState extends State<StickerKeyboard> {
  String? _packId;
  int _selectedIndex = -1;

  @override
  void initState() {
    super.initState();
    widget.store.addListener(_refresh);
    widget.store.load();
  }

  @override
  void dispose() {
    widget.store.removeListener(_refresh);
    super.dispose();
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  String get _effectivePack {
    if (_packId != null) return _packId!;
    final List<StickerPack> packs = widget.store.orderedPacks;
    if (packs.isEmpty) return 'recents';
    return packs.first.id;
  }

  Future<void> _choosePack() async {
    await showModalBottomSheet<void>(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (BuildContext sheet) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            const SizedBox(height: 8),
            BcInfoRow(
              icon: BcIconName.clock,
              title: 'Récents',
              value: '${widget.store.recentItems.length}',
              onTap: () {
                Navigator.of(sheet).pop();
                setState(() {
                  _packId = 'recents';
                  _selectedIndex = -1;
                });
              },
            ),
            for (final StickerPack pack in widget.store.orderedPacks)
              BcInfoRow(
                icon: BcIconName.mix,
                title: pack.name,
                value: '${pack.items.length}',
                onTap: () {
                  Navigator.of(sheet).pop();
                  setState(() {
                    _packId = pack.id;
                    _selectedIndex = -1;
                  });
                },
              ),
            if (widget.onCreatePack != null)
              BcInfoRow(
                icon: BcIconName.plus,
                title: 'Créer un paquet',
                onTap: () {
                  Navigator.of(sheet).pop();
                  widget.onCreatePack!();
                },
              ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final String packId = _effectivePack;
    final List<StickerItem> items = packId == 'recents'
        ? widget.store.recentItems
        : widget.store.packById(packId)?.items ?? <StickerItem>[];
    final String packName = packId == 'recents'
        ? 'Récents'
        : (widget.store.packById(packId)?.name ?? 'Paquet');

    return Container(
      decoration: BoxDecoration(
        color: Bc.surface,
        border: Border(top: BorderSide(color: Bc.line)),
      ),
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 2),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            // En-tête du paquet : nom, nombre, chevron pour changer.
            InkWell(
              onTap: _choosePack,
              borderRadius: BorderRadius.circular(10),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(4, 2, 4, 8),
                child: Row(
                  children: <Widget>[
                    Text(
                      packName,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: Bc.isDark ? Bc.white : const Color(0xFF475569),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        '${items.length} autocollants',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w500,
                          color: Bc.section,
                        ),
                      ),
                    ),
                    Transform.rotate(
                      angle: 1.5708,
                      child: BcIcon(
                        name: BcIconName.chevronRight,
                        size: 16,
                        color: Bc.faint,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (items.isEmpty)
              SizedBox(
                height: 120,
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Text(
                      'Aucun autocollant ici. Crée un paquet avec tes photos.',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 12, color: Bc.muted),
                    ),
                  ),
                ),
              )
            else
              SizedBox(
                height: 84 * ((items.length / 3).ceil().clamp(1, 2)) + 8,
                child: GridView.builder(
                  padding: const EdgeInsets.only(bottom: 8),
                  gridDelegate:
                      const SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: 3,
                        mainAxisSpacing: 8,
                        crossAxisSpacing: 8,
                        mainAxisExtent: 84,
                      ),
                  itemCount: items.length,
                  itemBuilder: (BuildContext context, int index) {
                    final StickerItem item = items[index];
                    final bool selected = _selectedIndex == index;
                    return InkWell(
                      onTap: () {
                        setState(() => _selectedIndex = index);
                        widget.onPick(item);
                      },
                      borderRadius: BorderRadius.circular(14),
                      child: Tooltip(
                        message: item.label,
                        child: Container(
                          decoration: BoxDecoration(
                            color: selected
                                ? Bc.blueWash
                                : (Bc.isDark
                                      ? Bc.field
                                      : const Color(0xFFF5F8FF)),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: selected ? Bc.blue : Bc.line,
                              width: selected ? 1.5 : 1,
                            ),
                          ),
                          alignment: Alignment.center,
                          child: item.asset
                              ? Image.asset(
                                  item.path,
                                  width: 72,
                                  height: 72,
                                  fit: BoxFit.contain,
                                )
                              : Image.file(
                                  File(item.path),
                                  width: 72,
                                  height: 72,
                                  fit: BoxFit.contain,
                                ),
                        ),
                      ),
                    );
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }
}
