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

    return GridBackground(
      child: Column(
        children: <Widget>[
          // En-tête : menu, titre centré, crayon.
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
                      icon: BcIconName.menu,
                      tooltip: 'Réglages',
                      semanticLabel: 'Réglages',
                      onTap: _openSettings,
                    ),
                  ),
                  Text.rich(
                    TextSpan(
                      children: <InlineSpan>[
                        TextSpan(
                          text: 'Blue',
                          style: TextStyle(color: Bc.blue),
                        ),
                        TextSpan(
                          text: 'chat',
                          style: TextStyle(color: Bc.white),
                        ),
                      ],
                    ),
                    style: Bc.base.copyWith(
                      fontSize: 19,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Align(
                    alignment: Alignment.centerRight,
                    child: BcIconButton(
                      icon: BcIconName.edit,
                      tooltip: 'Salons',
                      semanticLabel: 'Salons',
                      onTap: _openRooms,
                    ),
                  ),
                ],
              ),
            ),
          ),
          // Carte Bluetooth.
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Material(
              color: Bc.surface,
              borderRadius: BorderRadius.circular(Bc.radiusCard),
              child: InkWell(
                borderRadius: BorderRadius.circular(Bc.radiusCard),
                onTap: _openContacts,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(Bc.radiusCard),
                    border: Border.all(color: Bc.line),
                  ),
                  child: Row(
                    children: <Widget>[
                      Container(
                        width: 38,
                        height: 38,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(12),
                          gradient: Bc.accentGradient,
                        ),
                        alignment: Alignment.center,
                        child: BcIcon(
                          name: BcIconName.bluetooth,
                          size: 20,
                          color: Colors.white,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Text(
                              'Bluetooth activé',
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                                color: Bc.white,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'Visible par les appareils à portée',
                              style: TextStyle(
                                fontSize: 11.5,
                                color: Bc.muted,
                              ),
                            ),
                          ],
                        ),
                      ),
                      BcIcon(
                        name: BcIconName.chevronRight,
                        size: 18,
                        color: Bc.faint,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          // Recherche.
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
            child: TextField(
              controller: _search,
              onTap: () => setState(() => _searching = true),
              onChanged: (_) => setState(() {}),
              style: const TextStyle(fontSize: 13.5),
              decoration: InputDecoration(
                isDense: true,
                filled: true,
                fillColor: Bc.surface,
                hintText: 'Rechercher',
                hintStyle: TextStyle(fontSize: 13.5, color: Bc.muted),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
                prefixIcon: Padding(
                  padding: const EdgeInsets.only(left: 12, right: 8),
                  child: BcIcon(
                    name: BcIconName.search,
                    size: 17,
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
                  borderRadius: BorderRadius.circular(16),
                  borderSide: BorderSide(color: Bc.line),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                  borderSide: BorderSide(color: Bc.line),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                  borderSide: BorderSide(color: Bc.blue, width: 1.4),
                ),
              ),
            ),
          ),
          // Onglets pilule.
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
            child: Row(
              children: <Widget>[
                _PillTab(
                  label: 'Tous',
                  active: true,
                  onTap: () {},
                ),
                const SizedBox(width: 8),
                _PillTab(
                  label: 'Récents',
                  active: false,
                  onTap: () {},
                ),
                const SizedBox(width: 8),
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
                            boxShadow: Bc.isDark
                                ? null
                                : const <BoxShadow>[
                                    BoxShadow(
                                      color: Color(0x0A0F1B33),
                                      blurRadius: 2,
                                      offset: Offset(0, 1),
                                    ),
                                  ],
                          ),
                          clipBehavior: Clip.antiAlias,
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
                                  Container(height: 1, color: Bc.line),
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
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(999),
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(999),
            gradient: active ? Bc.accentGradient : null,
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12.5,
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
        height: 68,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: Row(
            children: <Widget>[
              Stack(
                children: <Widget>[
                  item.isRoom && (photoPath == null || (photoPath?.isEmpty ?? true))
                      ? Container(
                          width: 46,
                          height: 46,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: Bc.avatarBg,
                          ),
                          alignment: Alignment.center,
                          child: BcIcon(
                            name: BcIconName.room,
                            size: 20,
                            color: Bc.avatarInk,
                          ),
                        )
                      : BcAvatar(
                          pseudo: item.title,
                          photoPath: photoPath,
                          size: 46,
                        ),
                  if (item.online && !item.isRoom)
                    Positioned(
                      right: 0,
                      bottom: 1,
                      child: Container(
                        width: 12,
                        height: 12,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: Bc.green,
                          border: Border.all(color: Bc.surface, width: 2.5),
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
                              fontSize: 15,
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
                        fontSize: 13,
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
                        fontSize: 11,
                        fontWeight: item.unread > 0
                            ? FontWeight.w600
                            : FontWeight.w400,
                        color: item.unread > 0 ? Bc.blueSoft : Bc.muted,
                      ),
                    ),
                  if (item.unread > 0) ...<Widget>[
                    const SizedBox(height: 6),
                    Container(
                      constraints: const BoxConstraints(minWidth: 21),
                      height: 21,
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      decoration: BoxDecoration(
                        color: item.muted ? Bc.muted : Bc.blue,
                        gradient: item.muted ? null : Bc.accentGradient,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        item.unread > 99 ? '99+' : '${item.unread}',
                        style: const TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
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
