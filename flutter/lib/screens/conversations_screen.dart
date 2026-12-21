import 'package:flutter/material.dart';

import '../data/format.dart';
import '../data/models.dart';
import '../state/app_state.dart';
import '../theme/bc_theme.dart';
import '../theme/bc_widgets.dart';
import '../widgets/bc_states.dart';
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
  int _tab = 0;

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

  void _openSearch() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => SearchScreen(state: widget.state),
      ),
    );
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
      barrierColor: const Color(0x3394A3B8),
      backgroundColor: Colors.transparent,
      isScrollControlled: false,
      builder: (BuildContext sheet) => SafeArea(
        child: Container(
          decoration: BoxDecoration(
            color: Bc.surface,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Center(
                child: Container(
                  margin: const EdgeInsets.only(top: 10, bottom: 6),
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Bc.line,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
                child: Text(
                  item.title,
                  style: TextStyle(
                    fontSize: 12,
                    color: Bc.muted,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
              _SheetRow(
                pastilleColor: Bc.blueWash,
                icon: BcIconName.pin,
                iconColor: Bc.blue,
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
              const _SheetDivider(),
              _SheetRow(
                pastilleColor: Bc.blueWash,
                icon: BcIconName.eye,
                iconColor: Bc.blue,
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
              const _SheetDivider(),
              _SheetRow(
                pastilleColor: Bc.blueWash,
                icon: BcIconName.trash,
                iconColor: Bc.blue,
                label: 'Supprimer la discussion',
                onTap: () async {
                  Navigator.of(sheet).pop();
                  final bool ok = await _confirm(
                    'Supprimer la discussion ?',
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
              if (!item.isRoom) ...<Widget>[
                const _SheetDivider(),
                _SheetRow(
                  pastilleColor: const Color(0xFFFDECEA),
                  icon: BcIconName.close,
                  iconColor: Bc.red,
                  label: 'Bloquer ${item.title}',
                  labelColor: Bc.red,
                  onTap: () async {
                    Navigator.of(sheet).pop();
                    await _state.setBlocked(item.id, true);
                    if (mounted) setState(() {});
                  },
                ),
              ],
            ],
          ),
        ),
      ),
    );
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Column(
          children: <Widget>[
            Expanded(
              child: IndexedStack(
                index: _tab,
                children: <Widget>[
                  _inbox(context),
                  ContactsScreen(state: _state, embedded: true),
                  SettingsScreen(state: _state, embedded: true),
                ],
              ),
            ),
            BcNavBar(
              index: _tab,
              onSelect: (int value) => setState(() => _tab = value),
            ),
          ],
        ),
      ),
    );
  }

  Widget _inbox(BuildContext context) {
    final List<ConversationSummary> items = _visible;
    final int inbox = _state.conversations
        .where((ConversationSummary item) => !item.archived && !item.muted)
        .fold<int>(0, (int sum, ConversationSummary item) => sum + item.unread);
    final bool searching = _searching || _search.text.isNotEmpty;

    return ColoredBox(
      color: Bc.bg,
      child: Column(
        children: <Widget>[
          // En-tête : menu, titre centré, crayon.
          Container(
            color: Bc.bg,
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
            child: Row(
              children: <Widget>[
                _SquareButton(
                  icon: BcIconName.menu,
                  onTap: _openSettings,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'Bluechat',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                      color: Bc.blue,
                      letterSpacing: -0.3,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                _SquareButton(
                  icon: BcIconName.edit,
                  onTap: _openRooms,
                ),
              ],
            ),
          ),
          // Carte Bluetooth.
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
            child: Material(
              color: Bc.surface,
              borderRadius: BorderRadius.circular(Bc.radiusCard),
              child: InkWell(
                borderRadius: BorderRadius.circular(Bc.radiusCard),
                onTap: _openContacts,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(Bc.radiusCard),
                    border: Border.all(color: Bc.line),
                  ),
                  child: Row(
                    children: <Widget>[
                      Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: Bc.blueWash,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        alignment: Alignment.center,
                        child: BcIcon(
                          name: BcIconName.bluetooth,
                          size: 20,
                          color: Bc.blue,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Text(
                              'À portée · chiffré',
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                                color: Bc.white,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'Trouve un téléphone à portée ou ouvre tes salons',
                              style: TextStyle(
                                fontSize: 12,
                                color: Bc.muted,
                              ),
                            ),
                          ],
                        ),
                      ),
                      BcIcon(
                        name: BcIconName.chevronRight,
                        size: 18,
                        color: Bc.muted,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          // Recherche.
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
            child: TextField(
              controller: _search,
              onTap: () => setState(() => _searching = true),
              onChanged: (_) => setState(() {}),
              style: const TextStyle(fontSize: 14),
              decoration: InputDecoration(
                isDense: true,
                filled: true,
                fillColor: Bc.page,
                hintText: 'Rechercher',
                hintStyle: TextStyle(fontSize: 14, color: Bc.muted),
                prefixIcon: Padding(
                  padding: const EdgeInsets.only(left: 12, right: 8),
                  child: BcIcon(
                    name: BcIconName.search,
                    size: 16,
                    color: Bc.muted,
                  ),
                ),
                suffixIcon: _search.text.isEmpty
                    ? null
                    : IconButton(
                        onPressed: () => setState(_search.clear),
                        tooltip: 'Effacer la recherche',
                        icon: BcIcon(
                          name: BcIconName.close,
                          size: 17,
                          color: Bc.muted,
                        ),
                      ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(999),
                  borderSide: BorderSide.none,
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(999),
                  borderSide: BorderSide.none,
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(999),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
          ),
          // Onglets pilule.
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
            child: Row(
              children: <Widget>[
                _PillTab(
                  label: 'Tous',
                  active: _tab == 0,
                  onTap: () => setState(() => _tab = 0),
                ),
                const SizedBox(width: 6),
                _PillTab(
                  label: 'Récents',
                  active: false,
                  onTap: () {},
                ),
                const SizedBox(width: 6),
                _PillTab(
                  label: 'Salons',
                  active: false,
                  onTap: _openRooms,
                ),
              ],
            ),
          ),
          // Liste dans une seule carte.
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
                          query: _search.text.trim(),
                          onContacts: _openContacts,
                          onRooms: _openRooms,
                          onClear: () => setState(() {
                            _search.clear();
                            _searching = false;
                          }),
                        ),
                      ],
                    )
                  : ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.fromLTRB(16, 6, 16, 16),
                      children: <Widget>[
                        Container(
                          decoration: BoxDecoration(
                            color: Bc.surface,
                            borderRadius: BorderRadius.circular(Bc.radiusCard),
                            border: Border.all(color: Bc.line),
                          ),
                          child: Column(
                            children: <Widget>[
                              for (int i = 0; i < items.length; i++) ...<Widget>[
                                _Row(
                                  item: items[i],
                                  photoPath: items[i].isRoom
                                      ? _state.roomById(items[i].id)?.photoPath
                                      : _state.contactPhotoFor(items[i].id),
                                  onTap: () => _open(items[i]),
                                  onLongPress: () => _actions(items[i]),
                                ),
                                if (i < items.length - 1)
                                  Padding(
                                    padding: const EdgeInsets.only(left: 74),
                                    child: Container(height: 1, color: Bc.line),
                                  ),
                              ],
                            ],
                          ),
                        ),
                      ],
                    ),
            ),
          ),
        ],
      ),
    );
  }
}



class _SquareButton extends StatelessWidget {
  const _SquareButton({required this.icon, required this.onTap});

  final BcIconName icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Bc.surface,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Bc.line),
          ),
          alignment: Alignment.center,
          child: BcIcon(name: icon, size: 20, color: Bc.blue),
        ),
      ),
    );
  }
}

class _PillTab extends StatelessWidget {
  const _PillTab({
    required this.label,
    required this.active,
    required this.onTap,
  });

  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: active ? Bc.blue : Bc.surface,
      borderRadius: BorderRadius.circular(999),
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: active ? Bc.blue : Bc.line),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: active ? Colors.white : Bc.muted,
            ),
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
    this.photoPath,
  });

  final ConversationSummary item;
  final String? photoPath;
  final VoidCallback onTap;
  final VoidCallback onLongPress;

  @override
  Widget build(BuildContext context) {
    final String preview = item.draft.isNotEmpty && item.unread == 0
        ? 'Brouillon : ${item.draft}'
        : item.subtitle;
    return InkWell(
      onTap: onTap,
      onLongPress: onLongPress,
      child: SizedBox(
        height: 72,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: Row(
            children: <Widget>[
              Stack(
                children: <Widget>[
                  item.isRoom && (photoPath == null || (photoPath?.isEmpty ?? true))
                      ? Container(
                          width: 54,
                          height: 54,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: Bc.avatarBg,
                          ),
                          alignment: Alignment.center,
                          child: BcIcon(
                            name: BcIconName.room,
                            size: 22,
                            color: Bc.avatarInk,
                          ),
                        )
                      : BcAvatar(
                          pseudo: item.title,
                          photoPath: photoPath,
                          size: 54,
                        ),
                  if (item.online)
                    Positioned(
                      right: 0,
                      bottom: 0,
                      child: Container(
                        width: 10,
                        height: 10,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: Bc.blue,
                          border: Border.all(color: Bc.surface, width: 2),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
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
                        Flexible(
                          child: Text(
                            item.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                              color: Bc.white,
                            ),
                          ),
                        ),
                        if (item.muted) ...<Widget>[
                          const SizedBox(width: 5),
                          BcIcon(
                            name: BcIconName.bellOff,
                            size: 13,
                            color: Bc.muted,
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      preview,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 14,
                        color: item.draft.isNotEmpty && item.unread == 0
                            ? Bc.blueSoft
                            : Bc.muted,
                        fontStyle: item.draft.isNotEmpty && item.unread == 0
                            ? FontStyle.italic
                            : FontStyle.normal,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              SizedBox(
                width: 56,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.end,
                children: <Widget>[
                  if (item.lastAt != null)
                    Text(
                      BcFormat.relative(item.lastAt!),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: item.unread > 0
                            ? FontWeight.w600
                            : FontWeight.w400,
                        color: item.unread > 0 ? Bc.blueSoft : Bc.muted,
                      ),
                    ),
                  if (item.unread > 0) ...<Widget>[
                    const SizedBox(height: 5),
                    Container(
                      constraints: const BoxConstraints(minWidth: 18),
                      height: 18,
                      padding: const EdgeInsets.symmetric(horizontal: 5),
                      decoration: BoxDecoration(
                        color: item.muted ? Bc.muted : Bc.blue,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        item.unread > 99 ? '99+' : '${item.unread}',
                        style: const TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w600,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ],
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

class _SheetRow extends StatelessWidget {
  const _SheetRow({
    required this.pastilleColor,
    required this.icon,
    required this.iconColor,
    required this.label,
    required this.onTap,
    this.labelColor,
  });

  final Color pastilleColor;
  final BcIconName icon;
  final Color iconColor;
  final String label;
  final VoidCallback onTap;
  final Color? labelColor;

  @override
  Widget build(BuildContext context) {
    final Color text = labelColor ?? Bc.white;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
        child: Row(
          children: <Widget>[
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: pastilleColor,
              ),
              alignment: Alignment.center,
              child: BcIcon(name: icon, size: 18, color: iconColor),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Text(
                label,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w500,
                  color: text,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SheetDivider extends StatelessWidget {
  const _SheetDivider();
  @override
  Widget build(BuildContext context) =>
      Container(height: 1, color: Bc.line, margin: const EdgeInsets.symmetric(horizontal: 20));
}

class _Empty extends StatelessWidget {
  const _Empty({
    required this.searching,
    required this.query,
    required this.onContacts,
    required this.onRooms,
    required this.onClear,
  });

  final bool searching;
  final String query;
  final VoidCallback onContacts;
  final VoidCallback onRooms;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    if (searching) {
      return BcEmptyState(
        icon: BcIconName.search,
        title: 'Aucun résultat pour « $query »',
        message: 'Essaie un autre mot, ou efface la recherche pour revoir tes discussions.',
        actionLabel: 'Effacer la recherche',
        actionIcon: BcIconName.close,
        onAction: onClear,
      );
    }
    return BcEmptyState(
      icon: BcIconName.send,
      title: 'Aucune discussion',
      message: 'Approche un téléphone, appaire-le, puis écris. Rien ne passe par internet.',
      actionLabel: 'Voir à portée',
      actionIcon: BcIconName.kid,
      onAction: onContacts,
    );
  }
}
