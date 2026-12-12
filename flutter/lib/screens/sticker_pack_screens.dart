import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../data/stickers.dart';
import '../state/app_state.dart';
import '../theme/bc_theme.dart';
import '../theme/bc_widgets.dart';

/// Écran 1 : choisir les photos et la couverture.
class StickerPackGalleryScreen extends StatefulWidget {
  const StickerPackGalleryScreen({required this.state, super.key});

  final AppState state;

  @override
  State<StickerPackGalleryScreen> createState() =>
      _StickerPackGalleryScreenState();
}

class _StickerPackGalleryScreenState extends State<StickerPackGalleryScreen> {
  final List<Uint8List> _images = <Uint8List>[];
  int _cover = 0;

  Future<void> _pick() async {
    try {
      final List<XFile> files = await ImagePicker().pickMultiImage(
        imageQuality: 90,
        limit: 30,
      );
      if (files.isEmpty) return;
      final List<Uint8List> added = <Uint8List>[];
      for (final XFile file in files) {
        added.add(await file.readAsBytes());
      }
      setState(() {
        for (final Uint8List bytes in added) {
          if (_images.length >= 30) break;
          _images.add(bytes);
        }
      });
    } on Object {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(
          const SnackBar(content: Text('Les photos n\'ont pas pu être lues.')),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final bool ready = _images.length >= 3 && _images.length <= 30;
    return Scaffold(
      body: GridBackground(
        child: SafeArea(
          child: Column(
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 6, 16, 4),
                child: Row(
                  children: <Widget>[
                    IconButton(
                      onPressed: () => Navigator.of(context).pop(),
                      tooltip: 'Retour',
                      icon: BcIcon(name: BcIconName.back, color: Bc.muted),
                    ),
                    const Expanded(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: BcTitle('Créer un paquet', size: 22),
                      ),
                    ),
                    const BcPastille(),
                  ],
                ),
              ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(18, 8, 18, 20),
                  children: <Widget>[
                    Text(
                      'Choisis de 3 à 30 photos. Touche une photo pour en faire '
                      'la couverture du paquet.',
                      style: TextStyle(fontSize: 12.5, color: Bc.muted, height: 1.5),
                    ),
                    const SizedBox(height: 12),
                    BcGhost(
                      label: _images.isEmpty ? 'Choisir des photos' : 'Ajouter des photos',
                      icon: BcIconName.gallery,
                      expand: true,
                      onPressed: _pick,
                    ),
                    const SizedBox(height: 12),
                    if (_images.isNotEmpty)
                      GridView.builder(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        gridDelegate:
                            const SliverGridDelegateWithFixedCrossAxisCount(
                              crossAxisCount: 3,
                              mainAxisSpacing: 6,
                              crossAxisSpacing: 6,
                            ),
                        itemCount: _images.length,
                        itemBuilder: (BuildContext context, int index) {
                          final bool cover = index == _cover;
                          return GestureDetector(
                            onTap: () => setState(() => _cover = index),
                            onLongPress: () => setState(() => _images.removeAt(index)),
                            child: Stack(
                              fit: StackFit.expand,
                              children: <Widget>[
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(8),
                                  child: Image.memory(_images[index], fit: BoxFit.cover),
                                ),
                                if (cover)
                                  Container(
                                    decoration: BoxDecoration(
                                      borderRadius: BorderRadius.circular(8),
                                      border: Border.all(color: Bc.blue, width: 3),
                                    ),
                                    alignment: Alignment.bottomCenter,
                                    padding: const EdgeInsets.all(4),
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 6,
                                        vertical: 2,
                                      ),
                                      decoration: BoxDecoration(
                                        color: Bc.blue,
                                        borderRadius: BorderRadius.circular(999),
                                      ),
                                      child: const Text(
                                        'Couverture',
                                        style: TextStyle(
                                          fontSize: 9,
                                          color: Colors.white,
                                        ),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          );
                        },
                      ),
                    const SizedBox(height: 8),
                    Text(
                      '${_images.length} photo(s). Maintiens une photo pour la retirer.',
                      style: TextStyle(fontSize: 11.5, color: Bc.muted),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 4, 18, 16),
                child: BcBar(
                  label: 'Suivant',
                  icon: BcIconName.send,
                  onPressed: ready
                      ? () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (BuildContext context) => StickerPackNameScreen(
                              state: widget.state,
                              images: _images,
                              coverIndex: _cover,
                            ),
                          ),
                        )
                      : null,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Écran 2 : nommer et créer le paquet.
class StickerPackNameScreen extends StatefulWidget {
  const StickerPackNameScreen({
    required this.state,
    required this.images,
    required this.coverIndex,
    super.key,
  });

  final AppState state;
  final List<Uint8List> images;
  final int coverIndex;

  @override
  State<StickerPackNameScreen> createState() => _StickerPackNameScreenState();
}

class _StickerPackNameScreenState extends State<StickerPackNameScreen> {
  final TextEditingController _name = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _create() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.state.stickers.createPack(
        name: _name.text,
        images: widget.images,
        coverIndex: widget.coverIndex,
      );
      if (!mounted) return;
      Navigator.of(context).pop();
      Navigator.of(context).pop();
    } on StickerException catch (error) {
      setState(() {
        _busy = false;
        _error = error.message;
      });
    } on Object {
      setState(() {
        _busy = false;
        _error = 'Le paquet n\'a pas pu être créé.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: GridBackground(
        child: SafeArea(
          child: Column(
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 6, 16, 4),
                child: Row(
                  children: <Widget>[
                    IconButton(
                      onPressed: () => Navigator.of(context).pop(),
                      tooltip: 'Retour',
                      icon: BcIcon(name: BcIconName.back, color: Bc.muted),
                    ),
                    const Expanded(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: BcTitle('Nom du paquet', size: 22),
                      ),
                    ),
                    const BcPastille(),
                  ],
                ),
              ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(18, 8, 18, 20),
                  children: <Widget>[
                    if (_error != null) ...<Widget>[
                      Text(
                        _error!,
                        style: TextStyle(fontSize: 12.5, color: Bc.red),
                      ),
                      const SizedBox(height: 10),
                    ],
                    TextField(
                      controller: _name,
                      autofocus: true,
                      maxLength: 32,
                      style: const TextStyle(fontSize: 15),
                      decoration: const InputDecoration(
                        labelText: 'Nom du paquet',
                        hintText: 'Par exemple : mes expressions',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Les photos seront réduites à 512 × 512 et garderont leur transparence.',
                      style: TextStyle(fontSize: 11.5, color: Bc.muted, height: 1.45),
                    ),
                    const SizedBox(height: 14),
                    GridView.builder(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: 3,
                        mainAxisSpacing: 6,
                        crossAxisSpacing: 6,
                      ),
                      itemCount: widget.images.length,
                      itemBuilder: (BuildContext context, int index) => ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: Image.memory(widget.images[index], fit: BoxFit.cover),
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 4, 18, 16),
                child: BcBar(
                  label: _busy ? 'Création…' : 'Créer le paquet',
                  icon: BcIconName.check,
                  onPressed: _busy ? null : _create,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
