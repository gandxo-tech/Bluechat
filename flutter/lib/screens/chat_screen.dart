import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../data/attachments.dart';
import '../data/models.dart';
import '../nearby/mesh.dart';
import '../state/app_state.dart';
import '../theme/bc_theme.dart';
import '../theme/bc_widgets.dart';
import '../widgets/message_bubble.dart';
import '../widgets/send_sheets.dart';
import 'contacts_screen.dart';
import 'rooms_screen.dart';
import 'settings_screen.dart';

class ChatScreen extends StatefulWidget {
  const ChatScreen({required this.state, super.key});

  final AppState state;

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final TextEditingController _field = TextEditingController();
  final ScrollController _scroll = ScrollController();
  bool _canSend = false;
  bool _markingRead = false;
  ChatMessage? _replyingTo;

  AppState get _state => widget.state;
  MeshController get _mesh => _state.mesh;

  List<ChatMessage> get _messages =>
      _state.messages.where((ChatMessage item) => item.roomId == null).toList();

  @override
  void initState() {
    super.initState();
    _state.addListener(_onState);
    _mesh.addListener(_onState);
    _field.addListener(() {
      final bool next = _field.text.trim().isNotEmpty;
      if (next != _canSend) setState(() => _canSend = next);
    });
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      _jumpToEnd();
      await _state.startNearby();
      await _state.markConversationRead();
      await _state.resumeTransfers();
    });
  }

  @override
  void dispose() {
    _state.removeListener(_onState);
    _mesh.removeListener(_onState);
    _field.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _onState() {
    if (!mounted) return;
    setState(() {});
    final bool unread = _messages.any(
      (ChatMessage item) => !item.outgoing && item.state != MessageState.read,
    );
    if (unread && !_markingRead) {
      _markingRead = true;
      _state.markConversationRead().whenComplete(() => _markingRead = false);
    }
  }

  void _jumpToEnd() {
    if (!_scroll.hasClients) return;
    _scroll.jumpTo(_scroll.position.maxScrollExtent);
  }

  Future<void> _send() async {
    final String text = _field.text;
    if (text.trim().isEmpty) return;
    final String? replyId = _replyingTo?.id;
    _field.clear();
    setState(() {
      _canSend = false;
      _replyingTo = null;
    });
    await _state.sendText(text, replyToId: replyId);
    if (!mounted) return;
    await Future<void>.delayed(const Duration(milliseconds: 60));
    if (!mounted || !_scroll.hasClients) return;
    _scroll.animateTo(
      _scroll.position.maxScrollExtent,
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOut,
    );
  }

  void _openSettings() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (BuildContext context) => SettingsScreen(state: _state)),
    );
  }

  void _openContacts() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (BuildContext context) => ContactsScreen(state: _state)),
    );
  }

  void _openRooms() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (BuildContext context) => RoomsScreen(state: _state)),
    );
  }

  Future<void> _attachmentMenu() async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Bc.bg,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (BuildContext sheet) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 14, 18, 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                children: <Widget>[
                  const BcPastille(),
                  const SizedBox(width: 8),
                  const Text(
                    'ENVOYER',
                    style: TextStyle(
                      fontSize: 10.5,
                      letterSpacing: 1.8,
                      fontWeight: FontWeight.w700,
                      color: Bc.muted,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              _Option(
                icon: BcIconName.gallery,
                label: 'Photo de la galerie',
                onTap: () {
                  Navigator.of(sheet).pop();
                  _pickPhoto(ImageSource.gallery);
                },
              ),
              _Option(
                icon: BcIconName.camera,
                label: 'Photo de l\'appareil',
                onTap: () {
                  Navigator.of(sheet).pop();
                  _pickPhoto(ImageSource.camera);
                },
              ),
              _Option(
                icon: BcIconName.file,
                label: 'Fichier',
                onTap: () {
                  Navigator.of(sheet).pop();
                  _pickFile();
                },
              ),
              _Option(
                icon: BcIconName.mic,
                label: 'Note vocale',
                onTap: () {
                  Navigator.of(sheet).pop();
                  showVoiceRecorder(context, _state);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _tooLarge() {
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(
        const SnackBar(content: Text('Trop lourd pour le Bluetooth. Limite : 4 Mo.')),
      );
  }

  Future<void> _pickPhoto(ImageSource source) async {
    try {
      final PickedAttachment? picked = await pickPhotoAttachment(_state, source);
      if (picked == null || !mounted) return;
      await showAttachmentPreview(context, _state, picked);
    } on AttachmentTooLarge {
      _tooLarge();
    } on Object {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(const SnackBar(content: Text('Photo impossible à lire.')));
    }
  }

  Future<void> _pickFile() async {
    try {
      final PickedAttachment? picked = await pickFileAttachment(_state);
      if (picked == null || !mounted) return;
      await showAttachmentPreview(context, _state, picked);
    } on AttachmentTooLarge {
      _tooLarge();
    } on Object {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(const SnackBar(content: Text('Fichier impossible à lire.')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final List<ChatMessage> messages = _messages;
    final Profile? profile = _state.profile;

    return Scaffold(
      resizeToAvoidBottomInset: true,
      body: GridBackground(
        child: SafeArea(
          bottom: false,
          child: Column(
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 14, 6, 8),
                child: Row(
                  children: <Widget>[
                    const BcPastille(),
                    const SizedBox(width: 10),
                    const Flexible(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: BcTitle('Bluechat', size: 24),
                      ),
                    ),
                    const Spacer(),
                    IconButton(
                      onPressed: _openRooms,
                      tooltip: 'Salons',
                      icon: const BcIcon(name: BcIconName.users, color: Bc.muted),
                    ),
                    IconButton(
                      onPressed: _openContacts,
                      tooltip: 'Contacts',
                      icon: const BcIcon(name: BcIconName.bluetooth, color: Bc.muted),
                    ),
                    IconButton(
                      onPressed: _openSettings,
                      tooltip: 'Réglages',
                      icon: const BcIcon(name: BcIconName.gear, color: Bc.muted),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
                child: _WaitingBanner(
                  pseudo: profile?.pseudo ?? '',
                  mesh: _mesh,
                  onSearch: _openContacts,
                  onRooms: _openRooms,
                ),
              ),
              Expanded(
                child: messages.isEmpty
                    ? const _EmptyThread()
                    : ListView.builder(
                        controller: _scroll,
                        padding: const EdgeInsets.fromLTRB(20, 6, 20, 16),
                        itemCount: messages.length,
                        itemBuilder: (BuildContext context, int index) {
                          final ChatMessage message = messages[index];
                          return MessageBubble(
                            message: message,
                            onReply: () => setState(() => _replyingTo = message),
                            onCopy: () async {
                              await Clipboard.setData(ClipboardData(text: message.text));
                              if (!mounted) return;
                              ScaffoldMessenger.of(context)
                                ..clearSnackBars()
                                ..showSnackBar(const SnackBar(content: Text('Texte copié.')));
                            },
                            onDelete: () => _state.deleteForMe(message.id),
                            onDeleteForAll: () => _state.deleteForAll(message.id),
                          );
                        },
                      ),
              ),
              if (_replyingTo != null) _ReplyBar(message: _replyingTo!, onClose: () => setState(() => _replyingTo = null)),
              _Composer(
                field: _field,
                canSend: _canSend,
                onSend: _send,
                onAttach: _attachmentMenu,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Option extends StatelessWidget {
  const _Option({required this.icon, required this.label, required this.onTap});

  final BcIconName icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return TextButton(
      onPressed: onTap,
      style: TextButton.styleFrom(
        padding: const EdgeInsets.symmetric(vertical: 13, horizontal: 4),
        alignment: Alignment.centerLeft,
      ),
      child: Row(
        children: <Widget>[
          BcIcon(name: icon, size: 20, color: Bc.white),
          const SizedBox(width: 12),
          Text(label, style: const TextStyle(fontSize: 14)),
        ],
      ),
    );
  }
}

class _ReplyBar extends StatelessWidget {
  const _ReplyBar({required this.message, required this.onClose});

  final ChatMessage message;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final String preview = message.text.isEmpty ? 'Pièce jointe' : message.text;
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
      decoration: BoxDecoration(
        color: Bc.surface,
        borderRadius: BorderRadius.circular(10),
        border: Border(left: BorderSide(color: Bc.blueSoft, width: 2)),
      ),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  message.outgoing ? 'Réponse à ton message' : 'Réponse à ${message.contactId == null ? 'ce message' : 'ce message'}',
                  style: const TextStyle(fontSize: 10, color: Bc.blueSoft),
                ),
                Text(
                  preview,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12, color: Bc.muted),
                ),
              ],
            ),
          ),
          IconButton(
            onPressed: onClose,
            icon: const BcIcon(name: BcIconName.close, size: 16, color: Bc.muted),
          ),
        ],
      ),
    );
  }
}

class _WaitingBanner extends StatelessWidget {
  const _WaitingBanner({
    required this.pseudo,
    required this.mesh,
    required this.onSearch,
    required this.onRooms,
  });

  final String pseudo;
  final MeshController mesh;
  final VoidCallback onSearch;
  final VoidCallback onRooms;

  String get _name {
    for (final MeshEndpoint endpoint in mesh.connectedEndpoints) {
      final String name = endpoint.contactName ?? endpoint.name;
      if (name.isNotEmpty) return name;
    }
    return 'un contact';
  }

  String get _text {
    if (mesh.anyConnected) {
      return 'Chiffré de bout en bout avec $_name. Tout part dès que l\'écran est ouvert.';
    }
    return pseudo.isEmpty
        ? 'Les messages restent sur ce téléphone, chiffrés. Ils partiront quand un contact sera à portée.'
        : '$pseudo, les messages restent sur ce téléphone, chiffrés. Ils partiront dès qu\'un contact sera à portée.';
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 13),
      decoration: BoxDecoration(
        color: Bc.surface,
        borderRadius: BorderRadius.circular(Bc.radius),
        border: Border.all(color: Bc.line),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Container(
            width: 34,
            height: 34,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: Bc.blue.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(9),
            ),
            child: const BcIcon(
              name: BcIconName.bluetooth,
              size: 18,
              color: Bc.blueSoft,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    const BcPastille(size: 6),
                    const SizedBox(width: 7),
                    Expanded(
                      child: Text(
                        mesh.anyConnected ? 'CONTACT CONNECTÉ' : 'EN ATTENTE D\'UN CONTACT',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 1.2,
                          color: Bc.white.withValues(alpha: 0.9),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  mesh.notice ?? _text,
                  style: TextStyle(
                    fontSize: 12.5,
                    height: 1.5,
                    color: mesh.lastError == null ? Bc.muted : Bc.red,
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: BcGhost(
                        label: mesh.anyConnected ? 'Voir le contact' : 'Chercher un contact',
                        icon: BcIconName.bluetooth,
                        expand: true,
                        onPressed: onSearch,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: BcGhost(
                        label: 'Salons',
                        icon: BcIconName.users,
                        expand: true,
                        onPressed: onRooms,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _EmptyThread extends StatelessWidget {
  const _EmptyThread();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(28, 0, 28, 20),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: <Widget>[
          SizedBox(
            height: 150,
            width: 150,
            child: CustomPaint(painter: _EmptyPainter()),
          ),
          const SizedBox(height: 18),
          const Text(
            'Aucun message',
            style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          const Text(
            'Écris le premier, ou envoie une photo, un fichier ou une note vocale. Rien ne part sans contact.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12.5, color: Bc.muted, height: 1.6),
          ),
        ],
      ),
    );
  }
}

class _EmptyPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final Offset c = Offset(size.width / 2, size.height / 2);
    final Paint faint = Paint()
      ..color = Bc.white.withValues(alpha: 0.16)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;
    final Paint line = Paint()
      ..color = Bc.white.withValues(alpha: 0.5)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    for (int ring = 1; ring <= 3; ring++) {
      canvas.drawCircle(c, 26.0 * ring + 8, faint);
    }
    canvas.drawLine(Offset(c.dx, c.dy - 24), Offset(c.dx, c.dy + 24), line);
    final Path path = Path()
      ..moveTo(c.dx, c.dy - 24)
      ..lineTo(c.dx + 18, c.dy - 8)
      ..lineTo(c.dx - 18, c.dy + 6)
      ..moveTo(c.dx, c.dy + 24)
      ..lineTo(c.dx + 18, c.dy + 6)
      ..lineTo(c.dx - 18, c.dy - 8);
    canvas.drawPath(path, line);
    canvas.drawCircle(Offset(c.dx + 44, c.dy - 46), 4, Paint()..color = Bc.red);
    final double top = math.max(0, c.dy - 86);
    canvas.drawLine(Offset(0, top), Offset(size.width, top), faint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _Composer extends StatelessWidget {
  const _Composer({
    required this.field,
    required this.canSend,
    required this.onSend,
    required this.onAttach,
  });

  final TextEditingController field;
  final bool canSend;
  final VoidCallback onSend;
  final VoidCallback onAttach;

  @override
  Widget build(BuildContext context) {
    final double bottom = MediaQuery.of(context).viewInsets.bottom;
    return Container(
      padding: EdgeInsets.fromLTRB(12, 10, 12, bottom > 0 ? 10 : 14),
      decoration: const BoxDecoration(
        color: Bc.bg,
        border: Border(top: BorderSide(color: Bc.line)),
      ),
      child: SafeArea(
        top: false,
        child: Row(
          children: <Widget>[
            IconButton(
              onPressed: onAttach,
              tooltip: 'Envoyer une pièce jointe',
              icon: const BcIcon(name: BcIconName.plus, color: Bc.muted),
            ),
            Expanded(
              child: TextField(
                controller: field,
                minLines: 1,
                maxLines: 4,
                textInputAction: TextInputAction.send,
                onSubmitted: (_) => onSend(),
                style: const TextStyle(fontSize: 14.5),
                decoration: InputDecoration(
                  hintText: 'Écris un message',
                  contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(999),
                    borderSide: const BorderSide(color: Bc.line),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(999),
                    borderSide: const BorderSide(color: Bc.line),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(999),
                    borderSide: const BorderSide(color: Bc.blueSoft),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            SizedBox(
              width: 48,
              height: 48,
              child: TextButton(
                onPressed: canSend ? onSend : null,
                style: TextButton.styleFrom(
                  padding: EdgeInsets.zero,
                  backgroundColor: canSend ? Bc.white : Bc.white.withValues(alpha: 0.22),
                  shape: const CircleBorder(),
                ),
                child: const BcIcon(name: BcIconName.send, size: 20, color: Bc.bg),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
