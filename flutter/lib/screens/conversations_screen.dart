import 'package:flutter/material.dart';

import '../data/format.dart';
import '../data/models.dart';
import '../state/app_state.dart';
import '../theme/bc_theme.dart';
import '../theme/bc_widgets.dart';
import '../widgets/bc_avatar.dart';
import 'chat_screen.dart';
import 'contacts_screen.dart';
import 'room_screen.dart';
import 'rooms_screen.dart';
import 'search_screen.dart';
import 'settings_screen.dart';

class ConversationsScreen extends StatefulWidget {
  const ConversationsScreen({required this.state, super.key});

  final AppState state;

  @override
  State<ConversationsScreen> createState() => _ConversationsScreenState();
}

class _ConversationsScreenState extends State<ConversationsScreen> {
  final TextEditingController _search = TextEditingController();
  bool _searching = false;
  bool _showArchived = false;

  AppState get _state => widget.state;

  @override
  void initState() {
    super.initState();
    _state.addListener(_onState);
    _state.mesh.addListener(_onState);
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await _state.veille.refresh();
      await _state.startNearby();
      await _state.drainVeille();
      final bool open = await _state.veille.takeOpenVeille();
      if (open && mounted) _openSettings();
    });
  }

  @override
  void dispose() {
    _state.removeListener(_onState);
    _state.mesh.removeListener(_onState);
    _search.dispose();
    super.dispose();
  }

  void _onState() {
    if (mounted) setState(() {});
  }

  Future<void> _refreshNearby() async {
    await _state.mesh.refresh();
    if (mounted) setState(() {});
  }

  List<ConversationSummary> get _visible {
    final String query = _search.text.trim().toLowerCase();
    Iterable<ConversationSummary> list = _state.conversations;
    if (!_showArchived)
      list = list.where((ConversationSummary item) => !item.archived);
    if (query.isEmpty) return list.toList();
    return list.where((ConversationSummary item) {
      if (item.title.toLowerCase().contains(query)) return true;
      if (item.subtitle.toLowerCase().contains(query)) return true;
      return _state
          .messagesFor(
            contactId: item.isRoom ? null : item.id,
            roomId: item.isRoom ? item.id : null,
          )
          .any(
            (ChatMessage message) => message.text.toLowerCase().contains(query),
          );
    }).toList();
  }

  Future<void> _open(ConversationSummary item) async {
    if (item.isRoom) {
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (BuildContext context) =>
              RoomScreen(state: _state, roomId: item.id),
        ),
      );
    } else {
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (BuildContext context) =>
              ChatScreen(state: _state, contactId: item.id),
        ),
      );
    }
    if (mounted) setState(() {});
  }

  void _openSettings() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (BuildContext context) => SettingsScreen(state: _state),
      ),
    );
  }

  void _openContacts() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (BuildContext context) => ContactsScreen(state: _state),
      ),
    );
  }

  void _openRooms() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (BuildContext context) => RoomsScreen(state: _state),
      ),
    );
  }

  Future<bool> _confirm(String title, String body, String action) async {
    final bool? ok = await showDialog<bool>(
      context: context,
      builder: (BuildContext context) => AlertDialog(
        title: Text(title),
        content: Text(body),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Annuler'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(action, style: TextStyle(color: Bc.red)),
          ),
        ],
      ),
    );
    return ok == true;
  }

  Future<void> _actions(ConversationSummary item) async {
    await showModalBottomSheet<void>(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (BuildContext sheet) => SafeArea(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 14, 20, 6),
                child: Row(
                  children: <Widget>[
                    BcPastille(),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        item.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              _SheetAction(
                icon: BcIconName.pin,
                label: item.pinned ? 'Désépingler' : 'Épingler en haut',
                onTap: () async {
                  Navigator.of(sheet).pop();
                  if (item.isRoom) {
                    await _state.setPinned(roomId: item.id);
                  } else {
                    await _state.setPinned(contactId: item.id);
                  }
                },
              ),
              _SheetAction(
                icon: BcIconName.archive,
                label: item.archived ? 'Sortir des archives' : 'Archiver',
                onTap: () async {
                  Navigator.of(sheet).pop();
                  if (item.isRoom) {
                    await _state.setArchived(
                      roomId: item.id,
                      value: !item.archived,
                    );
                  } else {
                    await _state.setArchived(
                      contactId: item.id,
                      value: !item.archived,
                    );
                  }
                },
              ),
              _SheetAction(
                icon: item.muted ? BcIconName.bell : BcIconName.bellOff,
                label: item.muted
                    ? 'Réactiver les notifications'
                    : 'Mettre en sourdine',
                onTap: () async {
                  Navigator.of(sheet).pop();
                  if (item.isRoom) {
                    await _state.setMuted(roomId: item.id, value: !item.muted);
                  } else {
                    await _state.setMuted(
                      contactId: item.id,
                      value: !item.muted,
                    );
                  }
                },
              ),
              _SheetAction(
                icon: BcIconName.eye,
                label: item.unread > 0
                    ? 'Marquer comme lu'
                    : 'Marquer comme non lu',
                onTap: () async {
                  Navigator.of(sheet).pop();
                  if (item.unread > 0) {
                    await _state.markConversationRead(
                      contactId: item.isRoom ? null : item.id,
                      roomId: item.isRoom ? item.id : null,
                    );
                  } else {
                    await _state.setUnread(
                      contactId: item.isRoom ? null : item.id,
                      roomId: item.isRoom ? item.id : null,
                    );
                  }
                },
              ),
              _SheetAction(
                icon: BcIconName.trash,
                label: 'Supprimer la conversation',
                danger: true,
                onTap: () async {
                  Navigator.of(sheet).pop();
                  final bool ok = await _confirm(
                    'Supprimer la conversation ?',
                    item.isRoom
                        ? 'Les messages de ce salon seront supprimés de ce téléphone.'
                        : 'Les messages avec ${item.title} seront supprimés de ce téléphone. Le contact reste enregistré.',
                    'Supprimer',
                  );
                  if (!ok) return;
                  if (item.isRoom) {
                    await _state.deleteConversation(roomId: item.id);
                  } else {
                    await _state.deleteConversation(contactId: item.id);
                  }
                },
              ),
            ],
          ),
        ),
      ),
    );
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final List<ConversationSummary> items = _visible;
    final int inbox = _state.conversations
        .where((ConversationSummary item) => !item.archived && !item.muted)
        .fold<int>(0, (int sum, ConversationSummary item) => sum + item.unread);
    final bool searching = _searching || _search.text.isNotEmpty;

    return Scaffold(
      body: GridBackground(
        child: SafeArea(
          child: Column(
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 12, 8, 4),
                child: Row(
                  children: <Widget>[
                    BcPastille(),
                    const SizedBox(width: 9),
                    const Expanded(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: BcTitle('Discussions', size: 25),
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => SearchScreen(state: widget.state),
                        ),
                      ),
                      tooltip: 'Rechercher',
                      icon: BcIcon(
                        name: BcIconName.search,
                        color: Bc.muted,
                      ),
                    ),
                    IconButton(
                      onPressed: _openContacts,
                      tooltip: 'Contacts',
                      icon: BcIcon(name: BcIconName.bluetooth, color: Bc.muted),
                    ),
                    IconButton(
                      onPressed: _openSettings,
                      tooltip: 'Réglages',
                      icon: BcIcon(name: BcIconName.gear, color: Bc.muted),
                    ),
                  ],
                ),
              ),
              if (searching)
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 4, 18, 8),
                  child: TextField(
                    controller: _search,
                    autofocus: true,
                    onChanged: (_) => setState(() {}),
                    decoration: InputDecoration(
                      hintText: 'Rechercher dans les conversations',
                      prefixIcon: Padding(
                        padding: const EdgeInsets.all(13),
                        child: BcIcon(
                          name: BcIconName.search,
                          size: 18,
                          color: Bc.muted,
                        ),
                      ),
                      suffixIcon: _search.text.isEmpty
                          ? null
                          : IconButton(
                              onPressed: () => setState(_search.clear),
                              icon: BcIcon(
                                name: BcIconName.close,
                                size: 16,
                                color: Bc.muted,
                              ),
                            ),
                    ),
                    style: const TextStyle(fontSize: 14),
                  ),
                ),
              if (_state.notifications && inbox > 0)
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 2, 18, 8),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 9,
                    ),
                    decoration: BoxDecoration(
                      color: Bc.blue.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: Bc.blue.withValues(alpha: 0.35),
                      ),
                    ),
                    child: Row(
                      children: <Widget>[
                        BcIcon(
                          name: BcIconName.bell,
                          size: 16,
                          color: Bc.blueSoft,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            '$inbox nouveau${inbox > 1 ? 'x' : ''} message${inbox > 1 ? 's' : ''}',
                            style: TextStyle(
                              fontSize: 12.5,
                              color: Bc.blueSoft,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              Expanded(
                child: RefreshIndicator(
                  onRefresh: _refreshNearby,
                  color: Bc.blue,
                  backgroundColor: Bc.surface,
                  child: items.isEmpty
                      ? ListView(
                          physics: const AlwaysScrollableScrollPhysics(),
                          padding: const EdgeInsets.only(top: 40),
                          children: <Widget>[
                            _Empty(
                              searching: searching,
                              onContacts: _openContacts,
                              onRooms: _openRooms,
                            ),
                          ],
                        )
                      : ListView.separated(
                          physics: const AlwaysScrollableScrollPhysics(),
                          padding: const EdgeInsets.fromLTRB(14, 4, 14, 28),
                          itemCount: items.length + 1,
                          separatorBuilder: (BuildContext context, int index) =>
                              const SizedBox(height: 2),
                          itemBuilder: (BuildContext context, int index) {
                            if (index == items.length) {
                              final int archived = _state.conversations
                                  .where(
                                    (ConversationSummary item) => item.archived,
                                  )
                                  .length;
                              if (archived == 0)
                                return const SizedBox(height: 10);
                              return Center(
                                child: TextButton.icon(
                                  onPressed: () => setState(
                                    () => _showArchived = !_showArchived,
                                  ),
                                  icon: BcIcon(
                                    name: BcIconName.archive,
                                    size: 16,
                                    color: Bc.muted,
                                  ),
                                  label: Text(
                                    _showArchived
                                        ? 'Masquer les archives'
                                        : 'Archivées ($archived)',
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      color: Bc.muted,
                                    ),
                                  ),
                                ),
                              );
                            }
                            return _Row(
                              item: items[index],
                              onTap: () => _open(items[index]),
                              onLongPress: () => _actions(items[index]),
                            );
                          },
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

class _Row extends StatelessWidget {
  const _Row({
    required this.item,
    required this.onTap,
    required this.onLongPress,
  });

  final ConversationSummary item;
  final VoidCallback onTap;
  final VoidCallback onLongPress;

  @override
  Widget build(BuildContext context) {
    final String preview = item.draft.isNotEmpty && item.unread == 0
        ? 'Brouillon : ${item.draft}'
        : item.subtitle;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        onLongPress: onLongPress,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 9),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Stack(
                children: <Widget>[
                  item.isRoom
                      ? Container(
                          width: 46,
                          height: 46,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: Bc.blue.withValues(alpha: 0.14),
                            border: Border.all(color: Bc.line),
                          ),
                          alignment: Alignment.center,
                          child: BcIcon(
                            name: BcIconName.users,
                            size: 20,
                            color: Bc.blueSoft,
                          ),
                        )
                      : BcAvatar(pseudo: item.title, size: 46),
                  if (item.online)
                    Positioned(
                      right: 1,
                      bottom: 1,
                      child: Container(
                        width: 10,
                        height: 10,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: Bc.blue,
                          border: Border.all(color: Bc.bg, width: 1.6),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        if (item.pinned) ...<Widget>[
                          BcIcon(
                            name: BcIconName.pin,
                            size: 12,
                            color: Bc.muted,
                          ),
                          const SizedBox(width: 4),
                        ],
                        Expanded(
                          child: Text(
                            item.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 14.5,
                              fontWeight: item.unread > 0
                                  ? FontWeight.w800
                                  : FontWeight.w600,
                              color: Bc.white,
                            ),
                          ),
                        ),
                        if (item.muted) ...<Widget>[
                          BcIcon(
                            name: BcIconName.bellOff,
                            size: 13,
                            color: Bc.muted,
                          ),
                          const SizedBox(width: 4),
                        ],
                        if (item.lastAt != null)
                          Text(
                            BcFormat.relative(item.lastAt!),
                            style: TextStyle(
                              fontSize: 11,
                              color: item.unread > 0 ? Bc.blueSoft : Bc.muted,
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Row(
                      children: <Widget>[
                        Expanded(
                          child: Text(
                            preview,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12.5,
                              color: item.draft.isNotEmpty && item.unread == 0
                                  ? Bc.blueSoft
                                  : Bc.muted,
                              fontStyle:
                                  item.draft.isNotEmpty && item.unread == 0
                                  ? FontStyle.italic
                                  : FontStyle.normal,
                            ),
                          ),
                        ),
                        if (item.unread > 0) ...<Widget>[
                          const SizedBox(width: 8),
                          Container(
                            constraints: const BoxConstraints(minWidth: 20),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: item.muted ? Bc.muted : Bc.blue,
                              borderRadius: BorderRadius.circular(999),
                            ),
                            alignment: Alignment.center,
                            child: Text(
                              item.unread > 99 ? '99+' : '${item.unread}',
                              style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700,
                                color: Bc.outgoingText,
                              ),
                            ),
                          ),
                        ],
                      ],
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

class _SheetAction extends StatelessWidget {
  const _SheetAction({
    required this.icon,
    required this.label,
    required this.onTap,
    this.danger = false,
  });

  final BcIconName icon;
  final String label;
  final VoidCallback onTap;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final Color tone = danger ? Bc.red : Bc.white;
    return TextButton(
      onPressed: onTap,
      style: TextButton.styleFrom(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 20),
        alignment: Alignment.centerLeft,
      ),
      child: Row(
        children: <Widget>[
          BcIcon(name: icon, size: 18, color: tone),
          const SizedBox(width: 12),
          Text(label, style: TextStyle(fontSize: 14, color: tone)),
        ],
      ),
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty({
    required this.searching,
    required this.onContacts,
    required this.onRooms,
  });

  final bool searching;
  final VoidCallback onContacts;
  final VoidCallback onRooms;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 34),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            Container(
              width: 74,
              height: 74,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Bc.blue.withValues(alpha: 0.12),
                border: Border.all(color: Bc.line),
              ),
              alignment: Alignment.center,
              child: BcIcon(
                name: searching ? BcIconName.search : BcIconName.send,
                size: 30,
                color: Bc.blueSoft,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              searching ? 'Aucun résultat' : 'Aucune discussion',
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            Text(
              searching ? 'Aucun message ne contient ces mots.' : 'Approche un téléphone, appaire-le, puis écris. Rien ne passe par internet.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12.5, color: Bc.muted, height: 1.55),
            ),
            if (!searching) ...<Widget>[
              const SizedBox(height: 18),
              Row(
                children: <Widget>[
                  Expanded(
                    child: BcGhost(
                      label: 'Contacts',
                      icon: BcIconName.bluetooth,
                      expand: true,
                      onPressed: onContacts,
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
          ],
        ),
      ),
    );
  }
}
