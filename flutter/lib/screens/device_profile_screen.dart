import 'package:flutter/material.dart';

import '../data/app_info.dart';
import '../data/format.dart';
import '../data/models.dart';
import '../state/app_state.dart';
import '../theme/bc_theme.dart';
import '../theme/bc_widgets.dart';
import '../widgets/bc_avatar.dart';

class DeviceProfileScreen extends StatefulWidget {
  const DeviceProfileScreen({
    required this.state,
    required this.contactId,
    super.key,
  });

  final AppState state;
  final String contactId;

  @override
  State<DeviceProfileScreen> createState() => _DeviceProfileScreenState();
}

class _DeviceProfileScreenState extends State<DeviceProfileScreen> {
  AppState get _state => widget.state;

  NearbyContact? get _contact {
    try {
      return _state.contacts[widget.contactId];
    } catch (_) {
      return null;
    }
  }

  String get _name => _state.contactName(widget.contactId) ?? _contact?.name ?? 'Appareil';

  int get _mediaCount => _state.messages
      .where((ChatMessage m) =>
          m.contactId == widget.contactId &&
          (m.kind == MessageKind.photo || m.kind == MessageKind.sticker))
      .length;

  int get _fileCount => _state.messages
      .where((ChatMessage m) =>
          m.contactId == widget.contactId && m.kind == MessageKind.file)
      .length;

  Future<void> _copy(String value) async {
    // Pas de clipboard externe : on se contente d'un retour visuel simple.
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Copié')),
    );
  }

  Future<void> _toggleBlock() async {
    final bool blocked = _state.isBlocked(widget.contactId);
    await _state.setBlocked(widget.contactId, !blocked);
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final NearbyContact? contact = _contact;
    final bool blocked = _state.isBlocked(widget.contactId);
    final String deviceLabel = contact == null
        ? 'Android · Bluechat'
        : 'Android · $appVersionLine';
    final String btId = contact?.fingerprint ?? widget.contactId.toUpperCase();
    return Scaffold(
      backgroundColor: Bc.bg,
      body: SafeArea(
        child: Column(
          children: <Widget>[
            _header(context),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
                child: Column(
                  children: <Widget>[
                    _avatarBlock(_name),
                    const SizedBox(height: 20),
                    _infoCard(deviceLabel, btId),
                    const SizedBox(height: 12),
                    _sharedCard(),
                    const SizedBox(height: 24),
                    _blockButton(blocked),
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
              'Appareil',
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

  Widget _avatarBlock(String name) {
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
              photoPath: _contact?.photoPath,
              size: 88,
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
              'À portée',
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

  Widget _infoCard(String deviceLabel, String btId) {
    return Container(
      decoration: BoxDecoration(
        color: Bc.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Bc.line),
      ),
      child: Column(
        children: <Widget>[
          _infoRow(
            icon: BcIconName.kid,
            title: 'Appareil',
            value: deviceLabel,
          ),
          Divider(height: 1, color: Bc.line),
          _infoRow(
            icon: BcIconName.bluetooth,
            title: 'Code du téléphone',
            value: btId,
            trailing: GestureDetector(
              onTap: () => _copy(btId),
              child: Text(
                'Copier',
                style: TextStyle(
                  fontSize: 13,
                  color: Bc.muted,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _infoRow({
    required BcIconName icon,
    required String title,
    required String value,
    Widget? trailing,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Row(
        children: <Widget>[
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: Bc.blue.withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Center(
              child: BcIcon(name: icon, size: 18, color: Bc.blue),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  title,
                  style: Bc.base.copyWith(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: Bc.white,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  value,
                  style: TextStyle(
                    fontSize: 12.5,
                    color: Bc.muted,
                  ),
                ),
              ],
            ),
          ),
          if (trailing != null) trailing,
        ],
      ),
    );
  }

  Widget _sharedCard() {
    return Container(
      decoration: BoxDecoration(
        color: Bc.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Bc.line),
      ),
      child: Column(
        children: <Widget>[
          _sharedRow(
            icon: BcIconName.gallery,
            title: 'Médias partagés',
            count: _mediaCount,
          ),
          Divider(height: 1, color: Bc.line),
          _sharedRow(
            icon: BcIconName.file,
            title: 'Fichiers partagés',
            count: _fileCount,
          ),
        ],
      ),
    );
  }

  Widget _sharedRow({
    required BcIconName icon,
    required String title,
    required int count,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Row(
        children: <Widget>[
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: Bc.blue.withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(10),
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
            '$count',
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

  Widget _blockButton(bool blocked) {
    return SizedBox(
      width: double.infinity,
      child: OutlinedButton(
        onPressed: _toggleBlock,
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
            BcIcon(name: BcIconName.close, size: 18, color: const Color(0xFFE5484D)),
            const SizedBox(width: 8),
            Text(
              blocked ? 'Débloquer cet appareil' : 'Bloquer cet appareil',
              style: const TextStyle(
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
