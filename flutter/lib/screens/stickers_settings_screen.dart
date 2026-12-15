import 'dart:io';

import 'package:flutter/material.dart';

import '../data/models.dart';
import '../data/stickers.dart';
import '../state/app_state.dart';
import '../theme/bc_theme.dart';
import '../theme/bc_widgets.dart';
import 'sticker_pack_screens.dart';

/// Réglages → Autocollants : paquets, ordre, suppression, partage.
class StickersSettingsScreen extends StatefulWidget {
  const StickersSettingsScreen({required this.state, super.key});

  final AppState state;

  @override
  State<StickersSettingsScreen> createState() => _StickersSettingsScreenState();
}

class _StickersSettingsScreenState extends State<StickersSettingsScreen> {
  StickerStore get _store => widget.state.stickers;

  @override
  void initState() {
    super.initState();
    _store.addListener(_refresh);
    _store.load();
  }

  @override
  void dispose() {
    _store.removeListener(_refresh);
    super.dispose();
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  Future<void> _delete(StickerPack pack) async {
    final bool? ok = await showDialog<bool>(
      context: context,
      builder: (BuildContext context) => AlertDialog(
        title: Text('Supprimer « ${pack.name} » ?'),
        content: const Text(
          'Les autocollants de ce paquet seront retirés de ce téléphone.',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Annuler'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text('Supprimer', style: TextStyle(color: Bc.red)),
          ),
        ],
      ),
    );
    if (ok == true) await _store.deletePack(pack.id);
  }

  Future<void> _share(StickerPack pack) async {
    final List<NearbyContact> contacts = widget.state.contacts.values.toList();
    if (contacts.isEmpty) {
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(
          const SnackBar(
            content: Text('Ajoute un contact avant de partager un paquet.'),
          ),
        );
      return;
    }
    final NearbyContact? contact = await showDialog<NearbyContact>(
      context: context,
      builder: (BuildContext context) => SimpleDialog(
        title: Text('Envoyer « ${pack.name} » à…'),
        children: <Widget>[
          for (final NearbyContact item in contacts)
            SimpleDialogOption(
              onPressed: () => Navigator.of(context).pop(item),
              child: Text(widget.state.contactName(item.id) ?? item.name),
            ),
        ],
      ),
    );
    if (contact == null) return;
    try {
      final List<int> bytes = await _store.exportPack(pack.id);
      final String dir = await widget.state.store.attachmentsDir();
      final String safe = pack.name.replaceAll(RegExp(r'[^a-zA-Z0-9 _-]'), '').trim();
      final File file = File(
        '$dir/${safe.isEmpty ? 'paquet' : safe}.bluechatstickers',
      );
      await file.writeAsBytes(bytes, flush: true);
      await widget.state.sendAttachment(
        path: file.path,
        name: '${safe.isEmpty ? 'paquet' : safe}.bluechatstickers',
        size: bytes.length,
        kind: MessageKind.file,
        contactId: contact.id,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(
          SnackBar(content: Text('Paquet prêt pour ${widget.state.contactName(contact.id) ?? contact.name}.')),
        );
    } on Object {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(
          const SnackBar(content: Text('Le paquet n\'a pas pu être partagé.')),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final List<StickerPack> packs = _store.orderedPacks;
    return Scaffold(
      body: GridBackground(
        child: SafeArea(
          child: Column(
            children: <Widget>[
              BcHeader(
                title: 'Autocollants',
                subtitle:
                    '${packs.length} paquet${packs.length > 1 ? 's' : ''} · hors ligne',
                onBack: () => Navigator.of(context).pop(),
              ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(14, 14, 14, 24),
                  children: <Widget>[
                    Text(
                      'Les paquets apparaissent dans le clavier, à côté des émojis. '
                      'Maintiens une ligne pour changer l\'ordre.',
                      style: TextStyle(fontSize: 12.5, color: Bc.muted, height: 1.5),
                    ),
                    const SizedBox(height: 12),
                    BcBar(
                      label: 'Créer un paquet avec mes photos',
                      icon: BcIconName.gallery,
                      onPressed: () async {
                        await Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (BuildContext context) =>
                                StickerPackGalleryScreen(state: widget.state),
                          ),
                        );
                        if (mounted) setState(() {});
                      },
                    ),
                    const SizedBox(height: 14),
                    SizedBox(
                      height: 420,
                      child: ReorderableListView.builder(
                        buildDefaultDragHandles: true,
                        itemCount: packs.length,
                        onReorder: (int from, int to) {
                          if (to > from) to -= 1;
                          _store.movePack(from, to);
                        },
                        itemBuilder: (BuildContext context, int index) {
                          final StickerPack pack = packs[index];
                          return Padding(
                            key: ValueKey<String>(pack.id),
                            padding: const EdgeInsets.only(bottom: 8),
                            child: BcCard(
                              child: Row(
                                children: <Widget>[
                                  ClipRRect(
                                    borderRadius: BorderRadius.circular(8),
                                    child: SizedBox(
                                      width: 46,
                                      height: 46,
                                      child: pack.cover == null
                                          ? const SizedBox.shrink()
                                          : pack.cover!.asset
                                          ? Image.asset(
                                              pack.cover!.path,
                                              fit: BoxFit.contain,
                                              errorBuilder:
                                                  (
                                                    BuildContext context,
                                                    Object error,
                                                    StackTrace? stack,
                                                  ) => const SizedBox.shrink(),
                                            )
                                          : Image.file(
                                              File(pack.cover!.path),
                                              fit: BoxFit.contain,
                                            ),
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: <Widget>[
                                        Text(
                                          pack.name,
                                          style: const TextStyle(
                                            fontSize: 13.5,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                        Text(
                                          pack.builtIn
                                              ? '${pack.items.length} autocollants · livré avec l\'app'
                                              : '${pack.items.length} autocollants',
                                          style: TextStyle(
                                            fontSize: 11,
                                            color: Bc.muted,
                                          ),
                                        ),
                                        if (pack.author != null)
                                          Text(
                                            'par ${pack.author}',
                                            style: TextStyle(
                                              fontSize: 10.5,
                                              color: Bc.muted,
                                            ),
                                          ),
                                      ],
                                    ),
                                  ),
                                  IconButton(
                                    onPressed: () => _share(pack),
                                    tooltip: 'Partager en Bluetooth',
                                    icon: BcIcon(
                                      name: BcIconName.send,
                                      size: 18,
                                      color: Bc.muted,
                                    ),
                                  ),
                                  if (!pack.builtIn)
                                    IconButton(
                                      onPressed: () => _delete(pack),
                                      tooltip: 'Supprimer le paquet',
                                      icon: BcIcon(
                                        name: BcIconName.trash,
                                        size: 18,
                                        color: Bc.red,
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
