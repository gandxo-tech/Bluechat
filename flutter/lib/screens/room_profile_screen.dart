import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../data/models.dart';
import '../data/photo.dart';
import '../state/app_state.dart';
import '../theme/bc_theme.dart';
import '../theme/bc_widgets.dart';
import '../widgets/bc_avatar.dart';
import 'room_screen.dart';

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

  int get _memberCount => _room?.memberNames.length ?? _room?.members.length ?? 0;

  int get _mediaCount => _state.messages
      .where((ChatMessage m) =>
          m.roomId == widget.roomId &&
          (m.kind == MessageKind.photo || m.kind == MessageKind.sticker))
      .length;

  int get _fileCount => _state.messages
      .where((ChatMessage m) =>
          m.roomId == widget.roomId && m.kind == MessageKind.file)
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

  @override
  Widget build(BuildContext context) {
    final Room? room = _room;
    final String name = room?.name ?? 'Salon';
    final String? photo = room?.photoPath;
    return Scaffold(
      backgroundColor: Bc.bg,
      body: SafeArea(
        child: Column(
          children: <Widget>[
            _header(context),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
                child: Column(
                  children: <Widget>[
                    _avatarBlock(name, photo),
                    const SizedBox(height: 4),
                    GestureDetector(
                      onTap: _changePhoto,
                      child: Text(
                        'Changer la photo',
                        style: TextStyle(
                          fontSize: 13,
                          color: Bc.blue,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    _actionTiles(context),
                    const SizedBox(height: 6),
                    _descriptionCard(),
                    const SizedBox(height: 6),
                    _infoCard(),
                    const SizedBox(height: 6),
                    _leaveButton(),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _header(BuildContext context) {
    return Container(
      color: Bc.bg,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: SizedBox(
        height: 56,
        child: Stack(
          alignment: Alignment.center,
          children: <Widget>[
            Align(
              alignment: Alignment.centerLeft,
              child: Semantics(
                button: true,
                label: 'Retour',
                child: Tooltip(
                  message: 'Retour',
                  child: InkResponse(
                    onTap: () => Navigator.of(context).pop(),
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
            ),
            Text(
              'Salon',
              style: Bc.base.copyWith(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: Bc.white,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _avatarBlock(String name, String? photo) {
    return Column(
      children: <Widget>[
        Stack(
          alignment: Alignment.center,
          children: <Widget>[
            Container(
              width: 112,
              height: 112,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Bc.blue.withValues(alpha: 0.06),
                boxShadow: <BoxShadow>[
                  BoxShadow(
                    color: Bc.blue.withValues(alpha: 0.14),
                    blurRadius: 32,
                    spreadRadius: 0,
                  ),
                ],
              ),
            ),
            BcAvatar(
              pseudo: name.isEmpty ? '?' : name.substring(0, 1),
              photoPath: photo,
              size: 80,
            ),
          ],
        ),
        const SizedBox(height: 12),
        Text(
          name,
          style: Bc.base.copyWith(
            fontSize: 20,
            fontWeight: FontWeight.w700,
            color: Bc.white,
          ),
        ),
        const SizedBox(height: 4),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Container(
              width: 8,
              height: 8,
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                color: Color(0xFF35C37A),
              ),
            ),
            const SizedBox(width: 6),
            Text(
              '$_memberCount membres à portée',
              style: TextStyle(
                fontSize: 13,
                color: Bc.muted,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _actionTiles(BuildContext context) {
    return Row(
      children: <Widget>[
        _tile(BcIconName.chat, 'Message', () {
          Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (BuildContext c) => RoomScreen(state: _state, roomId: widget.roomId),
            ),
          );
        }),
        const SizedBox(width: 6),
        _tile(BcIconName.file, 'Fichier', () {}),
        const SizedBox(width: 6),
        _tile(BcIconName.users, 'Ajouter', () {}),
        const SizedBox(width: 6),
        _tile(BcIconName.more, 'Plus', () {}),
      ],
    );
  }

  Widget _tile(BcIconName icon, String label, VoidCallback onTap) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(
            color: Bc.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: Bc.line),
          ),
          child: Column(
            children: <Widget>[
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: Bc.blue.withValues(alpha: 0.10),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Center(
                  child: BcIcon(name: icon, size: 20, color: Bc.blue),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                label,
                style: TextStyle(
                  fontSize: 12,
                  color: Bc.muted,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _descriptionCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: Bc.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Bc.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            'Description',
            style: TextStyle(
              fontSize: 11,
              color: Bc.muted,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'On se retrouve au marché et on partage les photos de la sortie.',
            style: Bc.base.copyWith(
              fontSize: 14,
              color: Bc.white,
              height: 1.4,
            ),
          ),
        ],
      ),
    );
  }

  Widget _infoCard() {
    return Container(
      decoration: BoxDecoration(
        color: Bc.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Bc.line),
      ),
      child: Column(
        children: <Widget>[
          _infoRow(BcIconName.users, 'Membres', '$_memberCount'),
          Divider(height: 1, color: Bc.line),
          _infoRow(BcIconName.gallery, 'Médias partagés', '$_mediaCount'),
          Divider(height: 1, color: Bc.line),
          _infoRow(BcIconName.file, 'Fichiers partagés', '$_fileCount'),
        ],
      ),
    );
  }

  Widget _infoRow(BcIconName icon, String title, String count) {
    return Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          child: Row(
            children: <Widget>[
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: Bc.blue.withValues(alpha: 0.10),
                  borderRadius: BorderRadius.circular(16),
            ),
            child: Center(
              child: BcIcon(name: icon, size: 18, color: Bc.blue),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              title,
              style: Bc.base.copyWith(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: Bc.white,
              ),
            ),
          ),
          Text(
            count,
            style: TextStyle(
              fontSize: 13,
              color: Bc.muted,
            ),
          ),
          const SizedBox(width: 6),
          BcIcon(name: BcIconName.chevronRight, size: 16, color: Bc.muted),
        ],
      ),
    );
  }

  Widget _leaveButton() {
    return SizedBox(
      width: double.infinity,
      child: OutlinedButton(
        onPressed: _leave,
        style: OutlinedButton.styleFrom(
          backgroundColor: const Color(0xFFFFF0F0),
          side: const BorderSide(color: Color(0xFFFFD6D6)),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          padding: const EdgeInsets.symmetric(vertical: 14),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            BcIcon(name: BcIconName.logout, size: 18, color: const Color(0xFFE5484D)),
            const SizedBox(width: 8),
            const Text(
              'Quitter le salon',
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: Color(0xFFE5484D),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
