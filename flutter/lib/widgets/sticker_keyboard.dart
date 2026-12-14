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
    return Container(
      height: 292,
      decoration: BoxDecoration(
        color: Bc.bg,
        border: Border(top: BorderSide(color: Bc.line)),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 8, 4, 2),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: TextField(
                      controller: _search,
                      onChanged: (_) => setState(() {}),
                      style: TextStyle(fontSize: 12.5, color: Bc.white),
                      decoration: InputDecoration(
                        isDense: true,
                        hintText: 'Chercher un autocollant',
                        hintStyle: TextStyle(fontSize: 12.5, color: Bc.muted),
                        prefixIcon: BcIcon(
                          name: BcIconName.search,
                          size: 17,
                          color: Bc.muted,
                        ),
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 8,
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(18),
                          borderSide: BorderSide(color: Bc.line),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(18),
                          borderSide: BorderSide(color: Bc.line),
                        ),
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: widget.onClose,
                    tooltip: 'Fermer les autocollants',
                    icon: BcIcon(
                      name: BcIconName.close,
                      size: 18,
                      color: Bc.muted,
                    ),
                  ),
                ],
              ),
            ),
            if (!searching)
              SizedBox(
                height: 34,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  children: <Widget>[
                    _tab('recents', 'Récents'),
                    for (final StickerPack pack in widget.store.orderedPacks)
                      _tab(pack.id, pack.name),
                    if (widget.onCreatePack != null)
                      Padding(
                        padding: const EdgeInsets.only(left: 4),
                        child: InkWell(
                          onTap: widget.onCreatePack,
                          borderRadius: BorderRadius.circular(999),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 5,
                            ),
                            child: Row(
                              children: <Widget>[
                                BcIcon(
                                  name: BcIconName.plus,
                                  size: 15,
                                  color: Bc.blueSoft,
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  'Créer',
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: Bc.blueSoft,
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
                      padding: const EdgeInsets.fromLTRB(10, 6, 10, 8),
                      gridDelegate:
                          const SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: 4,
                            mainAxisSpacing: 6,
                            crossAxisSpacing: 6,
                          ),
                      itemCount: items.length,
                      itemBuilder: (BuildContext context, int index) {
                        final StickerItem item = items[index];
                        return InkWell(
                          onTap: () => widget.onPick(item),
                          borderRadius: BorderRadius.circular(10),
                          child: Tooltip(
                            message: item.label,
                            child: Container(
                              padding: const EdgeInsets.all(6),
                              decoration: BoxDecoration(
                                color: Bc.surfaceSoft,
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(color: Bc.line),
                              ),
                              child: item.asset
                                  ? Image.asset(
                                      item.path,
                                      fit: BoxFit.contain,
                                      // Un fichier livré qui manque ne casse rien.
                                      errorBuilder:
                                          (BuildContext context, Object error, StackTrace? stack) =>
                                              const SizedBox.shrink(),
                                    )
                                  : Image.file(
                                      File(item.path),
                                      fit: BoxFit.contain,
                                      errorBuilder:
                                          (BuildContext context, Object error, StackTrace? stack) =>
                                              const SizedBox.shrink(),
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
    final bool active = _packId == id;
    return Padding(
      padding: const EdgeInsets.only(right: 6),
      child: InkWell(
        onTap: () => setState(() => _packId = id),
        borderRadius: BorderRadius.circular(999),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            color: active ? Bc.blue.withValues(alpha: 0.2) : Bc.surfaceSoft,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: active ? Bc.blue : Bc.line),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 11,
              color: active ? Bc.blueSoft : Bc.muted,
              fontWeight: active ? FontWeight.w700 : FontWeight.w500,
            ),
          ),
        ),
      ),
    );
  }
}
