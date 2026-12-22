import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../data/models.dart';
import '../data/photo.dart';
import '../state/app_state.dart';
import '../theme/bc_theme.dart';
import '../theme/bc_widgets.dart';
import '../widgets/bc_avatar.dart';
import 'contacts_screen.dart';
import 'media_screen.dart';
import 'room_screen.dart';

/// Fiche salon : photo, nom, membres à portée, raccourcis, description.
class RoomProfileScreen extends StatefulWidget {
  const RoomProfileScreen({
    required this.state,
    required this.roomId,
    super.key,
  });

  final AppState state;
  final String roomId;

  @override
  State<RoomProfileScreen> createState() => _RoomProfileScreenState();
}

class _RoomProfileScreenState extends State<RoomProfileScreen> {
  AppState get _state => widget.state;
  Room? get _room => _state.roomById(widget.roomId);

  int get _memberCount =>
      _room?.memberNames.length ?? _room?.members.length ?? 0;

  int get _mediaCount => _state.messages
      .where(
        (ChatMessage m) =>
            m.roomId == widget.roomId &&
            (m.kind == MessageKind.photo || m.kind == MessageKind.sticker),
      )
      .length;

  int get _fileCount => _state.messages
      .where(
        (ChatMessage m) => m.roomId == widget.roomId && m.kind == MessageKind.file,
      )
      .length;

  Future<void> _changePhoto() async {
    final Room? r = _room;
    if (r != null && r.photoPath != null) {
      final String? choice = await showDialog<String>(
        context: context,
        builder: (BuildContext ctx) => AlertDialog(
          title: const Text('Photo du salon'),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.pop(ctx, 'change'),
              child: const Text('Changer'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(ctx, 'remove'),
              child: const Text('Retirer'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Annuler'),
            ),
          ],
        ),
      );
      if (choice == 'remove') {
        await _state.setRoomPhoto(widget.roomId, null);
        if (mounted) setState(() {});
        return;
      }
      if (choice != 'change') return;
    }
    try {
      final String? path = await pickAndKeepPhoto(_state, ImageSource.gallery);
      if (path != null) {
        await _state.setRoomPhoto(widget.roomId, path);
        if (mounted) setState(() {});
      }
    } on Object {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Photo impossible à lire.')),
        );
      }
    }
  }

  Future<void> _leave() async {
    await _state.leaveRoom(widget.roomId);
    if (mounted) Navigator.of(context).pop();
  }

  void _openRoom() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (BuildContext c) =>
            RoomScreen(state: _state, roomId: widget.roomId),
      ),
    );
  }

  void _openMedia() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (BuildContext c) =>
            MediaScreen(state: _state, roomId: widget.roomId),
      ),
    );
  }

  void _openMembers() {
    _openRoom();
  }

  @override
  Widget build(BuildContext context) {
    final Room? room = _room;
    final String name = room?.name ?? 'Salon';
    final String? photo = room?.photoPath;
    return Scaffold(
      body: GridBackground(
        child: SafeArea(
          child: Column(
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 6, 12, 4),
                child: SizedBox(
                  height: 48,
                  child: Stack(
                    alignment: Alignment.center,
                    children: <Widget>[
                      Align(
                        alignment: Alignment.centerLeft,
                        child: BcIconButton(
                          icon: BcIconName.chevronLeft,
                          semanticLabel: 'Retour',
                          tooltip: 'Retour',
                          onTap: () => Navigator.of(context).pop(),
                        ),
                      ),
                      Text(
                        'Salon',
                        style: Bc.base.copyWith(
                          fontSize: 18,
                          fontWeight: FontWeight.w600,
                          color: Bc.white,
                        ),
                      ),
                      const SizedBox(width: 48),
                    ],
                  ),
                ),
              ),
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(16, 2, 16, 16),
                  child: Column(
                    children: <Widget>[
                      _avatarBlock(name, photo),
                      const SizedBox(height: 10),
                      BcActionTiles(
                        tiles: <BcActionTile>[
                          BcActionTile(BcIconName.chat, 'Message', _openRoom),
                          BcActionTile(BcIconName.file, 'Fichier', _openMedia),
                          BcActionTile(
                            BcIconName.users,
                            'Ajouter',
                            () => Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (BuildContext c) =>
                                    ContactsScreen(state: _state),
                              ),
                            ),
                          ),
                          BcActionTile(
                            BcIconName.more,
                            'Plus',
                            _openMembers,
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      _descriptionCard(),
                      const SizedBox(height: 10),
                      _infoCard(),
                      const SizedBox(height: 20),
                      BcDangerButton(
                        label: 'Quitter le salon',
                        icon: BcIconName.logout,
                        onPressed: _leave,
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

  Widget _avatarBlock(String name, String? photo) {
    final bool hasPhoto = photo != null && photo.isNotEmpty;
    return Column(
      children: <Widget>[
        Container(
          width: 82,
          height: 82,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            boxShadow: <BoxShadow>[
              BoxShadow(
                color: Bc.blue.withValues(alpha: 0.28),
                blurRadius: 26,
                offset: const Offset(0, 10),
              ),
            ],
          ),
          clipBehavior: Clip.antiAlias,
          child: hasPhoto
              ? BcAvatar(pseudo: name, photoPath: photo, size: 82)
              : Container(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: Bc.accentGradient,
                  ),
                  alignment: Alignment.center,
                  child: BcIcon(
                    name: BcIconName.room,
                    size: 30,
                    color: Colors.white,
                  ),
                ),
        ),
        const SizedBox(height: 10),
        Text(
          name,
          textAlign: TextAlign.center,
          style: Bc.base.copyWith(
            fontSize: 21,
            fontWeight: FontWeight.w700,
            color: Bc.white,
          ),
        ),
        const SizedBox(height: 5),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Bc.green,
              ),
            ),
            const SizedBox(width: 6),
            Text(
              '$_memberCount membres à portée',
              style: TextStyle(
                fontSize: 13,
                color: Bc.isDark ? Bc.muted : const Color(0xFF475569),
              ),
            ),
          ],
        ),
        const SizedBox(height: 9),
        GestureDetector(
          onTap: _changePhoto,
          child: Text(
            'Changer la photo',
            style: TextStyle(
              fontSize: 12.5,
              color: Bc.blue,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }

  Widget _descriptionCard() {
    return BcCard(
      padding: const EdgeInsets.fromLTRB(14, 13, 14, 13),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            'Description',
            style: TextStyle(
              fontSize: 12,
              color: Bc.muted,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'On se retrouve au marché et on partage les photos de la sortie.',
            style: TextStyle(
              fontSize: 13.5,
              color: Bc.isDark ? Bc.white : const Color(0xFF1F2C46),
              height: 1.5,
            ),
          ),
        ],
      ),
    );
  }

  Widget _infoCard() {
    return BcListBlock(
      children: <Widget>[
        BcInfoRow(
          icon: BcIconName.person,
          title: 'Membres',
          value: '$_memberCount',
          chevron: true,
          onTap: _openMembers,
        ),
        BcInfoRow(
          icon: BcIconName.gallery,
          title: 'Médias partagés',
          value: '$_mediaCount',
          chevron: true,
          onTap: _openMedia,
        ),
        BcInfoRow(
          icon: BcIconName.file,
          title: 'Fichiers partagés',
          value: '$_fileCount',
          chevron: true,
          onTap: _openMedia,
        ),
      ],
    );
  }
}
