import 'dart:io';

import 'package:flutter/material.dart';

import '../data/stickers.dart';
import '../theme/bc_theme.dart';
import '../theme/bc_widgets.dart';

/// Clavier d'autocollants : paquets, récents, recherche en français.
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
  final TextEditingController _search = TextEditingController();
  String _packId = 'recents';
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
    _search.dispose();
    super.dispose();
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final bool searching = _search.text.trim().isNotEmpty;
    final List<StickerItem> items = searching
        ? widget.store.search(_search.text)
        : _packId == 'recents'
        ? widget.store.recentItems
        : widget.store.packById(_packId)?.items ?? <StickerItem>[];
    final String packName = _packId == 'recents'
        ? 'Récents'
        : (widget.store.packById(_packId)?.name ?? 'Paquet');
    final int packCount = _packId == 'recents'
        ? widget.store.recentItems.length
        : (widget.store.packById(_packId)?.items.length ?? 0);

    return Container(
      height: 320,
      decoration: BoxDecoration(
        color: Bc.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
        border: Border(top: BorderSide(color: Bc.line)),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          children: <Widget>[
            // Poignée
            Center(
              child: Container(
                margin: const EdgeInsets.only(top: 8, bottom: 4),
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: Bc.line,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            // En-tête du paquet
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          packName,
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            color: Bc.white,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '$packCount autocollants',
                          style: TextStyle(
                            fontSize: 12,
                            color: Bc.muted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Transform.rotate(
                    angle: 1.5708,
                    child: BcIcon(
                      name: BcIconName.chevronRight,
                      size: 18,
                      color: Bc.muted,
                    ),
                  ),
                ],
              ),
            ),
            // Onglets des paquets (pour changer de paquet)
            if (!searching)
              SizedBox(
                height: 30,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  children: <Widget>[
                    _tab('recents', 'Récents'),
                    for (final StickerPack pack in widget.store.orderedPacks)
                      _tab(pack.id, pack.name),
                  ],
                ),
              ),
            const SizedBox(height: 6),
            Expanded(
              child: items.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(20),
                        child: Text(
                          searching
                              ? 'Aucun autocollant pour cette recherche.'
                              : 'Aucun autocollant ici. Crée un paquet avec tes photos.',
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 12, color: Bc.muted),
                        ),
                      ),
                    )
                  : GridView.builder(
                      padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
                      gridDelegate:
                          const SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: 3,
                            mainAxisSpacing: 8,
                            crossAxisSpacing: 8,
                            childAspectRatio: 1,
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
                          borderRadius: BorderRadius.circular(12),
                          child: Tooltip(
                            message: item.label,
                            child: Container(
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                color: selected
                                    ? Bc.blueWash
                                    : const Color(0xFFF1F4FA),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: selected ? Bc.blue : Bc.line,
                                  width: selected ? 1.5 : 1,
                                ),
                              ),
                              child: item.asset
                                  ? Image.asset(
                                      item.path,
                                      fit: BoxFit.contain,
                                    )
                                  : Image.file(
                                      File(item.path),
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
  Widget _tab(String id, String label) {
    final bool selected = _packId == id;
    return Padding(
      padding: const EdgeInsets.only(right: 6),
      child: InkWell(
        onTap: () => setState(() {
          _packId = id;
          _selectedIndex = -1;
        }),
        borderRadius: BorderRadius.circular(999),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            color: selected ? Bc.blueWash : Colors.transparent,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: selected ? Bc.blue : Bc.line),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: selected ? Bc.blue : Bc.muted,
            ),
          ),
        ),
      ),
    );
  }
}
