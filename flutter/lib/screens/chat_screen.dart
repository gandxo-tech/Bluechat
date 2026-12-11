import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../data/models.dart';
import '../nearby/mesh.dart';
import '../state/app_state.dart';
import '../theme/bc_theme.dart';
import '../theme/bc_widgets.dart';
import 'contacts_screen.dart';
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

  @override
  void initState() {
    super.initState();
    widget.state.addListener(_onState);
    widget.state.mesh.addListener(_onState);
    _field.addListener(() {
      final bool next = _field.text.trim().isNotEmpty;
      if (next != _canSend) setState(() => _canSend = next);
    });
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      _jumpToEnd();
      // La recherche démarre ici : c'est le moment où l'utilisateur en a besoin.
      await widget.state.startNearby();
      await widget.state.markConversationRead();
    });
  }

  @override
  void dispose() {
    widget.state.removeListener(_onState);
    widget.state.mesh.removeListener(_onState);
    _field.dispose();
    _scroll.dispose();
    super.dispose();
  }

  bool _markingRead = false;

  void _onState() {
    if (!mounted) return;
    setState(() {});
    final bool unread = widget.state.messages.any(
      (ChatMessage item) => !item.outgoing && item.state != MessageState.read,
    );
    if (unread && !_markingRead) {
      _markingRead = true;
      widget.state.markConversationRead().whenComplete(() => _markingRead = false);
    }
  }

  void _jumpToEnd() {
    if (!_scroll.hasClients) return;
    _scroll.jumpTo(_scroll.position.maxScrollExtent);
  }

  Future<void> _send() async {
    final String text = _field.text;
    if (text.trim().isEmpty) return;
    _field.clear();
    await widget.state.sendText(text);
    if (!mounted) return;
    setState(() => _canSend = false);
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
      MaterialPageRoute<void>(
        builder: (BuildContext context) => SettingsScreen(state: widget.state),
      ),
    );
  }

  void _openContacts() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (BuildContext context) => ContactsScreen(state: widget.state),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final List<ChatMessage> messages = widget.state.messages;
    final Profile? profile = widget.state.profile;

    return Scaffold(
      resizeToAvoidBottomInset: true,
      body: GridBackground(
        child: SafeArea(
          bottom: false,
          child: Column(
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 14, 12, 8),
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
                    Flexible(
                      child: BcPill(
                        label: widget.state.mesh.anyConnected
                            ? 'CONTACT CONNECTÉ'
                            : 'AUCUN CONTACT',
                        dot: true,
                        active: widget.state.mesh.anyConnected,
                      ),
                    ),
                    const SizedBox(width: 6),
                    IconButton(
                      onPressed: _openContacts,
                      tooltip: 'Contacts',
                      icon: const BcIcon(
                        name: BcIconName.bluetooth,
                        color: Bc.muted,
                      ),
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
                  mesh: widget.state.mesh,
                  onSearch: _openContacts,
                ),
              ),
              Expanded(
                child: messages.isEmpty
                    ? const _EmptyThread()
                    : ListView.builder(
                        controller: _scroll,
                        padding: const EdgeInsets.fromLTRB(20, 6, 20, 16),
                        itemCount: messages.length,
                        itemBuilder: (BuildContext context, int index) =>
                            _Bubble(message: messages[index]),
                      ),
              ),
              _Composer(
                field: _field,
                canSend: _canSend,
                onSend: _send,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _WaitingBanner extends StatelessWidget {
  const _WaitingBanner({
    required this.pseudo,
    required this.mesh,
    required this.onSearch,
  });

  final String pseudo;
  final MeshController mesh;
  final VoidCallback onSearch;

  String get _name {
    for (final MeshEndpoint endpoint in mesh.connectedEndpoints) {
      final String name = endpoint.contactName ?? endpoint.name;
      if (name.isNotEmpty) return name;
    }
    return 'un contact';
  }

  String get _text {
    if (mesh.anyConnected) {
      return 'Messages chiffrés de bout en bout avec $_name. Ils partent dès que l\'écran est ouvert.';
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
                        mesh.anyConnected
                            ? 'CONTACT CONNECTÉ'
                            : 'EN ATTENTE D\'UN CONTACT',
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
                BcGhost(
                  label: mesh.anyConnected ? 'Voir le contact' : 'Chercher un contact',
                  icon: BcIconName.bluetooth,
                  expand: true,
                  onPressed: onSearch,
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
            'Écris le premier. Il sera gardé ici, chiffré, jusqu\'à ce qu\'un contact passe à portée.',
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

    // Pastille rouge en repère.
    canvas.drawCircle(
      Offset(c.dx + 44, c.dy - 46),
      4,
      Paint()..color = Bc.red,
    );

    // Petit trait de grille pour rappeler le fond.
    final double top = math.max(0, c.dy - 86);
    canvas.drawLine(Offset(0, top), Offset(size.width, top), faint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _Bubble extends StatelessWidget {
  const _Bubble({required this.message});

  final ChatMessage message;

  String get _time {
    final String h = message.at.hour.toString().padLeft(2, '0');
    final String m = message.at.minute.toString().padLeft(2, '0');
    return '$h:$m';
  }

  @override
  Widget build(BuildContext context) {
    final bool out = message.outgoing;
    return Align(
      alignment: out ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.fromLTRB(13, 10, 13, 8),
        constraints: BoxConstraints(
          maxWidth: MediaQuery.of(context).size.width * 0.78,
        ),
        decoration: BoxDecoration(
          color: out ? Bc.white : Bc.surfaceSoft,
          borderRadius: BorderRadius.only(
            topLeft: const Radius.circular(13),
            topRight: const Radius.circular(13),
            bottomLeft: Radius.circular(out ? 13 : 4),
            bottomRight: Radius.circular(out ? 4 : 13),
          ),
          border: Border.all(color: out ? Bc.white : Bc.line),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(
              message.text,
              style: TextStyle(
                fontSize: 14.5,
                height: 1.45,
                color: out ? Bc.bg : Bc.white,
              ),
            ),
            const SizedBox(height: 5),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Text(
                  _time,
                  style: TextStyle(
                    fontSize: 10.5,
                    color: out ? Bc.bg.withValues(alpha: 0.5) : Bc.muted,
                  ),
                ),
                if (out) ...<Widget>[
                  const SizedBox(width: 8),
                  BcPastille(
                    size: 5,
                    color: message.state == MessageState.queued ? Bc.red : Bc.bg,
                  ),
                  const SizedBox(width: 5),
                  Flexible(
                    child: Text(
                      message.state.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 10.5,
                        color: Bc.bg.withValues(alpha: 0.55),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _Composer extends StatelessWidget {
  const _Composer({
    required this.field,
    required this.canSend,
    required this.onSend,
  });

  final TextEditingController field;
  final bool canSend;
  final VoidCallback onSend;

  @override
  Widget build(BuildContext context) {
    final double bottom = MediaQuery.of(context).viewInsets.bottom;
    return Container(
      padding: EdgeInsets.fromLTRB(16, 10, 16, bottom > 0 ? 10 : 14),
      decoration: const BoxDecoration(
        color: Bc.bg,
        border: Border(top: BorderSide(color: Bc.line)),
      ),
      child: SafeArea(
        top: false,
        child: Row(
          children: <Widget>[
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
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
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
            const SizedBox(width: 10),
            SizedBox(
              width: 48,
              height: 48,
              child: TextButton(
                onPressed: canSend ? onSend : null,
                style: TextButton.styleFrom(
                  padding: EdgeInsets.zero,
                  backgroundColor:
                      canSend ? Bc.white : Bc.white.withValues(alpha: 0.22),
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
