import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/format.dart';
import '../data/haptics.dart';
import '../data/photo.dart';
import 'package:image_picker/image_picker.dart';
import '../data/models.dart';
import '../state/app_state.dart';
import '../theme/bc_theme.dart';
import '../theme/bc_widgets.dart';
import '../widgets/bc_avatar.dart';
import '../widgets/message_bubble.dart';
import '../widgets/reply_bar.dart';
import '../widgets/pinned_sheet.dart';
import '../widgets/transfer_sheet.dart';
import 'search_screen.dart';

class RoomScreen extends StatefulWidget {
  const RoomScreen({
    required this.state,
    required this.roomId,
    this.focusMessageId,
    super.key,
  });

  final AppState state;
  final String roomId;
  final String? focusMessageId;

  @override
  State<RoomScreen> createState() => _RoomScreenState();
}

class _RoomScreenState extends State<RoomScreen> {
  final TextEditingController _field = TextEditingController();
  final FocusNode _composerFocus = FocusNode();
  final ScrollController _scroll = ScrollController();
  ChatMessage? _replyingTo;
  ChatMessage? _editing;
  bool _selectionMode = false;
  final Set<String> _selected = <String>{};
  final Map<String, GlobalKey> _keys = <String, GlobalKey>{};
  String? _highlight;
  bool _markingRead = false;

  AppState get _state => widget.state;
  Room? get _room => _state.roomById(widget.roomId);

  List<ChatMessage> get _messages =>
      _state.messages.where((ChatMessage item) => item.roomId == widget.roomId).toList();

  @override
  void initState() {
    super.initState();
    _state.addListener(_onState);
    _state.activeThread = AppState.conversationKey(roomId: widget.roomId);
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await _state.markConversationRead(roomId: widget.roomId);
      final String? focusId = widget.focusMessageId;
      if (focusId != null) {
        await _scrollToId(focusId);
      } else if (_scroll.hasClients) {
        _scroll.jumpTo(_scroll.position.maxScrollExtent);
      }
    });
  }

  @override
  void dispose() {
    _state.removeListener(_onState);
    if (_state.activeThread ==
        AppState.conversationKey(roomId: widget.roomId)) {
      _state.activeThread = null;
    }
    _field.dispose();
    _composerFocus.dispose();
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
      _state
          .markConversationRead(roomId: widget.roomId)
          .whenComplete(() => _markingRead = false);
    }
  }

  /// Demande une confirmation claire avant de retirer un membre.
  Future<void> _confirmRemove(
    Room room,
    String contactId,
    String name,
  ) async {
    final bool? ok = await showDialog<bool>(
      context: context,
      builder: (BuildContext context) => AlertDialog(
        title: Text('Retirer $name du salon ?'),
        content: Text(
          '$name ne recevra plus les messages de « ${room.name} » '
          'et ne pourra plus en envoyer.',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(
              'Annuler',
              style: TextStyle(fontSize: 13, color: Bc.muted),
            ),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Retirer', style: TextStyle(fontSize: 13)),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await _state.removeRoomMember(room.id, contactId);
    if (!mounted) return;
    setState(() {});
  }

  Future<void> _confirmDeleteForAll(ChatMessage message) async {
    final bool? ok = await showDialog<bool>(
      context: context,
      builder: (BuildContext context) => AlertDialog(
        title: const Text('Effacer pour tout le monde ?'),
        content: const Text(
          'Le message disparaîtra aussi sur les téléphones du salon. '
          'Cette action ne revient pas.',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Annuler'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Effacer'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await _state.deleteForAll(message.id);
  }

  Future<void> _send() async {
    final String text = _field.text.trim();
    if (text.isEmpty) return;
    if (_room?.status != RoomStatus.active) return;
    final ChatMessage? editing = _editing;
    if (editing != null) {
      _field.clear();
      setState(() => _editing = null);
      await _state.editMessage(editing.id, text);
      return;
    }
    final String? replyId = _replyingTo?.id;
    _field.clear();
    setState(() => _replyingTo = null);
    await _state.sendText(text, roomId: widget.roomId, replyToId: replyId);
    BcHaptics.sent();
    if (!mounted) return;
    await Future<void>.delayed(const Duration(milliseconds: 60));
    if (!mounted || !_scroll.hasClients) return;
    _scroll.animateTo(
      _scroll.position.maxScrollExtent,
      duration: const Duration(milliseconds: 160),
      curve: Curves.easeOut,
    );
  }

  void _toggleSelection(ChatMessage message) {
    setState(() {
      _selectionMode = true;
      if (!_selected.remove(message.id)) _selected.add(message.id);
      if (_selected.isEmpty) _selectionMode = false;
    });
  }

  Future<void> _forwardSelected() async {
    final List<ChatMessage> picked = _messages
        .where((ChatMessage item) => _selected.contains(item.id))
        .toList();
    if (picked.isEmpty) return;
    final List<String>? targets = await pickTransferTargets(context, _state);
    if (targets == null || targets.isEmpty || !mounted) return;
    final List<String> names = await _state.transferMessages(
      picked.map((ChatMessage item) => item.id).toList(),
      targets,
    );
    if (!mounted) return;
    setState(() {
      _selected.clear();
      _selectionMode = false;
    });
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          content: Text(
            'Transféré à ${names.isEmpty ? 'destinataire' : names.join(', ')}.',
          ),
        ),
      );
  }

  List<ChatMessage> get _pinned => _state.pinnedFor(roomId: widget.roomId);

  /// Nom affiché dans une citation : « Moi » ou le nom du membre.
  String _authorOf(ChatMessage message) => message.outgoing
      ? 'Moi'
      : (_state.contactName(message.contactId) ?? 'Membre');

  /// Ouvre le message cité, ou le dit s'il n'est plus sur ce téléphone.
  Future<void> _openQuoted(ChatMessage message) async {
    final ChatMessage? original = message.replyToId == null
        ? null
        : _messages
              .where((ChatMessage item) => item.id == message.replyToId)
              .firstOrNull;
    if (original == null) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(
          const SnackBar(content: Text('Ce message n\'est plus là')),
        );
      return;
    }
    if (original.deleted) return;
    await _scrollToId(original.id);
  }

  Future<void> _scrollToId(String messageId) async {
    final GlobalKey? key = _keys[messageId];
    final BuildContext? target = key?.currentContext;
    if (target != null) {
      setState(() => _highlight = messageId);
      await Scrollable.ensureVisible(
        target,
        duration: const Duration(milliseconds: 160),
        alignment: 0.4,
      );
      await Future<void>.delayed(const Duration(milliseconds: 1200));
      if (mounted) setState(() => _highlight = null);
    }
  }

  Future<void> _openPinnedSheet() async {
    await showPinnedSheet(
      context,
      pinned: _pinned,
      authorOf: (ChatMessage message) => message.outgoing
          ? 'Moi'
          : (_state.contactName(message.contactId) ?? 'Membre'),
      onOpen: (ChatMessage message) => _scrollToId(message.id),
      onUnpin: (ChatMessage message) => _state.togglePinMessage(message.id),
      onUnpinAll: () => _state.unpinAll(roomId: widget.roomId),
    );
  }

  Future<void> _forwardSelectedOne(ChatMessage message) async {
    final List<String>? targets = await pickTransferTargets(context, _state);
    if (targets == null || targets.isEmpty || !mounted) return;
    final List<String> names = await _state.transferMessages(
      <String>[message.id],
      targets,
    );
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          content: Text(
            'Transféré à ${names.isEmpty ? 'destinataire' : names.join(', ')}.',
          ),
        ),
      );
  }

  Future<void> _copySelected() async {
    final String text = _messages
        .where((ChatMessage item) => _selected.contains(item.id))
        .map(
          (ChatMessage item) =>
              item.text.isEmpty ? BcFormat.preview(item) : item.text,
        )
        .join('\n');
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) return;
    setState(() {
      _selected.clear();
      _selectionMode = false;
    });
  }

  Future<void> _deleteSelected() async {
    final bool? ok = await showDialog<bool>(
      context: context,
      builder: (BuildContext context) => AlertDialog(
        title: const Text('Supprimer ces messages ?'),
        content: const Text(
          'Seuls tes propres messages seront supprimés de ce téléphone.',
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
    if (ok != true) return;
    final int count = await _state.deleteOwnMessages(_selected.toList());
    if (!mounted) return;
    setState(() {
      _selected.clear();
      _selectionMode = false;
    });
    if (count == 0) {
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(
          const SnackBar(
            content: Text('Suppression impossible : ce message est reçu.'),
          ),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final Room? room = _room;
    if (room == null) {
      return const Scaffold(body: Center(child: Text('Salon introuvable')));
    }
    final List<ChatMessage> messages = _messages;

    return Scaffold(
      body: GridBackground(
        opacity: 0.04,
        child: SafeArea(
          bottom: false,
          child: Column(
            children: <Widget>[
              BcHeader(
                title: room.name,
                subtitle: 'Salon · chiffré',
                onBack: () => Navigator.of(context).pop(),
                actions: <BcHeaderAction>[
                  BcHeaderAction(
                    'Photo',
                    icon: BcIconName.camera,
                    onPressed: () async {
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
                          return;
                        }
                        if (choice != 'change') return;
                      }
                      try {
                        final String? path = await pickAndKeepPhoto(
                          _state,
                          ImageSource.gallery,
                        );
                        if (path != null) {
                          await _state.setRoomPhoto(widget.roomId, path);
                        }
                      } on Object {
                        if (mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('Photo impossible à lire.'),
                            ),
                          );
                        }
                      }
                    },
                  ),
                  BcHeaderAction(
                    'Chercher',
                    icon: BcIconName.search,
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => SearchScreen(state: _state),
                      ),
                    ),
                  ),
                ],
              ),
              if (_pinned.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 0, 14, 6),
                                      child: InkWell(
                    onTap: _openPinnedSheet,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: Bc.blue.withValues(alpha: 0.06),
                        border: Border(
                          left: BorderSide(color: Bc.blue, width: 2),
                        ),
                      ),
                      child: Row(
                        children: <Widget>[
                          BcIcon(
                            name: BcIconName.pin,
                            size: 14,
                            color: Bc.blueSoft,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: <Widget>[
                                Text(
                                  '${_pinned.length} épinglé${_pinned.length > 1 ? 's' : ''}',
                                  style: TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w800,
                                    color: Bc.blueSoft,
                                  ),
                                ),
                                Text(
                                  _pinned.first.text.isEmpty
                                      ? 'Pièce jointe épinglée'
                                      : _pinned.first.text,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: Bc.blueSoft,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          BcIcon(
                            name: BcIconName.more,
                            size: 14,
                            color: Bc.blueSoft,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              if (_selectionMode)
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 0, 8, 4),
                  child: Row(
                    children: <Widget>[
                      Text(
                        '${_selected.length} sélectionné(s)',
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const Spacer(),
                      IconButton(
                        onPressed: _selected.isEmpty
                            ? null
                            : _forwardSelected,
                        tooltip: 'Transférer',
                        icon: BcIcon(
                          name: BcIconName.send,
                          color: Bc.white,
                        ),
                      ),
                      IconButton(
                        onPressed: _selected.isEmpty ? null : _copySelected,
                        tooltip: 'Copier',
                        icon: BcIcon(
                          name: BcIconName.copy,
                          color: Bc.white,
                        ),
                      ),
                      IconButton(
                        onPressed: _selected.isEmpty ? null : _deleteSelected,
                        tooltip: 'Supprimer',
                        icon: BcIcon(
                          name: BcIconName.trash,
                          color: Bc.red,
                        ),
                      ),
                      IconButton(
                        onPressed: () => setState(() {
                          _selectionMode = false;
                          _selected.clear();
                        }),
                        tooltip: 'Quitter',
                        icon: BcIcon(
                          name: BcIconName.close,
                          color: Bc.white,
                        ),
                      ),
                    ],
                  ),
                ),
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    BcSectionTitle('Membres (${room.members.length + 1})'),
                    const SizedBox(height: 8),
                    BcListBlock(
                      children: <Widget>[
                        SizedBox(
                          height: 52,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 14),
                            child: Row(
                              children: <Widget>[
                                BcAvatar(
                                  pseudo: _state.selfMemberName,
                                  photoPath: _state.profile?.photoPath,
                                  size: 36,
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Text(
                                    _state.selfMemberName,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                                BcPill(label: 'TOI'),
                              ],
                            ),
                          ),
                        ),
                        for (final String id in room.members)
                          SizedBox(
                            height: 52,
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                              ),
                              child: Row(
                                children: <Widget>[
                                  Stack(
                                    children: <Widget>[
                                      BcAvatar(
                                        pseudo:
                                            room.memberNames[id] ??
                                            _state.contactName(id) ??
                                            'Appareil',
                                        photoPath: _state.contactPhotoFor(id),
                                        size: 36,
                                      ),
                                      if (_state.mesh.endpointForContact(id) !=
                                          null)
                                        Positioned(
                                          right: 0,
                                          bottom: 0,
                                          child: Container(
                                            width: 9,
                                            height: 9,
                                            decoration: BoxDecoration(
                                              shape: BoxShape.circle,
                                              color: Bc.blue,
                                              border: Border.all(
                                                color: Bc.surface,
                                                width: 2,
                                              ),
                                            ),
                                          ),
                                        ),
                                    ],
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Text(
                                      room.memberNames[id] ??
                                          _state.contactName(id) ??
                                          'Appareil',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 14,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                  if (room.isOwner)
                                    TextButton(
                                      onPressed: () => _confirmRemove(
                                        room,
                                        id,
                                        room.memberNames[id] ??
                                            _state.contactName(id) ??
                                            'Appareil',
                                      ),
                                      child: Text(
                                        'Retirer',
                                        style: TextStyle(
                                          fontSize: 12.5,
                                          color: Bc.muted,
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ),
                      ],
                    ),
                    if (room.isOwner && room.requests.isNotEmpty) ...<Widget>[
                      const SizedBox(height: 12),
                      const BcSectionTitle('Demandes d\'entrée'),
                      const SizedBox(height: 8),
                      BcListBlock(
                        children: <Widget>[
                          for (final RoomRequest request in room.requests)
                            SizedBox(
                              height: 52,
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                ),
                                child: Row(
                                  children: <Widget>[
                                    Expanded(
                                      child: Text(
                                        request.name,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(fontSize: 14),
                                      ),
                                    ),
                                    TextButton(
                                      onPressed: () => _state.acceptJoin(
                                        room.id,
                                        request.contactId,
                                      ),
                                      child: const Text(
                                        'Accepter',
                                        style: TextStyle(fontSize: 12.5),
                                      ),
                                    ),
                                    TextButton(
                                      onPressed: () => _state.refuseJoin(
                                        room.id,
                                        request.contactId,
                                      ),
                                      child: Text(
                                        'Refuser',
                                        style: TextStyle(
                                          fontSize: 12.5,
                                          color: Bc.red,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
              Expanded(
                child: messages.isEmpty
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(28),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: <Widget>[
                              BcIcon(
                                name: BcIconName.users,
                                size: 24,
                                color: Bc.muted,
                              ),
                              const SizedBox(height: 10),
                              Text(
                                'Aucun message dans ce salon. Ce que tu écris ici part à tous les membres connectés.',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: 12.5,
                                  color: Bc.muted,
                                  height: 1.6,
                                ),
                              ),
                              const SizedBox(height: 12),
                              BcGhost(
                                label: 'Écrire le premier message',
                                icon: BcIconName.send,
                                onPressed: () =>
                                    _composerFocus.requestFocus(),
                              ),
                            ],
                          ),
                        ),
                      )
                    : ListView.builder(
                        controller: _scroll,
                        padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
                        itemCount: messages.length,
                        itemBuilder: (BuildContext context, int index) {
                          final ChatMessage message = messages[index];
                          return MessageBubble(
                            key: _keys.putIfAbsent(
                              message.id,
                              () => GlobalKey(),
                            ),
                            message: message,
                            highlight: _highlight == message.id,
                            onPin: () => _state.togglePinMessage(message.id),
                            selected: _selected.contains(message.id),
                            selectionMode: _selectionMode,
                            onTap: _selectionMode
                                ? () => _toggleSelection(message)
                                : null,
                            onSelect: () => _toggleSelection(message),
                            onForward: () => _forwardSelectedOne(message),
                            senderName: message.outgoing
                                ? null
                                : (_state.contactName(message.contactId) ?? 'Membre'),
                            senderPhoto: message.outgoing
                                ? null
                                : _state.contactPhotoFor(message.contactId),
                            onReply: () => setState(() => _replyingTo = message),
                            quotedDeleted:
                                message.replyToId != null &&
                                (messages
                                        .where(
                                          (ChatMessage item) =>
                                              item.id == message.replyToId,
                                        )
                                        .firstOrNull
                                        ?.deleted ??
                                    false),
                            onOpenQuoted: message.replyToId == null
                                ? null
                                : () => _openQuoted(message),
                            onReact: (String emoji) =>
                                _state.setReaction(message.id, emoji),
                            nameFor: (String key) =>
                                _state.contactName(key) ?? 'Quelqu\'un',
                            photoFor: (String key) => key == 'me'
                                ? _state.profile?.photoPath
                                : _state.contactPhotoFor(key),
                            onEdit: message.editable
                                ? () {
                                    setState(() {
                                      _editing = message;
                                      _replyingTo = null;
                                      _field.text = message.text;
                                      _field.selection =
                                          TextSelection.collapsed(
                                            offset: message.text.length,
                                          );
                                      _composerFocus.requestFocus();
                                    });
                                  }
                                : null,
                            onCopy: () async {
                              await Clipboard.setData(ClipboardData(text: message.text));
                              if (!mounted) return;
                              ScaffoldMessenger.of(context)
                                ..clearSnackBars()
                                ..showSnackBar(const SnackBar(content: Text('Texte copié.')));
                            },
                            onDelete: () => _state.deleteForMe(message.id),
                            onDeleteForAll: message.outgoing
                                ? () => _confirmDeleteForAll(message)
                                : null,
                          );
                        },
                      ),
              ),
              if (room.status != RoomStatus.active)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.fromLTRB(20, 14, 20, 14),
                  color: Bc.surface,
                  child: Text(
                    room.status == RoomStatus.removed
                        ? 'Tu n\'es plus dans ce salon.'
                        : 'Ce salon n\'est plus actif.',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 13, color: Bc.muted),
                  ),
                ),
              if (room.status == RoomStatus.active && _editing != null)
                Container(
                  margin: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                  padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
                  decoration: BoxDecoration(
                    color: Bc.surface,
                    border: Border(
                      left: BorderSide(color: Bc.blueSoft, width: 2),
                    ),
                  ),
                  child: Row(
                    children: <Widget>[
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Text(
                              'MODIFICATION',
                              style: TextStyle(
                                fontSize: 10,
                                letterSpacing: 1.6,
                                fontWeight: FontWeight.w700,
                                color: Bc.blueSoft,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              _editing!.text,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: 12, color: Bc.muted),
                            ),
                          ],
                        ),
                      ),
                      TextButton(
                        onPressed: () {
                          setState(() => _editing = null);
                          _field.clear();
                        },
                        child: Text(
                          'Annuler',
                          style: TextStyle(fontSize: 13, color: Bc.muted),
                        ),
                      ),
                      TextButton(
                        onPressed: _field.text.trim().isEmpty ? null : _send,
                        child: const Text(
                          'Enregistrer',
                          style: TextStyle(fontSize: 13),
                        ),
                      ),
                    ],
                  ),
                ),
              if (room.status == RoomStatus.active &&
                  _replyingTo != null &&
                  _editing == null)
                BcReplyBar(
                  name: _authorOf(_replyingTo!),
                  text: _replyingTo!.quoteText,
                  onClose: () => setState(() => _replyingTo = null),
                ),
              if (room.status == RoomStatus.active)
              Container(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 14),
                decoration: BoxDecoration(
                  color: Bc.bg,
                  border: Border(top: BorderSide(color: Bc.line)),
                ),
                child: SafeArea(
                  top: false,
                  child: Row(
                    children: <Widget>[
                      Expanded(
                        child: TextField(
                          controller: _field,
                          focusNode: _composerFocus,
                          minLines: 1,
                          maxLines: 4,
                          onSubmitted: (_) => _send(),
                          style: const TextStyle(fontSize: 14.5),
                          decoration: InputDecoration(
                            hintText: 'Écris au salon',
                            contentPadding:
                                const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(Bc.radius),
                              borderSide: BorderSide(color: Bc.line),
                            ),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(Bc.radius),
                              borderSide: BorderSide(color: Bc.line),
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(Bc.radius),
                              borderSide: BorderSide(color: Bc.blueSoft),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      SizedBox(
                        width: 48,
                        height: 48,
                        child: TextButton(
                          onPressed: _send,
                          style: TextButton.styleFrom(
                            padding: EdgeInsets.zero,
                            backgroundColor: Bc.blue,
                            shape: const CircleBorder(),
                          ),
                          child: BcIcon(
                            name: BcIconName.send,
                            size: 20,
                            color: Bc.outgoingText,
                          ),
                        ),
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
