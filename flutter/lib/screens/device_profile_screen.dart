import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/app_info.dart';
import '../data/models.dart';
import '../state/app_state.dart';
import '../theme/bc_theme.dart';
import '../theme/bc_widgets.dart';
import '../widgets/bc_avatar.dart';
import 'chat_screen.dart';
import 'diagnostics_screen.dart';
import 'media_screen.dart';

/// Fiche appareil : avatar, raccourcis, infos, médias partagés, blocage.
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

  String get _name =>
      _state.contactName(widget.contactId) ?? _contact?.name ?? 'Appareil';

  int get _mediaCount => _state.messages
      .where(
        (ChatMessage m) =>
            m.contactId == widget.contactId &&
            (m.kind == MessageKind.photo || m.kind == MessageKind.sticker),
      )
      .length;

  int get _fileCount => _state.messages
      .where(
        (ChatMessage m) =>
            m.contactId == widget.contactId && m.kind == MessageKind.file,
      )
      .length;

  Future<void> _copy(String value) async {
    await Clipboard.setData(ClipboardData(text: value));
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(const SnackBar(content: Text('Code du téléphone copié')));
  }

  Future<void> _toggleBlock() async {
    final bool blocked = _state.isBlocked(widget.contactId);
    await _state.setBlocked(widget.contactId, !blocked);
    if (mounted) setState(() {});
  }

  void _openChat() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (BuildContext context) =>
            ChatScreen(state: _state, contactId: widget.contactId),
      ),
    );
  }

  void _openMedia() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (BuildContext context) =>
            MediaScreen(state: _state, contactId: widget.contactId),
      ),
    );
  }

  Future<void> _more() async {
    await showModalBottomSheet<void>(
      context: context,
      builder: (BuildContext sheet) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            const SizedBox(height: 10),
            BcInfoRow(
              icon: BcIconName.doc,
              title: 'Conditions d\'utilisation',
              onTap: () => Navigator.of(sheet).pop(),
            ),
            BcInfoRow(
              icon: BcIconName.gear,
              title: 'Diagnostic',
              onTap: () {
                Navigator.of(sheet).pop();
                Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (BuildContext context) =>
                        DiagnosticsScreen(state: _state),
                  ),
                );
              },
            ),
            const SizedBox(height: 10),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final NearbyContact? contact = _contact;
    final bool blocked = _state.isBlocked(widget.contactId);
    final String deviceLabel = contact == null
        ? 'Android · Bluechat'
        : 'Android · $appVersionLine';
    final String btId = contact?.fingerprint ?? widget.contactId.toUpperCase();
    final String letter = _name.isEmpty ? '?' : _name.substring(0, 1);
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
                        'Appareil',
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
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                  child: Column(
                    children: <Widget>[
                      const SizedBox(height: 6),
                      Container(
                        width: 92,
                        height: 92,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: const LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            stops: <double>[0, 0.65, 1],
                            colors: <Color>[
                              Color(0xFF4C87FF),
                              Color(0xFF1B4DE4),
                              Color(0xFF1238B0),
                            ],
                          ),
                          boxShadow: <BoxShadow>[
                            BoxShadow(
                              color: Bc.blue.withValues(alpha: 0.32),
                              blurRadius: 28,
                              offset: const Offset(0, 12),
                            ),
                          ],
                        ),
                        alignment: Alignment.center,
                        clipBehavior: Clip.antiAlias,
                        child: (contact?.photoPath != null &&
                                contact!.photoPath!.isNotEmpty)
                            ? BcAvatar(
                                pseudo: _name,
                                photoPath: contact.photoPath,
                                size: 92,
                              )
                            : Text(
                                letter.toUpperCase(),
                                style: const TextStyle(
                                  fontSize: 36,
                                  fontWeight: FontWeight.w700,
                                  color: Colors.white,
                                ),
                              ),
                      ),
                      const SizedBox(height: 14),
                      Text(
                        _name,
                        style: Bc.base.copyWith(
                          fontSize: 22,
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
                            'À portée',
                            style: TextStyle(
                              fontSize: 13,
                              color: Bc.isDark
                                  ? Bc.muted
                                  : const Color(0xFF475569),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      BcActionTiles(
                        tiles: <BcActionTile>[
                          BcActionTile(
                            BcIconName.chat,
                            'Message',
                            _openChat,
                          ),
                          BcActionTile(
                            BcIconName.file,
                            'Fichier',
                            _openMedia,
                          ),
                          BcActionTile(
                            BcIconName.send,
                            'Partager',
                            _openChat,
                          ),
                          BcActionTile(BcIconName.more, 'Plus', _more),
                        ],
                      ),
                      const SizedBox(height: 12),
                      BcListBlock(
                        children: <Widget>[
                          BcInfoRow(
                            icon: BcIconName.kid,
                            title: 'Appareil',
                            subtitle: deviceLabel,
                          ),
                          BcInfoRow(
                            icon: BcIconName.bluetooth,
                            title: 'Code du téléphone',
                            subtitle: btId,
                            trailing: TextButton(
                              onPressed: () => _copy(btId),
                              style: TextButton.styleFrom(
                                minimumSize: const Size(48, 40),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                ),
                              ),
                              child: Text(
                                'Copier',
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w500,
                                  color: Bc.muted,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      BcListBlock(
                        children: <Widget>[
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
                      ),
                      const SizedBox(height: 24),
                      BcDangerButton(
                        label: blocked
                            ? 'Débloquer cet appareil'
                            : 'Bloquer cet appareil',
                        icon: BcIconName.close,
                        onPressed: _toggleBlock,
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
}
